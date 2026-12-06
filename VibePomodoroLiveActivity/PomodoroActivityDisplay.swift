import SwiftUI

/// What one rendering of the Live Activity shows.
///
/// The content describes the step that was current when the app last updated it. Once iOS marks the
/// content stale at that step's end, the card shows the step after it, whose interval is known from
/// the same content. After the final step it shows the session's summary, which comes with that step.
/// iOS marks staleness on a best-effort basis, and the app replaces the content whenever it runs,
/// with the summary itself once the session has ended.
struct PomodoroActivityDisplay {
    let state: PomodoroActivityAttributes.ContentState
    let isStale: Bool

    /// The current step has ended and its successor is shown instead.
    var showsNextStep: Bool {
        isStale && !state.isPaused && state.next != nil
    }

    /// The session has ended: the app says so, or the final step ran out before the app could.
    var isFinished: Bool {
        state.isComplete || (isStale && !state.isPaused && state.next == nil)
    }

    /// What the session recorded, shown once it has ended.
    var summary: PomodoroActivityAttributes.SessionSummary? {
        isFinished ? state.summary : nil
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

    /// How full the vessel stands when nothing is running. After the session it holds the share of
    /// the planned focus that was recorded, as on Focus.
    var restingFill: Double {
        guard isFinished else { return state.pausedFillFraction }
        return Self.summaryFill(forFocusShare: summary?.focusShare ?? 1)
    }

    /// The same curve as `BubbleLiquidVisualState.restingFillRatio(forFocusShare:)` in the app: a met
    /// plan rests just below the rim, so the surface still shows.
    private static func summaryFill(forFocusShare share: Double) -> Double {
        let clampedShare = share.isFinite ? min(1, max(0, share)) : 0
        return 0.12 + pow(clampedShare, 1.28) * (0.86 - 0.12)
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

    /// The title the headline shows. Session complete doesn't fit beside the vessel at the headline's
    /// size, so it reads Complete there; VoiceOver keeps the longer title.
    var shortTitle: String {
        isFinished ? "Complete" : phase.title
    }

    /// The step is paused and its countdown holds still.
    var isPaused: Bool {
        state.isPaused
    }

    var roundText: String {
        "Round \(roundNumber) of \(state.targetRounds)"
    }

    /// The line under the title: the round, or after the session its completed focus blocks, worded
    /// as on Focus and in the session-complete notification.
    var detailText: String? {
        guard isFinished else { return roundText }
        return summary.map {
            FocusCompletionFormatting.focusBlocksText(
                completed: $0.completedFocusBlocks,
                targetRounds: state.targetRounds
            )
        }
    }

    /// The summary's line without focus, for where the full line doesn't fit: under the camera in the
    /// expanded island, 10 of 10 focus blocks is a few points too wide. Nil before the session ends.
    var shortDetailText: String? {
        guard isFinished else { return nil }
        return summary.map {
            FocusCompletionFormatting.blocksText(
                completed: $0.completedFocusBlocks,
                targetRounds: state.targetRounds
            )
        }
    }

    /// The recorded focus time, as numbers and units: 1h 40m.
    var focusedTotalParts: [FocusCompletionFormatting.DurationPart]? {
        summary.map { FocusCompletionFormatting.durationParts($0.focusTime) }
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
            guard let summary, let detailText else { return title }
            let focused = FocusCompletionFormatting.accessibilityDurationText(summary.focusTime)
            return "\(title), \(focused) focused, \(detailText)"
        }
        return isPaused ? "\(title), Paused, \(roundText)" : "\(title), \(roundText)"
    }
}

/// The palette the Lock Screen card draws with. On iOS 27 the card's appearance follows the wallpaper,
/// not the system's Light or Dark setting: a light wallpaper gives it a light appearance, and a dark
/// wallpaper or the Always-On display a dark one. The island and StandBy are always dark.
enum PomodoroActivityAppearance {
    case dark
    case light
}

extension EnvironmentValues {
    /// Set by the Lock Screen card. The island and StandBy keep the default.
    @Entry var pomodoroActivityAppearance: PomodoroActivityAppearance = .dark
}

enum PomodoroActivityStyle {
    /// The countdown's face, as in the vessel on Focus.
    static let numeralFontName = "Didot-Bold"

    /// Deep warm charcoal, near the app's dark background.
    static let cardBackground = Color(red: 0.09, green: 0.09, blue: 0.11).opacity(0.9)
    static let glassStroke = Color.white.opacity(0.55)
    static let secondaryText = Color.white.opacity(0.62)

