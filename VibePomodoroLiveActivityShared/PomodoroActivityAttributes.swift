import ActivityKit
import Foundation

/// What the Live Activity shows. Compiled into the app and the widget extension.
///
/// `PomodoroStore` stays the only owner of the session, and `targetEndDate` the only timing truth. This
/// carries a rendering of the current step into the extension, plus the step after it: when the
/// content goes stale at the step's end before the app has run, the extension can show what runs next.
/// iOS marks content stale on a best-effort basis, so nothing depends on that switch.
nonisolated struct PomodoroActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var sessionID: String
        var stepIndex: Int
        var phase: PomodoroActivityPhase
        var roundNumber: Int
        var targetRounds: Int
        var isPaused: Bool
        /// The current step's planned length.
        var stepDuration: TimeInterval
        /// When the current step ends while it runs. Nil while paused.
        var stepEndDate: Date?
        /// What is left of the current step while paused.
        var pausedRemaining: TimeInterval?
        /// The step after the current one, if the session has one.
        var next: NextStep?
        /// The session has ended. The card shows `summary` instead of a step.
        var isComplete: Bool = false
        /// What the session recorded. It also comes with the final step: that step is a long break,
        /// so the focus total no longer changes, and a card that goes stale at its end can show the
        /// summary before the app has run.
        var summary: SessionSummary?

        /// The current step's interval while it runs. It starts at the end minus the planned length,
        /// so the vessel's fill matches the elapsed share after pauses too.
        var stepInterval: ClosedRange<Date>? {
            guard !isPaused, let stepEndDate else { return nil }
            return stepEndDate.addingTimeInterval(-stepDuration)...stepEndDate
        }

        /// The next step's interval, if the session runs on without a pause.
        var nextInterval: ClosedRange<Date>? {
            guard !isPaused, let stepEndDate, let next else { return nil }
            return stepEndDate...stepEndDate.addingTimeInterval(next.duration)
        }

        /// How full the vessel stands while paused.
        var pausedFillFraction: Double {
            guard stepDuration > 0 else { return 0 }
            return min(1, max(0, 1 - (pausedRemaining ?? stepDuration) / stepDuration))
        }

        /// The content goes stale when the current step should have ended.
        var staleDate: Date? {
            isPaused ? nil : stepEndDate
        }
    }

    nonisolated struct NextStep: Codable, Hashable, Sendable {
        var phase: PomodoroActivityPhase
        var roundNumber: Int
        var duration: TimeInterval
    }

    /// A finished session's summary, as on Focus and in the session-complete notification.
    nonisolated struct SessionSummary: Codable, Hashable, Sendable {
        /// The recorded focus time.
        var focusTime: TimeInterval
        /// Focus blocks that ran their full planned length.
        var completedFocusBlocks: Int
        /// The recorded focus as a share of the planned focus, from 0 to 1.
        var focusShare: Double
    }
}

/// The phases as the extension knows them. `SessionPhase` belongs to the app's main-actor code, and
/// ActivityKit encodes this state off the main actor.
nonisolated enum PomodoroActivityPhase: String, Codable, Hashable, Sendable {
    case focus
    case shortBreak
    case longBreak

    var title: String {
        switch self {
        case .focus:
            return "Focus"
        case .shortBreak:
            return "Short Break"
        case .longBreak:
            return "Long Break"
        }
    }
}
