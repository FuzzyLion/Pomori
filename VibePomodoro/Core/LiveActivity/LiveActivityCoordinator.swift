import ActivityKit
import Foundation
import os

/// Keeps the Live Activity in step with the active session. Like reminders it is a side effect of
/// store state: it never owns timing or transitions.
@MainActor
protocol PomodoroLiveActivityCoordinating: AnyObject {
    /// Starts, updates, or ends the Live Activity to match the session. A finished session keeps its
    /// card, with the summary, only when `showsCompletion` is true.
    func sync(session: SessionSnapshot?, now: Date, showsCompletion: Bool)
    /// Waits until the changes handed over so far have reached the system. A control's intent waits
    /// for this before returning, because iOS may suspend the app right after.
    func waitForPendingUpdates() async
}

@MainActor
final class NoopLiveActivityCoordinator: PomodoroLiveActivityCoordinating {
    func sync(session: SessionSnapshot?, now: Date, showsCompletion: Bool) {}
    func waitForPendingUpdates() async {}
}

@MainActor
final class LiveActivityCoordinator: PomodoroLiveActivityCoordinating {
    private typealias ContentState = PomodoroActivityAttributes.ContentState

    private static let logger = Logger(subsystem: "Qi.VibePomodoro", category: "LiveActivity")

    private var hasSynced = false
    private var lastState: ContentState?
    private var pendingUpdate: Task<Void, Never>?
    /// The activity this process started or found. Looking it up again costs two system round trips
    /// (`activities` and `areActivitiesEnabled`) on every update.
    private var currentActivity: Activity<PomodoroActivityAttributes>?
    private var stateObservation: Task<Void, Never>?
    /// Sessions whose card the person swiped away. They don't get it back; the next session does.
    private var dismissedSessionIDs: Set<String> = []

    func sync(session: SessionSnapshot?, now: Date, showsCompletion: Bool) {
        let state = PomodoroLiveActivityContent.state(for: session, now: now, showsCompletion: showsCompletion)

        // Every update in the queue is another round trip ahead of the one a tap is waiting for.
        if hasSynced, state == lastState {
            return
        }
        hasSynced = true
        lastState = state

        let previousUpdate = pendingUpdate
        pendingUpdate = Task {
            await previousUpdate?.value
            await apply(state)
        }
    }

    func waitForPendingUpdates() async {
        await pendingUpdate?.value
    }

    private func apply(_ state: ContentState?) async {
        guard let state else {
            await endAll()
            return
        }

        guard !dismissedSessionIDs.contains(state.sessionID) else {
            return
        }

        let content = ActivityContent(state: state, staleDate: state.staleDate)

        if let activity = currentActivity, Self.isLive(activity, for: state.sessionID) {
            await activity.update(content)
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            await endAll()
            return
        }

        var match: Activity<PomodoroActivityAttributes>?
        for activity in Activity<PomodoroActivityAttributes>.activities {
            if match == nil, Self.isLive(activity, for: state.sessionID) {
                match = activity
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }

        if let match {
            track(match)
            await match.update(content)
            return
        }

        // A summary only replaces a card that is still up. It never starts one: the card ended when
        // the app came to the front, and iOS doesn't start Live Activities from the background.
        guard !state.isComplete else { return }

        do {
            let activity = try Activity<PomodoroActivityAttributes>.request(
                attributes: PomodoroActivityAttributes(),
                content: content,
                pushType: nil
            )
            track(activity)
        } catch {
            Self.logger.error("Live Activity request failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func isLive(_ activity: Activity<PomodoroActivityAttributes>, for sessionID: String) -> Bool {
        guard activity.content.state.sessionID == sessionID else { return false }
        return activity.activityState == .active || activity.activityState == .stale
    }

    private func track(_ activity: Activity<PomodoroActivityAttributes>) {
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

    private func endAll() async {
        currentActivity = nil
        stateObservation?.cancel()
        stateObservation = nil

        for activity in Activity<PomodoroActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
