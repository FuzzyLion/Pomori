import ActivityKit
import Foundation
import os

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

@MainActor
final class LiveActivityCoordinator: PomodoroLiveActivityCoordinating {
    private typealias ContentState = PomodoroActivityAttributes.ContentState
    private typealias PomodoroActivity = Activity<PomodoroActivityAttributes>

    /// How long a paused step's card stays on the Lock Screen after the app leaves the front.
    ///
    /// A paused step has no end, and once the app is suspended or quit nothing runs it again, so a
    /// live card would stay until iOS ends it after eight hours. The card ends as the app leaves
    /// instead, with this dismissal date, and iOS removes it then by itself. iOS keeps an ended card
    /// for four hours at most. An ended card leaves the Dynamic Island at once and can't change.
    static let pausedCardLifetime: TimeInterval = 20 * 60

    private static let logger = Logger(subsystem: "Qi.VibePomodoro", category: "LiveActivity")

    private var lastPlan: PomodoroLiveActivityPlan?
    private var pendingUpdate: Task<Void, Never>?
    /// The live activity this process started or found. Looking it up again costs two system round
    /// trips (`activities` and `areActivitiesEnabled`) on every update.
    private var currentActivity: PomodoroActivity?
    private var stateObservation: Task<Void, Never>?
    /// Sessions whose card the person swiped away. They don't get it back; the next session does.
    private var dismissedSessionIDs: Set<String> = []

    func sync(session: SessionSnapshot?, now: Date, isAppInFront: Bool) {
        let plan = PomodoroLiveActivityContent.plan(for: session, now: now, isAppInFront: isAppInFront)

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
        await pendingUpdate?.value
    }

    /// Returns false when the plan needed a new card and iOS didn't start one.
    private func apply(_ plan: PomodoroLiveActivityPlan) async -> Bool {
        guard let state = plan.state else {
            await endAll()
            return true
        }

        guard !dismissedSessionIDs.contains(state.sessionID) else {
            return true
        }

        let content = ActivityContent(state: state, staleDate: state.staleDate)

        if plan.retires {
            return await retire(with: content)
        }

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

    /// Ends a paused step's card with a dismissal date, so iOS takes it off the Lock Screen even
    /// when the app doesn't run again.
    private func retire(with content: ActivityContent<ContentState>) async -> Bool {
        let sessionID = content.state.sessionID
        let dismissalPolicy = ActivityUIDismissalPolicy.after(.now.addingTimeInterval(Self.pausedCardLifetime))

        // Its removal at that date isn't the person swiping it away.
        stopObserving()
        let tracked = currentActivity
        currentActivity = nil

        let live = tracked.flatMap { Self.isLive($0, for: sessionID) ? $0 : nil }
            ?? PomodoroActivity.activities.first { Self.isLive($0, for: sessionID) }
        if let live {
            await live.end(content, dismissalPolicy: dismissalPolicy)
            return true
        }

        // The card retired already, and an ended card can't change. After Skip on it, the new step
        // needs a new card, retired at once. iOS starts one for the card's Live Activity intents.
        let retired = PomodoroActivity.activities.filter { Self.isRetired($0, for: sessionID) }
        if retired.contains(where: { $0.content.state == content.state }) {
            return true
        }

        guard let successor = request(content) else { return false }
        await successor.end(content, dismissalPolicy: dismissalPolicy)
        await endOthers(keeping: successor)
        return true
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
