import ActivityKit
import SwiftUI
import WidgetKit

struct PomodoroLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PomodoroActivityAttributes.self) { context in
            // The view sets its own background tint, which StandBy leaves to the system.
            PomodoroLockScreenView(display: PomodoroActivityDisplay(state: context.state))
        } dynamicIsland: { context in
            let display = PomodoroActivityDisplay(state: context.state)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    // About as tall as the countdown and the buttons together, and wide enough to sit close
                    // to the headline, which iOS starts at the camera's left edge.
                    PomodoroActivityWithSummary(display: display) { display in
                        PomodoroActivityVessel(display: display, lineWidth: PomodoroActivityStyle.vesselLineWidth)
                            .frame(width: PomodoroActivityStyle.vesselSize, height: PomodoroActivityStyle.vesselSize)
                            .padding(.leading, 6)
                            .frame(maxHeight: .infinity)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    // The countdown stays beside the camera, where the compact island shows it, and the
                    // buttons sit under it.
                    PomodoroActivityWithSummary(display: display, alignment: .trailing) { display in
                        VStack(alignment: .trailing, spacing: 10) {
                            if display.isFinished {
                                if let parts = display.focusedTotalParts {
                                    PomodoroActivityFocusedTotal(parts: parts, numeralSize: PomodoroActivityStyle.focusedTotalSize)
                                }
                            } else {
                                PomodoroActivityCountdown(display: display, alignment: .trailing)
                                    .font(.custom(PomodoroActivityStyle.numeralFontName, size: PomodoroActivityStyle.countdownSize).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.trailing)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                if display.showsControls {
                                    PomodoroActivityControls(display: display, symbolSize: PomodoroActivityStyle.controlSymbolSize)
                                }
                            }
                        }
                        .padding(.trailing, 6)
                        .frame(maxHeight: .infinity)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    // iOS puts this region under the camera and about as wide, so its middle sits about
                    // 9 points below the vessel's. The bottom padding lifts the headline onto the vessel's
                    // centerline.
                    PomodoroActivityWithSummary(display: display, alignment: .leading) { display in
                        PomodoroActivityHeadline(display: display)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .padding(.bottom, 18)
                    }
                }
            } compactLeading: {
                PomodoroActivityWithSummary(display: display) { display in
                    PomodoroActivityVessel(display: display, lineWidth: 1)
                        .frame(width: 18, height: 18)
                        .padding(.leading, 2)
                }
            } compactTrailing: {
                PomodoroActivityWithSummary(display: display, alignment: .trailing) { display in
                    if display.isFinished {
                        // Done, as on the summary's Done button; the full vessel beside it holds the result.
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(display.titleColor)
                            .padding(.trailing, 2)
                            .accessibilityLabel(display.accessibilitySummary)
                    } else {
                        PomodoroActivityCountdown(display: display, alignment: .trailing, tintsByPhase: true)
                            .font(.system(size: 14, weight: .semibold).monospacedDigit())
                            .multilineTextAlignment(.trailing)
                            .frame(width: 46, alignment: .trailing)
                    }
                }
            } minimal: {
                PomodoroActivityWithSummary(display: display) { display in
                    PomodoroActivityVessel(display: display, lineWidth: 1)
                        .frame(width: 18, height: 18)
                }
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
        upcoming: [PomodoroActivityAttributes.NextStep] = []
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
            upcoming: upcoming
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
