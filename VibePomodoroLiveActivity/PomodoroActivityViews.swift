import AppIntents
import SwiftUI
import WidgetKit

/// The phase's own vessel outline from Focus, with liquid that rises through the step.
///
/// A Live Activity can't run the app's shader or a timer of its own. The liquid is a system progress
/// bar turned upright and masked to the vessel: iOS advances it from the step's interval, so it rises
/// while the app is suspended.
///
/// On the Always-On display the liquid takes a deeper shade of the phase color and the glass dims, so
/// the vessel is no longer the brightest thing on the dimmed Lock Screen.
struct PomodoroActivityVessel: View {
    let display: PomodoroActivityDisplay
    var lineWidth: CGFloat = 1.2
    /// The liquid's color where a presentation sets its own, as StandBy does. Nil uses the phase color,
    /// or its Always-On shade.
    var liquidColor: Color? = nil

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.pomodoroActivityAppearance) private var appearance

    var body: some View {
        ZStack {
            if display.stepLayers.isEmpty {
                liquid(display)
                outline(display)
            } else {
                // Each step's liquid follows its own interval; the outline changes only with the phase.
                PomodoroActivityShared(display: display, key: \.stepIndex) { liquid($0) }
                PomodoroActivityShared(display: display, key: \.phase) { outline($0) }
            }
        }
        .accessibilityHidden(true)
    }

    private func liquid(_ display: PomodoroActivityDisplay) -> some View {
        PomodoroActivityLiquidBar(display: display, color: liquidColor(for: display))
            .mask(BubbleGlassShape(phase: display.sessionPhase))
    }

    private func outline(_ display: PomodoroActivityDisplay) -> some View {
        BubbleGlassShape(phase: display.sessionPhase)
            .stroke(strokeColor, lineWidth: lineWidth)
    }

    private var strokeColor: Color {
        if appearance == .light {
            return PomodoroActivityStyle.lightGlassStroke
        }
        return isLuminanceReduced ? PomodoroActivityStyle.alwaysOnGlassStroke : PomodoroActivityStyle.glassStroke
    }

    private func liquidColor(for display: PomodoroActivityDisplay) -> Color {
        if let liquidColor {
            return liquidColor
        }
        return isLuminanceReduced ? PomodoroActivityStyle.alwaysOnLiquid(for: display.phase) : display.tint
    }
}

/// The liquid's level as a system progress bar, turned upright and stretched across the frame, so iOS
/// advances it from the step's interval. Masked to the outline it is the liquid. Drawn white, it also
/// serves as a mask of where the liquid stands.
struct PomodoroActivityLiquidBar: View {
    let display: PomodoroActivityDisplay
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            // The liquid rises through the outline's own height. The breaks' wider outlines don't
            // reach the top and bottom of the frame, and a bar as tall as the frame looked full
            // well before it was.
            let outlineBounds = BubbleGlassShape(phase: display.sessionPhase)
                .path(in: CGRect(origin: .zero, size: size))
                .boundingRect

            fillBar
                .progressViewStyle(.linear)
                .tint(color)
                // A linear bar is about 4 points thick; stretch it across the vessel before turning it.
                .frame(width: outlineBounds.height)
                .scaleEffect(x: 1, y: max(1, size.width / 2.5), anchor: .center)
                .rotationEffect(.degrees(-90))
                .frame(width: size.width, height: size.height)
                .offset(y: outlineBounds.midY - size.height / 2)
        }
    }

    @ViewBuilder
    private var fillBar: some View {
        if let interval = display.interval {
            ProgressView(timerInterval: interval, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
        } else {
            ProgressView(value: display.restingFill)
        }
    }
}

/// The step's remaining time. While it runs, iOS counts it down without updates from the app. With the
/// display dimmed or always on, iOS updates it once a minute and draws the seconds as dashes.
///
/// Callers set equal digit widths through the font (`Font.monospacedDigit()`).
struct PomodoroActivityCountdown: View {
    let display: PomodoroActivityDisplay
    /// Where countdowns of different widths line up while the steps switch.
    var alignment: Alignment = .leading
    /// Each step's countdown in its phase's color, as in the compact island.
    var tintsByPhase = false

    var body: some View {
        if display.stepLayers.isEmpty {
            text(display)
        } else {
            PomodoroActivityShared(display: display, key: \.stepIndex, alignment: alignment) { text($0) }
        }
    }

