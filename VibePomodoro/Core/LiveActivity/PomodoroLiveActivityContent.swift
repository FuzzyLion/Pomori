import Foundation

/// What the Live Activity should be: what it shows, and whether it retires.
struct PomodoroLiveActivityPlan: Equatable {
    var state: PomodoroActivityAttributes.ContentState?
    /// A paused step while the app isn't in front. The card stays live, and in the Dynamic Island, while
    /// the app can still end it, then ends, and iOS takes it off the Lock Screen later by itself.
    var retires: Bool
}

/// Turns the active session into what the Live Activity shows. A Live Activity exists while a step is
/// running or paused, and a fresh session waits for Start. Once the session ends, the card shows its
/// summary, but only while the app isn't in front: opening the app shows the summary there, so the
/// card ends.
enum PomodoroLiveActivityContent {
    /// Whether the app is in front decides two things the session can't: a finished session keeps its
    /// card only while the app is away, and a paused step's card retires once the app leaves the
    /// front. Soon nothing runs the app, so a paused card that stayed live would stay for hours.
    static func plan(
        for session: SessionSnapshot?,
        now: Date,
        isAppInFront: Bool
    ) -> PomodoroLiveActivityPlan {
        let state = state(for: session, now: now, showsCompletion: !isAppInFront)
        return PomodoroLiveActivityPlan(state: state, retires: state?.isPaused == true && !isAppInFront)
    }

    /// - Parameter showsCompletion: Whether a finished session keeps its card: true while the app
    ///   isn't in front.
    static func state(
        for session: SessionSnapshot?,
        now: Date,
        showsCompletion: Bool = false
    ) -> PomodoroActivityAttributes.ContentState? {
        guard let session else { return nil }

        switch session.runState {
        case .running, .paused:
            return stepState(for: session, now: now)
        case .completed:
            return showsCompletion ? completedState(for: session, now: now) : nil
        case .idle:
            return nil
        }
    }

    private static func stepState(
        for session: SessionSnapshot,
        now: Date
    ) -> PomodoroActivityAttributes.ContentState? {
        guard let step = session.currentStep else { return nil }

        let isPaused = session.runState == .paused
        let upcoming = session.steps.dropFirst(session.currentStepIndex + 1).map {
            PomodoroActivityAttributes.NextStep(
                phase: PomodoroActivityPhase($0.phase),
                roundNumber: $0.roundNumber,
                duration: $0.plannedDuration
            )
        }

        return PomodoroActivityAttributes.ContentState(
            sessionID: session.id.uuidString,
            stepIndex: session.currentStepIndex,
            phase: PomodoroActivityPhase(step.phase),
            roundNumber: step.roundNumber,
            targetRounds: session.targetRounds,
            isPaused: isPaused,
            stepDuration: step.plannedDuration,
            stepEndDate: isPaused ? nil : session.targetEndDate,
            pausedRemaining: isPaused ? session.remainingDuration(now: now) : nil,
            upcoming: upcoming,
            summary: isPaused ? nil : summaryAtTheEnd(of: session)
        )
    }

    /// What a running session will have recorded once it runs out, worked out by the engine itself, so
    /// it matches the summary the app shows then.
    private static func summaryAtTheEnd(
        of session: SessionSnapshot
    ) -> PomodoroActivityAttributes.SessionSummary? {
        var finished = session
        _ = PomodoroEngine.reconcile(session: &finished, now: .distantFuture)
        guard finished.runState == .completed else { return nil }
        return summary(for: finished, now: .distantFuture)
    }

    private static func completedState(
        for session: SessionSnapshot,
        now: Date
    ) -> PomodoroActivityAttributes.ContentState? {
        // A session finished early still has a current step; one that ran out is past its last.
        guard let step = session.currentStep ?? session.steps.last else { return nil }

        return PomodoroActivityAttributes.ContentState(
            sessionID: session.id.uuidString,
            stepIndex: session.currentStepIndex,
            phase: PomodoroActivityPhase(step.phase),
            roundNumber: step.roundNumber,
            targetRounds: session.targetRounds,
            isPaused: false,
            stepDuration: step.plannedDuration,
            stepEndDate: nil,
            pausedRemaining: nil,
            isComplete: true,
            summary: summary(for: session, now: now)
        )
    }

    /// The same numbers as the summary on Focus: the share is of the focus time the session planned.
    private static func summary(
        for session: SessionSnapshot,
        now: Date
    ) -> PomodoroActivityAttributes.SessionSummary {
        let statistics = session.statistics(now: now)
        let plannedFocusTime = session.steps
            .filter { $0.phase == .focus }
            .reduce(0) { $0 + $1.plannedDuration }

        return PomodoroActivityAttributes.SessionSummary(
            focusTime: statistics.focusTime,
            completedFocusBlocks: statistics.completedFocusCount,
            focusShare: plannedFocusTime > 0 ? min(1, statistics.focusTime / plannedFocusTime) : 0
        )
    }
}

extension PomodoroActivityPhase {
    init(_ phase: SessionPhase) {
        switch phase {
        case .focus:
            self = .focus
        case .shortBreak:
            self = .shortBreak
        case .longBreak:
            self = .longBreak
        }
    }
}
