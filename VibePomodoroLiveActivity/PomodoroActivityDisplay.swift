import SwiftUI

/// What one rendering of the Live Activity shows.
///
/// The content describes the step that was current when the app last updated it. Once iOS marks the
/// content stale at that step's end, the card shows the step after it, whose interval is known from
/// the same content. After the session's final step it reads Session complete. iOS marks staleness on
/// a best-effort basis, and the app replaces the content whenever it runs.
struct PomodoroActivityDisplay {
    let state: PomodoroActivityAttributes.ContentState
    let isStale: Bool

    /// The current step has ended and its successor is shown instead.
    var showsNextStep: Bool {
        isStale && !state.isPaused && state.next != nil
    }

    /// The final step has ended.
    var isFinished: Bool {
        isStale && !state.isPaused && state.next == nil
    }

    var phase: PomodoroActivityPhase {
        showsNextStep ? (state.next?.phase ?? state.phase) : state.phase
    }

    var roundNumber: Int {
        showsNextStep ? (state.next?.roundNumber ?? state.roundNumber) : state.roundNumber
    }

    /// The step a Skip button acts on.
    var stepIndex: Int {
        showsNextStep ? state.stepIndex + 1 : state.stepIndex
    }

    /// The running interval behind the countdown and the rising liquid. Nil while paused or finished.
    var interval: ClosedRange<Date>? {
        if isFinished {
            return nil
        }
        return showsNextStep ? state.nextInterval : state.stepInterval
    }

    /// How full the vessel stands when nothing is running.
    var restingFill: Double {
        isFinished ? 1 : state.pausedFillFraction
    }

    var remaining: TimeInterval {
        isFinished ? 0 : (state.pausedRemaining ?? state.stepDuration)
    }

    var sessionPhase: SessionPhase {
        switch phase {
        case .focus:
            return .focus
        case .shortBreak:
            return .shortBreak
        case .longBreak:
            return .longBreak
        }
    }

    /// The phase, or Session complete after the final step. The headline adds Paused.
    var title: String {
        isFinished ? "Session complete" : phase.title
    }

    /// The step is paused and its countdown holds still.
    var isPaused: Bool {
        state.isPaused
    }

    var roundText: String {
        "Round \(roundNumber) of \(state.targetRounds)"
    }

    var showsControls: Bool {
        !isFinished
    }

    var tint: Color {
        PomodoroActivityStyle.tint(for: phase)
    }

    var titleColor: Color {
        PomodoroActivityStyle.titleColor(for: phase)
    }

    /// One summary for VoiceOver; the countdown reads itself.
    var accessibilitySummary: String {
        if isFinished {
            return title
        }
        return isPaused ? "\(title), Paused, \(roundText)" : "\(title), \(roundText)"
    }
}

enum PomodoroActivityStyle {
    /// The countdown's face, as in the vessel on Focus.
    static let numeralFontName = "Didot-Bold"

    /// Deep warm charcoal, near the app's dark background.
    static let cardBackground = Color(red: 0.09, green: 0.09, blue: 0.11).opacity(0.9)
    static let glassStroke = Color.white.opacity(0.55)
    static let secondaryText = Color.white.opacity(0.62)

    /// The phase colors from the app: Amber Gold, Soft Mist, Soft Jade.
    static func tint(for phase: PomodoroActivityPhase) -> Color {
        switch phase {
        case .focus:
            return Color(red: 0.85, green: 0.70, blue: 0.40)
        case .shortBreak:
            return Color(red: 0.71, green: 0.82, blue: 0.90)
        case .longBreak:
            return Color(red: 0.66, green: 0.80, blue: 0.74)
        }
    }

    /// Phase names on the dark card. Focus uses the app's dark-mode amber ink; mist and jade are
    /// already light enough.
    static func titleColor(for phase: PomodoroActivityPhase) -> Color {
        switch phase {
        case .focus:
            return Color(red: 0.90, green: 0.77, blue: 0.51)
        case .shortBreak, .longBreak:
            return tint(for: phase)
        }
    }
}