    @ViewBuilder
    private func text(_ display: PomodoroActivityDisplay) -> some View {
        if tintsByPhase {
            countdown(display).foregroundStyle(display.titleColor)
        } else {
            countdown(display)
        }
    }

    @ViewBuilder
    private func countdown(_ display: PomodoroActivityDisplay) -> some View {
        if let interval = display.interval {
            Text(timerInterval: interval, countsDown: true)
        } else {
            Text(
                Duration.seconds(display.remaining.rounded()),
                format: .time(pattern: display.remaining >= 3600 ? .hourMinuteSecond : .minuteSecond)
            )
        }
    }
}

/// A running card's steps, drawn once for each value of `key` and shown whenever a step with that value
/// shows. iOS can't redraw the card when a step ends unless the app runs, so the card carries the steps
/// after the current one and system progress bars switch them. Every layer counts toward the card's
/// drawing, which iOS rejects above about 2 MB, and text costs the most, so a phase name, a round line or
/// a phase's buttons are drawn once, not once per step.
struct PomodoroActivityShared<Key: Hashable, Content: View>: View {
    let display: PomodoroActivityDisplay
    let key: (PomodoroActivityDisplay) -> Key
    var alignment: Alignment = .center
    @ViewBuilder let content: (PomodoroActivityDisplay) -> Content

    var body: some View {
        let groups = display.stepGroups(by: key)
        // The step running when the card is drawn goes on top. A mask hides a layer from view but not
        // from taps or VoiceOver, which reach the top layer and read that step.
        ZStack(alignment: alignment) {
            ForEach(Array(groups.enumerated().reversed()), id: \.offset) { index, group in
                content(group.display)
                    .modifier(PomodoroActivityShown(windows: group.windows))
                    .accessibilityHidden(index > 0)
            }
        }
    }
}

/// Draws `content` for the card and, when the session ends within the card's layers, over it the same
/// `content` for the summary, shown from the session's end.
struct PomodoroActivityWithSummary<Content: View>: View {
    let display: PomodoroActivityDisplay
    var alignment: Alignment = .center
    @ViewBuilder let content: (PomodoroActivityDisplay) -> Content

