import Foundation

/// Turns the active session into what the Live Activity shows. A Live Activity exists while a step is
/// running or paused, and a fresh session waits for Start. Once the session ends, the card shows its
/// summary, but only while the app isn't in front: opening the app shows the summary there, so the
/// card ends.
enum PomodoroLiveActivityContent {
    /// - Parameter showsCompletion: Whether a finished session keeps its card. The store passes true
    ///   while the app isn't in front.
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
        let nextIndex = session.currentStepIndex + 1
        let next = session.steps.indices.contains(nextIndex) ? session.steps[nextIndex] : nil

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
            next: next.map {
                PomodoroActivityAttributes.NextStep(
                    phase: PomodoroActivityPhase($0.phase),
                    roundNumber: $0.roundNumber,
                    duration: $0.plannedDuration
                )
            },
            summary: next == nil ? summary(for: session, now: now) : nil
        )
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
            next: nil,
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
