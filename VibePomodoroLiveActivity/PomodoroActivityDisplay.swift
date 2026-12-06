import SwiftUI

/// What one rendering of the Live Activity shows: one step of a running session, a paused step, or the
/// session's summary.
///
/// iOS doesn't redraw the card when a step ends unless the app runs. So a running card is drawn as a few
/// layers, the step running when it's drawn and the ones after it, each shown only during its own time
/// (`pomodoroActivityShown(for:)`), and the card follows the session while the app is suspended or quit.
/// When the last of them ends, the content goes stale and iOS draws the card again, from that moment.
struct PomodoroActivityDisplay {
    let state: PomodoroActivityAttributes.ContentState
    /// When iOS draws the card.
    let now: Date
    /// The layer this rendering is. Nil for a paused step, a finished session, and the card as a whole.
    let layer: PomodoroActivityAttributes.CardLayer?

    /// The content as a whole.
    init(state: PomodoroActivityAttributes.ContentState, now: Date = .now) {
        self.init(state: state, now: now, layer: nil)
    }

    private init(
        state: PomodoroActivityAttributes.ContentState,
        now: Date,
        layer: PomodoroActivityAttributes.CardLayer?
    ) {
        self.state = state
        self.now = now
        self.layer = layer
    }

    /// One rendering per layer while the session runs. A paused step and the summary have one.
    var steps: [PomodoroActivityDisplay] {
        guard !isFinished else { return [self] }
        let layers = state.layers(at: now)
        guard layers.count > 1 else { return [self] }
        return layers.map { PomodoroActivityDisplay(state: state, now: now, layer: $0) }
    }

    /// The step this rendering shows: its layer's, or for the card as a whole the step running when it's
    /// drawn. The summary's layer keeps the final step, whose vessel holds the summary. Nil while paused
    /// and after the session.
    var step: PomodoroActivityAttributes.ScheduledStep? {
        if let layer {
            return layer.step ?? state.schedule.last
        }
        return isFinished ? nil : state.layers(at: now).first?.step
    }

    /// The session has ended: the app says so, the session ran out before the app could, or this is
    /// the summary's layer.
    var isFinished: Bool {
        if let layer {
            return layer.step == nil
        }
        if state.isComplete {
            return true
        }
        guard !state.isPaused, let end = state.sessionEndDate else { return false }
        return now >= end
    }

    /// When the card shows this rendering.
    var window: PomodoroActivityWindow {
        PomodoroActivityWindow(from: layer?.shownFrom, until: layer?.shownUntil)
    }

    /// The running steps this card draws as layers. Empty when it draws one state: a paused step, the
    /// summary, a single step, or a layer itself.
    var stepLayers: [PomodoroActivityDisplay] {
        guard layer == nil else { return [] }
        let all = steps
        guard all.count > 1 else { return [] }
        return all.filter { $0.layer?.step != nil }
    }

    /// The summary's layer, when the session ends within the layers.
    var summaryLayer: PomodoroActivityDisplay? {
        guard layer == nil else { return nil }
        let all = steps
        guard all.count > 1 else { return nil }
        return all.first { $0.layer?.step == nil }
    }

    /// The step layers grouped by `key`, in the order they first show, each with every stretch of time
    /// one of its steps shows. A step's neighbors with the same key join its stretch.
    func stepGroups<Key: Hashable>(by key: (PomodoroActivityDisplay) -> Key) -> [PomodoroActivityGroup] {
        var groups: [PomodoroActivityGroup] = []
        var indexByKey: [Key: Int] = [:]
        for step in stepLayers {
            let value = key(step)
            if let index = indexByKey[value] {
                groups[index].add(step.window)
            } else {
                indexByKey[value] = groups.count
                groups.append(PomodoroActivityGroup(display: step, windows: [step.window]))
            }
        }
        return groups
    }

    /// The card pinned to the step running when it's drawn, with no layers: StandBy draws the card at
    /// twice the size, where layers would cost too much.
    var pinnedToCurrentStep: PomodoroActivityDisplay {
        guard layer == nil, let current = stepLayers.first?.layer?.step else { return self }
        return PomodoroActivityDisplay(
            state: state,
            now: now,
            layer: PomodoroActivityAttributes.CardLayer(step: current, shownFrom: nil, shownUntil: nil)
        )
    }

    /// What the session recorded, shown once it has ended.
    var summary: PomodoroActivityAttributes.SessionSummary? {
        isFinished ? state.summary : nil
    }

    var phase: PomodoroActivityPhase {
        step?.phase ?? state.phase
    }

    var roundNumber: Int {
        step?.roundNumber ?? state.roundNumber
    }

    /// The step a Skip button acts on.
    var stepIndex: Int {
        step?.stepIndex ?? state.stepIndex
    }

    /// The running interval behind the countdown and the rising liquid. Nil while paused or finished.
    var interval: ClosedRange<Date>? {
        isFinished ? nil : step?.interval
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

/// When a layer shows: from a date until a date. Nil ends are open.
struct PomodoroActivityWindow: Hashable {
    var from: Date?
    var until: Date?

    /// Shows all the time.
    var isAlways: Bool {
        from == nil && until == nil
    }
}

/// Steps that draw the same thing, shown whenever one of them shows.
struct PomodoroActivityGroup {
    /// The first of the steps, which the group is drawn from.
    let display: PomodoroActivityDisplay
    private(set) var windows: [PomodoroActivityWindow]

    init(display: PomodoroActivityDisplay, windows: [PomodoroActivityWindow]) {
        self.display = display
        self.windows = windows
    }

    /// Joins a window that starts where the last one ends, and adds any other.
    mutating func add(_ window: PomodoroActivityWindow) {
        if let last = windows.last, let end = last.until, window.from == end {
            windows[windows.count - 1].until = window.until
        } else {
            windows.append(window)
        }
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
    /// How long one step takes to sweep over the one before when a step ends.
    static let stepSwitchDuration: TimeInterval = 0.4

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