    var body: some View {
        ZStack(alignment: alignment) {
            content(display)
            if let summary = display.summaryLayer {
                content(summary)
                    .modifier(PomodoroActivityShown(windows: [summary.window]))
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Shows a layer during its windows.
struct PomodoroActivityShown: ViewModifier {
    let windows: [PomodoroActivityWindow]

    func body(content: Content) -> some View {
        if windows.count == 1, let window = windows.first {
            if window.isAlways {
                content
            } else {
                content.modifier(PomodoroActivityWindowSwitches(window: window))
            }
        } else {
            content.mask {
                ZStack {
                    ForEach(Array(windows.enumerated()), id: \.offset) { _, window in
                        Rectangle().modifier(PomodoroActivityWindowSwitches(window: window))
                    }
                }
            }
        }
    }
}

/// Masks a view to one window: on at its start, off at its end.
struct PomodoroActivityWindowSwitches: ViewModifier {
    let window: PomodoroActivityWindow

    func body(content: Content) -> some View {
        content
            .mask {
                if let from = window.from {
                    PomodoroActivityTimeSwitch(date: from, turnsOn: true)
                } else {
                    Rectangle()
                }
            }
            .mask {
                if let until = window.until {
                    PomodoroActivityTimeSwitch(date: until, turnsOn: false)
                } else {
                    Rectangle()
                }
            }
    }
}

/// An alpha mask that turns on, or off, at a date. It is a system progress bar over a moment from that
/// date, so iOS sweeps it across from left to right without the app; drawn white on black with strong
/// contrast, like the StandBy vessel's mask, its faint track drops out.
///
/// On the dimmed and Always-On display iOS doesn't animate. It draws frames ahead for set moments and
/// shows each until the next, often a minute later. On an iPhone 14 Pro one of them landed about 0.2 s
/// into the sweep, and the Lock Screen showed half of Focus and half of Short Break for that minute. So
/// in dim light the switch is a jump that is over by its date: every frame from then on has the new step.
struct PomodoroActivityTimeSwitch: View {
    let date: Date
    let turnsOn: Bool

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    private var interval: ClosedRange<Date> {
        if isLuminanceReduced {
            return date.addingTimeInterval(-PomodoroActivityStyle.alwaysOnStepSwitchDuration)...date
        }
        return date...date.addingTimeInterval(PomodoroActivityStyle.stepSwitchDuration)
    }

    var body: some View {
        GeometryReader { proxy in
            ProgressView(
                timerInterval: interval,
                countsDown: false
            ) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(.white)
            // Wider than the frame, so the bar's round ends fall outside it, and stretched over its height.
            .frame(width: proxy.size.width + 16)
            .scaleEffect(x: 1, y: max(1, proxy.size.height / 2), anchor: .center)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(Color.black)
        .compositingGroup()
        .contrast(4)
        .modifier(PomodoroActivityMaskInversion(isInverted: !turnsOn))
        .luminanceToAlpha()
    }
}

private struct PomodoroActivityMaskInversion: ViewModifier {
    let isInverted: Bool

    func body(content: Content) -> some View {
        if isInverted {
            content.colorInvert()
        } else {
            content
        }
    }
}

/// Pause or Resume, and Skip. A running card draws them once per phase, since each phase tints them.
struct PomodoroActivityControls: View {
    let display: PomodoroActivityDisplay
    var symbolSize: CGFloat = 16
    /// One above the other, as beside the vessel in StandBy.
    var stacked = false

    var body: some View {
        if display.stepLayers.isEmpty {
            PomodoroActivityControlSet(display: display, symbolSize: symbolSize, stacked: stacked)
        } else {
            PomodoroActivityShared(display: display, key: \.phase) {
                PomodoroActivityControlSet(display: $0, symbolSize: symbolSize, stacked: stacked)
            }
        }
    }
}

/// One phase's Pause or Resume, and Skip. iOS 27 connects these straight to the app; iOS 26 goes through
/// the slower Live Activity intents.
///
/// On the Always-On display a tap only wakes the screen, so the buttons stay in place but show as
/// unavailable, in the system's gray.
struct PomodoroActivityControlSet: View {
    let display: PomodoroActivityDisplay
    var symbolSize: CGFloat = 16
    /// One above the other, as beside the vessel in StandBy.
    var stacked = false

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.pomodoroActivityAppearance) private var appearance

    var body: some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            pauseResumeButton
            skipButton
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(appearance == .light ? PomodoroActivityStyle.lightInk(for: display.phase) : display.tint)
        .disabled(isLuminanceReduced)
    }

    private var isPaused: Bool {
        display.state.isPaused
    }

    private var pauseResumeLabel: some View {
        Image(systemName: isPaused ? "play.fill" : "pause.fill")
            .font(.system(size: symbolSize, weight: .semibold))
            .frame(width: symbolSize * 1.5, height: symbolSize * 1.5)
            .accessibilityLabel(isPaused ? "Resume timer" : "Pause timer")
    }

    private var skipLabel: some View {
        Image(systemName: "forward.end.fill")
            .font(.system(size: symbolSize, weight: .semibold))
            .frame(width: symbolSize * 1.5, height: symbolSize * 1.5)
            .accessibilityLabel("Skip step")
    }

    @ViewBuilder
    private var pauseResumeButton: some View {
        // The intent carries the state the button asks for: Resume while paused, Pause while running.
        // Outside the app a paused card has ended and can't change, so a tap on it has to start a new
        // card. Only a Live Activity intent lets the app do that from the background, at about 2 s a
        // tap instead of 0.1 s.
        if #available(iOS 27.0, *), !isPaused {
            Button(intent: SetPomodoroTimerRunningIntent(sessionID: display.state.sessionID, value: isPaused)) {
                pauseResumeLabel
            }
        } else {
            Button(intent: LegacySetPomodoroTimerRunningIntent(sessionID: display.state.sessionID, value: isPaused)) {
                pauseResumeLabel
            }
        }
    }

    @ViewBuilder
    private var skipButton: some View {
        // Skip on a paused card is answered with a new card too, as above.
        if #available(iOS 27.0, *), !isPaused {
            Button(intent: SkipPomodoroStepIntent(sessionID: display.state.sessionID, expectedStepIndex: skippedStepIndex)) {
                skipLabel
            }
        } else {
            Button(intent: LegacySkipPomodoroStepIntent(sessionID: display.state.sessionID, expectedStepIndex: skippedStepIndex)) {
                skipLabel
            }
        }
    }

    /// The step a tap skips. A running card stacks its buttons once per phase, and a tap goes to the top
    /// layer whether it shows or not, so they name no step and the app skips the current one.
    private var skippedStepIndex: Int? {
        display.step == nil ? display.stepIndex : nil
    }
}

/// The phase over the round, at one size in the expanded island and on the Lock Screen card. While the
/// step is paused, Paused follows the phase, as in the app's status line. Where the two don't fit on
/// one line beside the vessel, Paused moves under the phase and leads the round. Where that line
/// doesn't fit either, Paused takes the round's place, so neither line ends in an ellipsis. After the
/// session, the line drops focus where it doesn't fit, as in 10 of 10 blocks, rather than shrinking.
struct PomodoroActivityHeadline: View {
    let display: PomodoroActivityDisplay
    /// The phase's size. StandBy sets its own, one size for every state there.
    var titleFont: Font = .title3.weight(.semibold)

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.pomodoroActivityAppearance) private var appearance

