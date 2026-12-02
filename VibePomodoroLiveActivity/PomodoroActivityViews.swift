import AppIntents
import SwiftUI
import WidgetKit

/// The phase's own vessel outline from Focus, with liquid that rises through the step.
///
/// A Live Activity can't run the app's shader or a timer of its own. The liquid is a system progress
/// bar turned upright and masked to the vessel: iOS advances it from the step's interval, so it rises
/// while the app is suspended.
struct PomodoroActivityVessel: View {
    let display: PomodoroActivityDisplay
    var lineWidth: CGFloat = 1.2

    var body: some View {
        let outline = BubbleGlassShape(phase: display.sessionPhase)

        ZStack {
            liquid
                .mask(outline)
            outline
                .stroke(PomodoroActivityStyle.glassStroke, lineWidth: lineWidth)
        }
        .accessibilityHidden(true)
    }

    private var liquid: some View {
        GeometryReader { proxy in
            let size = proxy.size

            fillBar
                .progressViewStyle(.linear)
                .tint(display.tint)
                // A linear bar is about 4 points thick; stretch it across the vessel before turning it.
                .frame(width: size.height)
                .scaleEffect(x: 1, y: max(1, size.width / 2.5), anchor: .center)
                .rotationEffect(.degrees(-90))
                .frame(width: size.width, height: size.height)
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
struct PomodoroActivityControls: View {
    let display: PomodoroActivityDisplay
    var symbolSize: CGFloat = 16

    var body: some View {
        HStack(spacing: 10) {
            pauseResumeButton
            skipButton
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(display.tint)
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

/// The phase, or Paused, over the round.
struct PomodoroActivityHeadline: View {
    let display: PomodoroActivityDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(display.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(display.titleColor)
            if !display.isFinished {
                Text(display.roundText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(PomodoroActivityStyle.secondaryText)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(display.accessibilitySummary)
    }
}

/// The Lock Screen and Notification Center card.
struct PomodoroLockScreenView: View {
    let display: PomodoroActivityDisplay

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            PomodoroActivityVessel(display: display)
                .frame(width: 54, height: 54)

            VStack(alignment: .leading, spacing: 0) {
                PomodoroActivityHeadline(display: display)
                PomodoroActivityCountdown(display: display)
                    .font(.custom(PomodoroActivityStyle.numeralFontName, size: 38).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 8)

            if display.showsControls {
                PomodoroActivityControls(display: display)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }
}