    // The expanded island and the Lock Screen card share one set of sizes, so the two read as the
    // same object. The headline's fonts are set in `PomodoroActivityHeadline`.
    /// The vessel, about as tall as what stands beside it: the countdown and the buttons in the
    /// island, the headline and the countdown on the card.
    static let vesselSize: CGFloat = 88
    static let vesselLineWidth: CGFloat = 1.4
    static let countdownSize: CGFloat = 36
    static let controlSymbolSize: CGFloat = 14
    static let focusedTotalSize: CGFloat = 26

    // On the Always-On display the card keeps its layout and only its light goes down: the liquid and the
    // glass dim, the buttons show as unavailable, and the secondary text recedes. The phase name and
    // the countdown stay as they are.
    static let alwaysOnGlassStroke = Color.white.opacity(0.38)
    static let alwaysOnSecondaryText = Color.white.opacity(0.45)

    /// The liquid in dim light: the same hue, darker and more saturated, as colored liquid looks with
    /// less light on it. Fading the phase color instead mixed it with the gray card, and amber turned khaki.
    static func alwaysOnLiquid(for phase: PomodoroActivityPhase) -> Color {
        switch phase {
        case .focus:
            return Color(red: 0.55, green: 0.40, blue: 0.14)
        case .shortBreak:
            return Color(red: 0.30, green: 0.45, blue: 0.55)
        case .longBreak:
            return Color(red: 0.27, green: 0.47, blue: 0.39)
        }
    }

    // StandBy draws the Lock Screen view at twice its size. Measured on an iPhone 14 Pro, the view gets
    // about 363 points across (iOS keeps about 64 screen points clear at each side), and its lowest
    // 18 points or so fall under the home indicator and are cut off.
    /// The vessel in StandBy: as tall as the visible height allows with a margin, and narrow enough that
    /// Short Break still fits beside it on a 14 Pro.
    static let standByVesselSize: CGFloat = 124
    /// The countdown in StandBy's vessel, about as wide in the glass as on Focus.
    static let standByCountdownSize: CGFloat = 36
    static let standByFocusedTotalSize: CGFloat = 29
    /// The phase in StandBy, a step below the card's. At the card's size Long Break and Short Break ended
    /// about 11 points from the glass in the narrow canvas; this leaves about 25.
    static let standByTitleFont = Font.headline

    /// The liquid in StandBy: a darker shade of the phase color, as in the app's dark mode, so the digits
    /// under the surface keep their contrast and the screen doesn't glow on a nightstand.
    static func standByLiquid(for phase: PomodoroActivityPhase) -> Color {
        switch phase {
        case .focus:
            return Color(red: 0.38, green: 0.30, blue: 0.17)
        case .shortBreak:
            return Color(red: 0.24, green: 0.31, blue: 0.37)
        case .longBreak:
            return Color(red: 0.22, green: 0.33, blue: 0.29)
        }
    }

    // On a light wallpaper the card becomes a slice of the app's light Focus page: the page's near-white,
    // a gray glass outline, the countdown in dark ink, and the phase names in darker shades of the phase
    // colors. The liquid keeps the phase color, so the vessel stays the strongest color on the card.
    /// The light card's surface. The card paints it over the fixed charcoal tint instead of changing the
    /// tint: on iOS 27 a tint that changes with the appearance isn't redrawn when the wallpaper changes,
    /// and switching to a dark wallpaper left a light tint behind white text until the app's next update.
    /// The surface is redrawn with the text, so the two always match.
    static let lightCardSurface = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let lightGlassStroke = Color(red: 0.24, green: 0.24, blue: 0.27).opacity(0.30)
    static let lightSecondaryText = Color(red: 0.24, green: 0.24, blue: 0.27).opacity(0.75)
    static let lightPrimaryText = Color(red: 0.22, green: 0.21, blue: 0.20)

    /// Phase names and buttons on the light card: each phase color darkened to about 5:1 on the surface.
    static func lightInk(for phase: PomodoroActivityPhase) -> Color {
        switch phase {
        case .focus:
            return Color(red: 0.50, green: 0.38, blue: 0.17)
        case .shortBreak:
            return Color(red: 0.26, green: 0.42, blue: 0.54)
        case .longBreak:
            return Color(red: 0.23, green: 0.47, blue: 0.37)
        }
    }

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