    /// On the Always-On display the round line dims further, so the phase and the time lead.
    private var detailColor: Color {
        if appearance == .light {
            return PomodoroActivityStyle.lightSecondaryText
        }
        return isLuminanceReduced ? PomodoroActivityStyle.alwaysOnSecondaryText : PomodoroActivityStyle.secondaryText
    }

    private var titleColor: Color {
        titleColor(for: display)
    }

    private func titleColor(for display: PomodoroActivityDisplay) -> Color {
        appearance == .light ? PomodoroActivityStyle.lightInk(for: display.phase) : display.titleColor
    }

    var body: some View {
        if display.stepLayers.isEmpty {
            single
        } else {
            // Phase names and round lines repeat across steps, so each is drawn once.
            VStack(alignment: .leading, spacing: 1) {
                PomodoroActivityShared(display: display, key: \.phase, alignment: .leading) { step in
                    Text(step.shortTitle)
                        .font(titleFont)
                        .foregroundStyle(titleColor(for: step))
                }
                PomodoroActivityShared(display: display, key: \.roundNumber, alignment: .leading) { step in
                    Text(step.roundText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(detailColor)
                }
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(display.accessibilitySummary)
        }
    }

    private var single: some View {
        Group {
            if display.isPaused {
                ViewThatFits(in: .horizontal) {
                    lines(title: "\(title) · Paused", detail: Text(display.roundText))
                    lines(title: title, detail: pausedRoundText)
                    lines(title: title, detail: pausedText)
                }
            } else if let shortDetail = display.shortDetailText {
                ViewThatFits(in: .horizontal) {
                    lines(title: title, detail: display.detailText.map { Text($0) })
                    lines(title: title, detail: Text(shortDetail))
                }
            } else {
                lines(title: title, detail: display.detailText.map { Text($0) })
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(display.accessibilitySummary)
    }

    private var title: String {
        display.shortTitle
    }

    private func lines(title: String, detail: Text?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(titleFont)
                .foregroundStyle(titleColor)
            if let detail {
                detail
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(detailColor)
            }
        }
    }

    /// Paused keeps the phase's color on the round line.
    private var pausedText: Text {
        Text("Paused").foregroundStyle(titleColor)
    }

    private var pausedRoundText: Text {
        Text("\(pausedText) · \(display.roundText)")
    }
}

/// What a finished session recorded, as in the vessel on Focus: FOCUSED in Didot's small capitals over
/// the focus total, its units set smaller than the numbers.
struct PomodoroActivityFocusedTotal: View {
    let parts: [FocusCompletionFormatting.DurationPart]
    let numeralSize: CGFloat
    var alignment: HorizontalAlignment = .trailing
    /// One color for the label and the numbers, as for the half under the surface in StandBy's vessel.
    var ink: Color? = nil

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.pomodoroActivityAppearance) private var appearance

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            Text("focused")
                .font(.custom("Didot", size: numeralSize * 0.42).lowercaseSmallCaps())
                .tracking(numeralSize * 0.06)
                .foregroundStyle(ink ?? labelColor)

            HStack(alignment: .firstTextBaseline, spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                    Text(part.value)
                        .font(.custom(PomodoroActivityStyle.numeralFontName, size: totalSize))
                    Text(part.unit)
                        .font(.custom(PomodoroActivityStyle.numeralFontName, size: totalSize * 0.5))
                        .padding(.leading, totalSize * 0.03)
                        .padding(.trailing, index < parts.count - 1 ? totalSize * 0.18 : 0)
                }
            }
            .monospacedDigit()
            .foregroundStyle(ink ?? (appearance == .light ? PomodoroActivityStyle.lightPrimaryText : .white))
        }
        .lineLimit(1)
        .fixedSize()
        // The headline's VoiceOver summary reads the total.
        .accessibilityHidden(true)
    }

    private var labelColor: Color {
        if appearance == .light {
            return PomodoroActivityStyle.lightSecondaryText
        }
        return isLuminanceReduced ? PomodoroActivityStyle.alwaysOnSecondaryText : PomodoroActivityStyle.secondaryText
    }

    /// Four digits, as in 10h 25m, are set a little smaller, as on Focus.
    private var totalSize: CGFloat {
        let digitCount = parts.reduce(0) { $0 + $1.value.count }
        return digitCount > 3 ? numeralSize * 0.89 : numeralSize
    }
}

