import ActivityKit
import Foundation
import os
import UIKit

/// Keeps the Live Activity in step with the active session. Like reminders it is a side effect of
/// store state: it never owns timing or transitions.
@MainActor
protocol PomodoroLiveActivityCoordinating: AnyObject {
    /// Starts, updates, retires, or ends the Live Activity to match the session. What being in front
    /// changes is in `PomodoroLiveActivityContent.plan(for:now:isAppInFront:)`.
    func sync(session: SessionSnapshot?, now: Date, isAppInFront: Bool)
    /// Waits until the changes handed over so far have reached the system. A control's intent waits
    /// for this before returning, because iOS may suspend the app right after.
    func waitForPendingUpdates() async
}

@MainActor
final class NoopLiveActivityCoordinator: PomodoroLiveActivityCoordinating {
    func sync(session: SessionSnapshot?, now: Date, isAppInFront: Bool) {}
    func waitForPendingUpdates() async {}
}

/// Send the first step change immediately. During a burst keep only the latest card,
/// with a deadline even if the person keeps tapping. Dates in the plan are absolute.
struct LiveActivityStepBuffer {
    private static let quietPeriod: Duration = .milliseconds(200)
    // Redrawing a multi-step card can keep the extension busy for more than a second.
    // This limit only applies while taps keep arriving less than 200 ms apart.
    private static let maximumInterval: Duration = .seconds(3)

    private(set) var pending: PomodoroLiveActivityPlan?
    private var lastSent: ContinuousClock.Instant?
    private var lastChange: ContinuousClock.Instant?

    mutating func submit(
        _ plan: PomodoroLiveActivityPlan,
        after sent: PomodoroLiveActivityPlan?,
        isAppInFront: Bool,
        at now: ContinuousClock.Instant
    ) -> ContinuousClock.Instant? {
        let previous = pending ?? sent
        pending = nil
        guard isAppInFront, let old = previous?.state, let new = plan.state,
              old.sessionID == new.sessionID, old.stepIndex != new.stepIndex,
              !old.isComplete, !new.isComplete, old.isPaused == new.isPaused,
              previous?.retires == false else {
            lastSent = nil
            lastChange = nil
            return nil
        }

        defer { lastChange = now }
        if let lastChange, now < lastChange + Self.quietPeriod,
           let lastSent, now < lastSent + Self.maximumInterval {
            pending = plan
            return min(now + Self.quietPeriod, lastSent + Self.maximumInterval)
        }
        lastSent = now
        return nil
    }

    mutating func take(at now: ContinuousClock.Instant) -> PomodoroLiveActivityPlan? {
        guard let pending else { return nil }
        self.pending = nil
        lastSent = now
        return pending
    }
}

@MainActor
final class LiveActivityCoordinator: PomodoroLiveActivityCoordinating {
    private typealias ContentState = PomodoroActivityAttributes.ContentState
    private typealias PomodoroActivity = Activity<PomodoroActivityAttributes>

    /// How long a paused step's card stays on the Lock Screen once the app is away, counted from when
    /// it went away.
    ///
    /// A paused step has no end, and once the app is suspended or quit nothing runs it again, so a
    /// live card would stay until iOS ends it after eight hours. The card ends while the app still
    /// runs, with this dismissal date, and iOS removes it then by itself. iOS keeps an ended card for
    /// four hours at most.
    static let pausedCardLifetime: TimeInterval = 15 * 60

    /// How long a paused step's card stays live once the app is away, at most. An ended card leaves the
    /// Dynamic Island at once and can't change, so the card stays live, and in the island, while the app
    /// still runs to end it. iOS suspends the app about 30 s after it goes to the background, which
    /// usually ends the hold before this does.
    static let pausedIslandHold: TimeInterval = 2 * 60

    /// The background time the hold leaves for ending the card before iOS suspends the app.
    static let suspensionMargin: TimeInterval = 5

    private static let logger = Logger(subsystem: "Qi.VibePomodoro", category: "LiveActivity")

