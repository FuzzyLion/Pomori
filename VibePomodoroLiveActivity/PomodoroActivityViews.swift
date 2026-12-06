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

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        let outline = BubbleGlassShape(phase: display.sessionPhase)

        ZStack {
            liquid
                .mask(outline)
            outline
                .stroke(
                    isLuminanceReduced ? PomodoroActivityStyle.alwaysOnGlassStroke : PomodoroActivityStyle.glassStroke,
                    lineWidth: lineWidth
                )
        }
        .accessibilityHidden(true)
    }

    private var liquidColor: Color {
        isLuminanceReduced ? PomodoroActivityStyle.alwaysOnLiquid(for: display.phase) : display.tint
    }

    private var liquid: some View {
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
                .tint(liquidColor)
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

    var body: some View {
        Group {
            if let interval = display.interval {
                Text(timerInterval: interval, countsDown: true)
            } else {
                Text(Duration.seconds(display.remaining.rounded()), format: .time(pattern: pattern))
            }
        }
    }

    private var pattern: Duration.TimeFormatStyle.Pattern {
        display.remaining >= 3600 ? .hourMinuteSecond : .minuteSecond
    }
}

/// Pause or Resume, and Skip. iOS 27 connects these straight to the app; iOS 26 goes through the
/// slower Live Activity intents.
///
/// On the Always-On display a tap only wakes the screen, so the buttons stay in place but show as
/// unavailable, in the system's gray.
struct PomodoroActivityControls: View {
    let display: PomodoroActivityDisplay
    var symbolSize: CGFloat = 16

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        HStack(spacing: 10) {
            pauseResumeButton
            skipButton
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(display.tint)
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
        if #available(iOS 27.0, *) {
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
        if #available(iOS 27.0, *) {
            Button(intent: SkipPomodoroStepIntent(sessionID: display.state.sessionID, expectedStepIndex: display.stepIndex)) {
                skipLabel
            }
        } else {
            Button(intent: LegacySkipPomodoroStepIntent(sessionID: display.state.sessionID, expectedStepIndex: display.stepIndex)) {
                skipLabel
            }
        }
    }
}

/// The phase over the round, at one size in the expanded island and on the Lock Screen card. While the
/// step is paused, Paused follows the phase, as in the app's status line. Where the two don't fit on
/// one line beside the vessel, Paused moves under the phase and leads the round. Where that line
/// doesn't fit either, Paused takes the round's place, so neither line ends in an ellipsis. After the
/// session, the line drops focus where it doesn't fit, as in 10 of 10 blocks, rather than shrinking.
struct PomodoroActivityHeadline: View {
    let display: PomodoroActivityDisplay

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    /// On the Always-On display the round line dims further, so the phase and the time lead.
    private var detailColor: Color {
        isLuminanceReduced ? PomodoroActivityStyle.alwaysOnSecondaryText : PomodoroActivityStyle.secondaryText
    }

    var body: some View {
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
                .font(.title3.weight(.semibold))
                .foregroundStyle(display.titleColor)
            if let detail {
                detail
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(detailColor)
            }
        }
    }

    /// Paused keeps the phase's color on the round line.
    private var pausedText: Text {
        Text("Paused").foregroundStyle(display.titleColor)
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

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text("focused")
                .font(.custom("Didot", size: numeralSize * 0.42).lowercaseSmallCaps())
                .tracking(numeralSize * 0.06)
                .foregroundStyle(
                    isLuminanceReduced ? PomodoroActivityStyle.alwaysOnSecondaryText : PomodoroActivityStyle.secondaryText
                )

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
            .foregroundStyle(.white)
        }
        .lineLimit(1)
        .fixedSize()
        // The headline's VoiceOver summary reads the total.
        .accessibilityHidden(true)
    }

    /// Four digits, as in 10h 25m, are set a little smaller, as on Focus.
    private var totalSize: CGFloat {
        let digitCount = parts.reduce(0) { $0 + $1.value.count }
        return digitCount > 3 ? numeralSize * 0.89 : numeralSize
    }
}

/// The Lock Screen and Notification Center card. The vessel, headline, countdown and buttons are the
/// expanded island's sizes, so the two read as the same object.
struct PomodoroLockScreenView: View {
    let display: PomodoroActivityDisplay

    var body: some View {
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
                        .foregroundStyle(.white)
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
