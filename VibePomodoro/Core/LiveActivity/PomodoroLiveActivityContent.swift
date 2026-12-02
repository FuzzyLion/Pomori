import Foundation

/// Turns the active session into what the Live Activity shows. A Live Activity exists only while a step
/// is running or paused: a fresh session waits for Start, and a finished one has its summary in the app.
enum PomodoroLiveActivityContent {
    static func state(for session: SessionSnapshot?, now: Date) -> PomodoroActivityAttributes.ContentState? {
        guard let session,
              session.runState == .running || session.runState == .paused,
              let step = session.currentStep else {
            return nil
        }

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
            }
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
