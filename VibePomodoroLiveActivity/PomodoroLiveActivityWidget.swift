import ActivityKit
import SwiftUI
import WidgetKit

struct PomodoroLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PomodoroActivityAttributes.self) { context in
            PomodoroLockScreenView(display: PomodoroActivityDisplay(state: context.state, isStale: context.isStale))
                .activityBackgroundTint(PomodoroActivityStyle.cardBackground)
                .activitySystemActionForegroundColor(.white.opacity(0.85))
        } dynamicIsland: { context in
            let display = PomodoroActivityDisplay(state: context.state, isStale: context.isStale)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PomodoroActivityVessel(display: display)
                        .frame(width: 46, height: 46)
                        .padding(.leading, 6)
                        .frame(maxHeight: .infinity)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if display.isFinished {
                        if let parts = display.focusedTotalParts {
                            PomodoroActivityFocusedTotal(parts: parts, numeralSize: 26)
                                .padding(.trailing, 6)
                                .frame(maxHeight: .infinity)
                        }
                    } else {
                        PomodoroActivityCountdown(display: display)
                            .font(.custom(PomodoroActivityStyle.numeralFontName, size: 32).monospacedDigit())
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.trailing, 6)
                            .frame(maxHeight: .infinity)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .center) {
                        PomodoroActivityHeadline(display: display)
                        Spacer(minLength: 8)
                        if display.showsControls {
                            PomodoroActivityControls(display: display, symbolSize: 14)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                PomodoroActivityVessel(display: display, lineWidth: 1)
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
            } compactTrailing: {
                if display.isFinished {
                    // Done, as on the summary's Done button; the full vessel beside it holds the result.
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(display.titleColor)
                        .padding(.trailing, 2)
                        .accessibilityLabel(display.accessibilitySummary)
                } else {
                    PomodoroActivityCountdown(display: display)
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .foregroundStyle(display.titleColor)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 46, alignment: .trailing)
                }
            } minimal: {
                PomodoroActivityVessel(display: display, lineWidth: 1)
                    .frame(width: 18, height: 18)
            }
            .keylineTint(display.tint)
        }
    }
}

#if DEBUG
extension PomodoroActivityAttributes.ContentState {
    static func preview(
        phase: PomodoroActivityPhase,
        round: Int,
        rounds: Int = 4,
        minutes: Double,
        elapsedShare: Double,
        isPaused: Bool = false,
        next: PomodoroActivityAttributes.NextStep? = nil
    ) -> Self {
        let duration = minutes * 60
        let remaining = duration * (1 - elapsedShare)
        return Self(
            sessionID: "preview",
            stepIndex: (round - 1) * 2 + (phase == .focus ? 0 : 1),
            phase: phase,
            roundNumber: round,
            targetRounds: rounds,
            isPaused: isPaused,
            stepDuration: duration,
            stepEndDate: isPaused ? nil : Date.now.addingTimeInterval(remaining),
            pausedRemaining: isPaused ? remaining : nil,
            next: next
        )
    }

    static func completedPreview(rounds: Int = 4, focusMinutes: Double = 100, completedBlocks: Int = 4) -> Self {
        Self(
            sessionID: "preview",
            stepIndex: rounds * 2,
            phase: .longBreak,
            roundNumber: rounds,
            targetRounds: rounds,
            isPaused: false,
            stepDuration: 15 * 60,
            stepEndDate: nil,
            pausedRemaining: nil,
            next: nil,
            isComplete: true,
            summary: PomodoroActivityAttributes.SessionSummary(
                focusTime: focusMinutes * 60,
                completedFocusBlocks: completedBlocks,
                focusShare: min(1, focusMinutes / (Double(rounds) * 25))
            )
        )
    }
}

#Preview("Lock Screen", as: .content, using: PomodoroActivityAttributes()) {
    PomodoroLiveActivityWidget()
} contentStates: {
    PomodoroActivityAttributes.ContentState.preview(phase: .focus, round: 2, minutes: 25, elapsedShare: 0.5)
    PomodoroActivityAttributes.ContentState.preview(phase: .focus, round: 2, minutes: 25, elapsedShare: 0.5, isPaused: true)
    PomodoroActivityAttributes.ContentState.preview(phase: .shortBreak, round: 2, minutes: 5, elapsedShare: 0.3)
    PomodoroActivityAttributes.ContentState.preview(phase: .longBreak, round: 4, minutes: 15, elapsedShare: 0.7)
    PomodoroActivityAttributes.ContentState.completedPreview()
}

#Preview("Island Expanded", as: .dynamicIsland(.expanded), using: PomodoroActivityAttributes()) {
    PomodoroLiveActivityWidget()
} contentStates: {
    PomodoroActivityAttributes.ContentState.preview(phase: .focus, round: 2, minutes: 25, elapsedShare: 0.5)
    PomodoroActivityAttributes.ContentState.preview(phase: .shortBreak, round: 2, minutes: 5, elapsedShare: 0.3, isPaused: true)
    PomodoroActivityAttributes.ContentState.completedPreview()
}

#Preview("Island Compact", as: .dynamicIsland(.compact), using: PomodoroActivityAttributes()) {
    PomodoroLiveActivityWidget()
} contentStates: {
    PomodoroActivityAttributes.ContentState.preview(phase: .focus, round: 2, minutes: 25, elapsedShare: 0.5)
    PomodoroActivityAttributes.ContentState.preview(phase: .longBreak, round: 4, minutes: 15, elapsedShare: 0.7)
    PomodoroActivityAttributes.ContentState.completedPreview()
}
#endif