/// The Lock Screen and Notification Center card. The vessel, headline, countdown and buttons are the
/// expanded island's sizes, so the two read as the same object. In StandBy iOS shows this view full
/// screen, and it lays itself out as the Focus page instead.
struct PomodoroLockScreenView: View {
    let display: PomodoroActivityDisplay

    @Environment(\.isActivityFullscreen) private var isActivityFullscreen
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    /// The light card shows where iOS gives the card a light appearance, on a light wallpaper. iOS draws
    /// the Always-On display dark, and the card keeps its dimmed dark look there.
    private var isLight: Bool {
        colorScheme == .light && !isLuminanceReduced
    }

    var body: some View {
        Group {
            if isActivityFullscreen {
                PomodoroStandByView(display: display)
            } else {
                card
                    .background {
                        if isLight {
                            PomodoroActivityStyle.lightCardSurface
                        } else {
                            // The charcoal iOS draws for the tint, at 0.75, so a light tint left over from a
                            // light wallpaper still sits under dark gray. A quarter of the wallpaper shows through.
                            Color(red: 17 / 255, green: 16 / 255, blue: 21 / 255)
                                .opacity(0.75)
                        }
                    }
                    .environment(\.pomodoroActivityAppearance, isLight ? .light : .dark)
            }
        }
        // The tint and the swipe-away button's text follow the appearance, so the light card's edge stays
        // clean. On iOS 27 they aren't redrawn when the wallpaper changes, only on the app's next update;
        // the surfaces the card paints keep the text readable meanwhile, and the button's tile and text go
        // stale together. StandBy keeps the system's black background.
        .activityBackgroundTint(isActivityFullscreen ? nil : (isLight ? PomodoroActivityStyle.lightCardSurface : PomodoroActivityStyle.cardBackground))
        .activitySystemActionForegroundColor(isLight ? PomodoroActivityStyle.lightPrimaryText : .white.opacity(0.85))
    }

    private var card: some View {
        PomodoroActivityWithSummary(display: display) { display in
            stepCard(display)
        }
    }