    private var lastPlan: PomodoroLiveActivityPlan?
    private var stepBuffer = LiveActivityStepBuffer()
    private var stepDeadline: Task<Void, Never>?
    private var pendingUpdate: Task<Void, Never>?
    /// The live activity this process started or found. Looking it up again costs two system round
    /// trips (`activities` and `areActivitiesEnabled`) on every update.
    private var currentActivity: PomodoroActivity?
    private var stateObservation: Task<Void, Never>?
    /// Sessions whose card the person swiped away. They don't get it back; the next session does.
    private var dismissedSessionIDs: Set<String> = []
    /// The paused card held live while the app is away.
    private var hold: PausedHold?

    /// A paused step's card kept live while the app is away. A background task keeps the app running
    /// meanwhile, so it can end the card before iOS suspends it.
    private struct PausedHold {
        let id = UUID()
        let sessionID: String
        /// When the card went away. The Lock Screen keeps it `pausedCardLifetime` from then.
        let since: Date
        let timer: Task<Void, Never>
        let backgroundTask: UIBackgroundTaskIdentifier

        var dismissalPolicy: ActivityUIDismissalPolicy {
            .after(since.addingTimeInterval(LiveActivityCoordinator.pausedCardLifetime))
        }
    }

    init() {
        // A quit from the app switcher during a hold. iOS gives the app a moment to end the card first;
        // a suspended app gets none, which is why the hold ends before iOS suspends it.
        NotificationCenter.default.addObserver(
            forName: UIApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.retireHeldCardNow(reason: "the app is quitting")
            }
        }
    }

    func sync(session: SessionSnapshot?, now: Date, isAppInFront: Bool) {
        let plan = PomodoroLiveActivityContent.plan(for: session, now: now, isAppInFront: isAppInFront)
        if isAppInFront, plan == (stepBuffer.pending ?? lastPlan) { return }

        stepDeadline?.cancel()
        stepDeadline = nil
        if let deadline = stepBuffer.submit(plan, after: lastPlan, isAppInFront: isAppInFront, at: .now) {
            stepDeadline = Task { [weak self] in
                try? await Task.sleep(until: deadline, clock: .continuous)
                guard !Task.isCancelled else { return }
                self?.flushStep()
            }
        } else {
            enqueue(plan)
        }
    }

    private func flushStep() {
        stepDeadline = nil
        if let latest = stepBuffer.take(at: .now) {
            enqueue(latest)
        }
    }

    private func enqueue(_ plan: PomodoroLiveActivityPlan) {
        // Every update in the queue is another round trip ahead of the one a tap is waiting for.
        if plan == lastPlan {
            return
        }
        lastPlan = plan

        let previousUpdate = pendingUpdate
        pendingUpdate = Task {
            await previousUpdate?.value
            let applied = await apply(plan)
            // iOS refuses to start a card from the background. The next sync asks again, for example
            // when the app comes to the front.
            if !applied, lastPlan == plan {
                lastPlan = nil
            }
        }
    }

    func waitForPendingUpdates() async {
        // Intent replies and background suspension must never wait for the burst window.
        stepDeadline?.cancel()
        flushStep()
        await pendingUpdate?.value
    }

    /// Returns false when the plan needed a new card and iOS didn't start one.
    private func apply(_ plan: PomodoroLiveActivityPlan) async -> Bool {
        guard let state = plan.state else {
            endHold()
            await endAll()
            return true
        }

        guard !dismissedSessionIDs.contains(state.sessionID) else {
            endHold()
            return true
        }

        let content = ActivityContent(state: state, staleDate: state.staleDate)

        if plan.retires {
            return await holdWhileAway(content)
        }
        // Resumed, or the app is back in front: a held card is still live and simply changes.
        endHold()

        if let activity = currentActivity, Self.isLive(activity, for: state.sessionID) {
            await activity.update(content)
            return true
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            await endAll()
            return true
        }

        if let match = PomodoroActivity.activities.first(where: { Self.isLive($0, for: state.sessionID) }) {
            track(match)
            await match.update(content)
            await endOthers(keeping: match)
            return true
        }

        // A summary only replaces a card that is still up, or one that retired while the person used
        // its buttons. It never brings back a card that ended when the app came to the front: the
        // summary is there.
        if state.isComplete, !PomodoroActivity.activities.contains(where: { Self.isRetired($0, for: state.sessionID) }) {
            return true
        }

        guard let activity = request(content) else { return false }
        track(activity)
        // A retired card of the session would otherwise stay on the Lock Screen under the new one.
        await endOthers(keeping: activity)
        return true
    }

    // MARK: - A paused card while the app is away

    /// Keeps a paused step's card live while the app is away and can still end it, so the Dynamic Island
    /// keeps showing it for a while, then retires it: it ends with a dismissal date, and iOS takes it off
    /// the Lock Screen then by itself, even when the app doesn't run again.
    private func holdWhileAway(_ content: ActivityContent<ContentState>) async -> Bool {
        let sessionID = content.state.sessionID

        if let live = liveActivity(for: sessionID) {
            if currentActivity?.id != live.id {
                track(live)
            }
            await live.update(content)
            startHold(for: sessionID)
            return true
        }

        // The card retired already, and an ended card can't change. After Skip on it, the new step
        // needs a new card. iOS starts one for the card's Live Activity intents.
        let retired = PomodoroActivity.activities.filter { Self.isRetired($0, for: sessionID) }
        if retired.contains(where: { $0.content.state == content.state }) {
            return true
        }

        guard let successor = request(content) else { return false }
        track(successor)
        // The retired card would otherwise stay on the Lock Screen under the new one.
        await endOthers(keeping: successor)
        startHold(for: sessionID, restarting: true)
        return true
    }

    /// Starts holding a session's paused card, unless a hold for it is running already.
    private func startHold(for sessionID: String, restarting: Bool = false) {
        if !restarting, hold?.sessionID == sessionID {
            return
        }
        endHold()

        let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Paused Live Activity") { [weak self] in
            // iOS is about to suspend the app, and a suspended app can't end the card any more.
            self?.retireHeldCardNow(reason: "background time ran out")
        }
        let deadline = Date.now.addingTimeInterval(Self.pausedIslandHold)
        let timer = Task { [weak self] in
            await Self.waitForHoldToEnd(deadline: deadline)
            guard !Task.isCancelled else { return }
            self?.retireHeldCardInTurn()
        }
        hold = PausedHold(sessionID: sessionID, since: .now, timer: timer, backgroundTask: backgroundTask)
        Self.logger.notice("Holding the paused card in the Dynamic Island")
    }

    /// Returns when the hold's time is up, or once iOS is about to suspend the app.
    private static func waitForHoldToEnd(deadline: Date) async {
        while !Task.isCancelled, Date.now < deadline {
            let application = UIApplication.shared
            if application.applicationState == .background,
               application.backgroundTimeRemaining < suspensionMargin {
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    /// Ends the held card after the updates already handed over, so it can't overtake a newer plan.
    private func retireHeldCardInTurn() {
        guard let hold else { return }
        // In front, or on the simulator, iOS reports no limit as the largest finite number.
        let backgroundTime = UIApplication.shared.backgroundTimeRemaining
        let backgroundTimeText = backgroundTime > 3600 ? "no limit" : String(format: "%.1f s", backgroundTime)
        Self.logger.notice("Hold over after \(Date.now.timeIntervalSince(hold.since), format: .fixed(precision: 1), privacy: .public) s, background time left: \(backgroundTimeText, privacy: .public)")

        let previousUpdate = pendingUpdate
        pendingUpdate = Task {
            await previousUpdate?.value
            if let held = heldCardToRetire(hold) {
                await held.activity.end(held.content, dismissalPolicy: hold.dismissalPolicy)
            }
            endHold(hold)
        }
    }

    /// Ends the held card at once, for when the app is about to stop running. It waits, up to a couple of
    /// seconds, until the end has gone out.
    private func retireHeldCardNow(reason: String) {
        guard let hold else { return }
        Self.logger.notice("Retiring the held paused card now: \(reason, privacy: .public)")

        if let held = heldCardToRetire(hold) {
            let activityID = held.activity.id
            let content = held.content
            let dismissalPolicy = hold.dismissalPolicy
            let sent = DispatchSemaphore(value: 0)
            Task.detached {
                let activity = Activity<PomodoroActivityAttributes>.activities.first { $0.id == activityID }
                await activity?.end(content, dismissalPolicy: dismissalPolicy)
                sent.signal()
            }
            // The main loop keeps running meanwhile, in case the system answers on it.
            let limit = Date.now.addingTimeInterval(2)
            while sent.wait(timeout: .now()) == .timedOut, Date.now < limit {
                RunLoop.main.run(mode: .default, before: .now.addingTimeInterval(0.02))
            }
        }
        endHold(hold)
    }

    /// The held card and what it ends with, while the plan still has it retire. Its removal at the
    /// dismissal date isn't the person swiping it away, so the card stops being watched.
    private func heldCardToRetire(
        _ hold: PausedHold
    ) -> (activity: PomodoroActivity, content: ActivityContent<ContentState>)? {
        guard let plan = lastPlan,
              plan.retires,
              let state = plan.state,
              state.sessionID == hold.sessionID,
              let live = liveActivity(for: hold.sessionID) else {
            return nil
        }

        stopObserving()
        currentActivity = nil
        return (live, ActivityContent(state: state, staleDate: state.staleDate))
    }

    /// Stops the hold, or only `ended` if it is still the current one, and lets iOS suspend the app.
    private func endHold(_ ended: PausedHold? = nil) {
        guard let hold, ended == nil || ended?.id == hold.id else { return }
        self.hold = nil
        hold.timer.cancel()
        UIApplication.shared.endBackgroundTask(hold.backgroundTask)
    }

    /// The session's live card: the tracked one, or one iOS still lists as live.
    private func liveActivity(for sessionID: String) -> PomodoroActivity? {
        if let currentActivity, Self.isLive(currentActivity, for: sessionID) {
            return currentActivity
        }
        return PomodoroActivity.activities.first { Self.isLive($0, for: sessionID) }
    }

    /// Starts a card. From the background iOS only allows it for a Live Activity intent.
    private func request(_ content: ActivityContent<ContentState>) -> PomodoroActivity? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }

        do {
            return try PomodoroActivity.request(
                attributes: PomodoroActivityAttributes(),
                content: content,
                pushType: nil
            )
        } catch {
            Self.logger.error("Live Activity request failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func isLive(_ activity: PomodoroActivity, for sessionID: String) -> Bool {
        guard activity.content.state.sessionID == sessionID else { return false }
        return activity.activityState == .active || activity.activityState == .stale
    }

    /// Ended but still on the Lock Screen until its dismissal date.
    private static func isRetired(_ activity: PomodoroActivity, for sessionID: String) -> Bool {
        activity.content.state.sessionID == sessionID && activity.activityState == .ended
    }

    private func track(_ activity: PomodoroActivity) {
        currentActivity = activity
        stateObservation?.cancel()

        let sessionID = activity.content.state.sessionID
        stateObservation = Task { [weak self] in
            for await activityState in activity.activityStateUpdates {
                guard activityState == .dismissed || activityState == .ended else { continue }
                if activityState == .dismissed {
                    self?.dismissedSessionIDs.insert(sessionID)
                }
                if self?.currentActivity?.id == activity.id {
                    self?.currentActivity = nil
                }
            }
        }
    }

    private func stopObserving() {
        stateObservation?.cancel()
        stateObservation = nil
    }

    /// Takes every other card away at once, retired ones included.
    private func endOthers(keeping kept: PomodoroActivity) async {
        for activity in PomodoroActivity.activities where activity.id != kept.id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func endAll() async {
        currentActivity = nil
        stopObserving()

        for activity in PomodoroActivity.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