    private func stepCard(_ display: PomodoroActivityDisplay) -> some View {
        HStack(alignment: .center, spacing: 12) {
            PomodoroActivityVessel(display: display, lineWidth: PomodoroActivityStyle.vesselLineWidth)
                .frame(width: PomodoroActivityStyle.vesselSize, height: PomodoroActivityStyle.vesselSize)

            // The column takes all the width the buttons leave. A Spacer here would add two more stack
            // gaps and take that width from the headline.
            VStack(alignment: .leading, spacing: 0) {
                PomodoroActivityHeadline(display: display)
                if !display.isFinished {
                    PomodoroActivityCountdown(display: display)
                        .font(.custom(PomodoroActivityStyle.numeralFontName, size: PomodoroActivityStyle.countdownSize).monospacedDigit())
                        .foregroundStyle(isLight ? PomodoroActivityStyle.lightPrimaryText : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if display.showsControls {
                PomodoroActivityControls(display: display, symbolSize: PomodoroActivityStyle.controlSymbolSize)
            } else if let parts = display.focusedTotalParts {
                // After the session the total takes the buttons' place, as it takes the countdown's
                // place in the expanded island.
                PomodoroActivityFocusedTotal(parts: parts, numeralSize: PomodoroActivityStyle.focusedTotalSize)
            }
        }
        // Sides and gaps narrow enough that Short Break stays on one line beside the vessel on a phone
        // 375 points wide.
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }
}

/// StandBy, where the phone stands on a desk or a nightstand: the Focus page turned sideways. The phase
/// sits at the left, the vessel holds the countdown in the middle, and the buttons stack at the right.
/// iOS lays this out in about half the screen's points and draws it at twice the size.
///
/// Like the card, it carries the steps after the current one as layers and moves through them without
/// the app. iOS keeps a card's drawing as a description of its views, not as pixels, so twice the size
/// doesn't make it larger.
struct PomodoroStandByView: View {
    let display: PomodoroActivityDisplay

    var body: some View {
        PomodoroActivityWithSummary(display: display) { display in
            layout(display)
        }
    }

    private func layout(_ display: PomodoroActivityDisplay) -> some View {
        HStack(alignment: .center, spacing: 0) {
            // Both sides take an equal share, so the vessel stays in the middle.
            PomodoroActivityHeadline(display: display, titleFont: PomodoroActivityStyle.standByTitleFont)
                .frame(maxWidth: .infinity, alignment: .leading)
            PomodoroStandByVessel(display: display, size: PomodoroActivityStyle.standByVesselSize)
            VStack {
                if display.showsControls {
                    PomodoroActivityControls(
                        display: display,
                        symbolSize: PomodoroActivityStyle.controlSymbolSize,
                        stacked: true
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        // iOS already keeps the sides clear, so a narrow margin leaves Short Break room beside the vessel.
        .padding(.horizontal, 8)
        // Lifts the row into the part above the home indicator, which iOS cuts off.
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// StandBy's vessel, as on Focus: the countdown, or after the session the focus total, sits in the glass
/// at its middle, white above the surface and in the phase color below it. The liquid is a darker shade,
/// as in the app's dark mode, so the half under the surface keeps its contrast.
struct PomodoroStandByVessel: View {
    let display: PomodoroActivityDisplay
    let size: CGFloat

    var body: some View {
        if display.stepLayers.isEmpty {
            StepVessel(display: display, size: size)
        } else {
            // Each step's liquid and digits follow its own interval, and its outline sits at its own
            // phase's lift, so the whole vessel is drawn once per step. An outline costs little next to
            // the text.
            PomodoroActivityShared(display: display, key: \.stepIndex) { step in
                StepVessel(display: step, size: size)
            }
        }
    }
}

/// StandBy's vessel for one step, or for the summary.
private struct StepVessel: View {
    let display: PomodoroActivityDisplay
    let size: CGFloat

    var body: some View {
        // The broad long-break outline sits low in its square frame, so digits at the frame's middle
        // looked high in it. Each outline is lifted until its own middle meets the digits, which stay in
        // the middle of the screen. The summary uses the long-break outline too.
        let lift = outlineBounds.midY - size / 2

        ZStack {
            PomodoroActivityVessel(
                display: display,
                lineWidth: PomodoroActivityStyle.vesselLineWidth,
                liquidColor: PomodoroActivityStyle.standByLiquid(for: display.phase)
            )
            .offset(y: -lift)
            // White above the surface and the phase color below it, where the bar that draws the liquid
            // covers the white, so the line between them rises with it. The digits cut out both colors
            // at once. Text costs the most in a card's drawing, and StandBy draws this vessel for every
            // step it carries, so the digits are drawn once, as the mask, instead of once per color.
            ZStack {
                Color.white
                display.titleColor
                    .mask(liquidMask.offset(y: -lift))
            }
            .mask(inset)
        }
        .frame(width: size, height: size)
    }

    private var outlineBounds: CGRect {
        BubbleGlassShape(phase: display.sessionPhase)
            .path(in: CGRect(x: 0, y: 0, width: size, height: size))
            .boundingRect
    }

    /// The countdown, or after the session the focus total, in one opaque color: only its shape counts.
    private var inset: some View {
        Group {
            if let parts = display.focusedTotalParts {
                PomodoroActivityFocusedTotal(
                    parts: parts,
                    numeralSize: PomodoroActivityStyle.standByFocusedTotalSize,
                    alignment: .center,
                    ink: .white
                )
            } else {
                PomodoroActivityCountdown(display: display)
                    .font(.custom(PomodoroActivityStyle.numeralFontName, size: PomodoroActivityStyle.standByCountdownSize).monospacedDigit())
                    .foregroundStyle(.white)
                    // A running timer text takes the whole width it's offered; centering keeps 2:51 in
                    // the middle of the glass like 12:28.
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, size * 0.1)
            }
        }
        .frame(width: size, height: size)
    }

    /// Where the liquid stands, as an alpha mask. The bar is drawn white on black; strong contrast pushes
    /// the system's faint track to black, and luminance becomes alpha.
    private var liquidMask: some View {
        PomodoroActivityLiquidBar(display: display, color: .white)
            .background(Color.black)
            .compositingGroup()
            .contrast(4)
            .luminanceToAlpha()
    }
}
