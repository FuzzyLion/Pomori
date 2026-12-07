import ActivityKit
import Foundation

/// What the Live Activity shows. Compiled into the app and the widget extension.
///
/// `PomodoroStore` stays the only owner of the session, and `targetEndDate` the only timing truth. This
/// carries a rendering of the current step into the extension, plus the steps after it. A running
/// session moves on by the clock, and only the app changes that, so the card can draw every step at its
/// own time without the app: the session's own schedule, not a guess.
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
        /// The steps after the current one, in order. A session that keeps running reaches each at the
        /// end of the one before.
        var upcoming: [NextStep] = []
        /// The session has ended. The card shows `summary` instead of a step.
        var isComplete: Bool = false
        /// What the session records. While a step runs it is what the session will have recorded at its
        /// end if it keeps running, which is when the card shows it.
        var summary: SessionSummary?

        /// The current step's interval while it runs. It starts at the end minus the planned length,
        /// so the vessel's fill matches the elapsed share after pauses too.
        var stepInterval: ClosedRange<Date>? {
            guard !isPaused, let stepEndDate else { return nil }
            return stepEndDate.addingTimeInterval(-stepDuration)...stepEndDate
        }

        /// When each step runs if the session keeps running: the current step, then the upcoming ones
        /// back to back. Empty while paused.
        var schedule: [ScheduledStep] {
            guard let stepInterval else { return [] }

            var steps = [
                ScheduledStep(stepIndex: stepIndex, phase: phase, roundNumber: roundNumber, interval: stepInterval)
            ]
            var start = stepInterval.upperBound
            for (offset, step) in upcoming.enumerated() {
                let end = start.addingTimeInterval(step.duration)
                steps.append(
                    ScheduledStep(
                        stepIndex: stepIndex + offset + 1,
                        phase: step.phase,
                        roundNumber: step.roundNumber,
                        interval: start...end
                    )
                )
                start = end
            }
            return steps
        }

        /// When a running session ends if it keeps running.
        var sessionEndDate: Date? {
            schedule.last?.interval.upperBound
        }

        /// What a card drawn at `now` carries while the session runs: the step running then and the ones
        /// after it, as many as `carriedSteps(in:from:)` allows, each shown only during its own time. When
        /// the session's end falls within them, the last layer is the summary. Empty while paused, after
        /// the session, or once the schedule has run out.
        func layers(at now: Date) -> [CardLayer] {
            let schedule = schedule
            guard let current = schedule.firstIndex(where: { now < $0.interval.upperBound }) else { return [] }

            let (stepCount, carriesSummary) = Self.carriedSteps(in: schedule, from: current)
            var layers: [CardLayer] = []
            for offset in 0..<stepCount {
                let step = schedule[current + offset]
                let isLast = offset == stepCount - 1
                layers.append(
                    CardLayer(
                        step: step,
                        shownFrom: offset == 0 ? nil : step.interval.lowerBound,
                        shownUntil: isLast && !carriesSummary ? nil : step.interval.upperBound
                    )
                )
            }
            if carriesSummary, let end = sessionEndDate {
                layers.append(CardLayer(step: nil, shownFrom: end, shownUntil: nil))
            }
            return layers
        }

        /// How full the vessel stands while paused.
        var pausedFillFraction: Double {
            guard stepDuration > 0 else { return 0 }
            return min(1, max(0, 1 - (pausedRemaining ?? stepDuration) / stepDuration))
        }

        /// The content goes stale when the last step the first drawing carries ends, and iOS draws the card
        /// once more then: with the steps from that moment, or the summary if the session has ended. iOS
        /// marks staleness on a best-effort basis; the app replaces the content whenever it runs.
        var staleDate: Date? {
            let schedule = schedule
            guard !schedule.isEmpty else { return nil }
            return schedule[Self.carriedSteps(in: schedule, from: 0).count - 1].interval.upperBound
        }

        /// How many steps a card drawn during `schedule[current]` carries, and whether the summary takes
        /// the slot after them: `PomodoroActivityAttributes.carriedLayerCount` slots, or
        /// `twoPhaseLayerCount` when that many steps share two phases.
        private static func carriedSteps(in schedule: [ScheduledStep], from current: Int) -> (count: Int, carriesSummary: Bool) {
            let remaining = schedule.count - current
            let slots = PomodoroActivityAttributes.carriedLayerCount
            if remaining < slots {
                return (remaining, true)
            }
            let wide = PomodoroActivityAttributes.twoPhaseLayerCount
            if remaining >= wide, Set(schedule[current..<(current + wide)].map(\.phase)).count <= 2 {
                return (wide, false)
            }
            return (slots, false)
        }
    }

    nonisolated struct NextStep: Codable, Hashable, Sendable {
        var phase: PomodoroActivityPhase
        var roundNumber: Int
        var duration: TimeInterval
    }

    /// How many slots a card draws at once: steps, and the summary when the session ends within them. iOS
    /// rejects a card whose drawing passes about 2 MB, and a rejected card shows nothing at all. Measured
    /// on the iOS 27.2 simulator, with the slots sharing what repeats (`PomodoroActivityShared`): four
    /// take 1.48 MB, 1.69 MB with all three phases, five 1.78 MB, and six 2.03 MB, rejected. The largest
    /// text size and the Pro Max's wider card measured about the same.
    static let carriedLayerCount = 4

    /// How many slots a card draws when that many steps in a row share two phases, as focus blocks and
    /// short breaks do. Two phases share their outlines, names and buttons, so the fifth slot adds only a
    /// step's liquid and countdown. A default session's first drawing then reaches its third focus block,
    /// and the redraw carries the other three steps and the summary, so a session the app never sees
    /// still ends on its summary.
    static let twoPhaseLayerCount = 5

    /// A step on a running session's schedule.
    nonisolated struct ScheduledStep: Hashable, Sendable {
        var stepIndex: Int
        var phase: PomodoroActivityPhase
        var roundNumber: Int
        /// The step's planned interval. The liquid and the countdown follow it.
        var interval: ClosedRange<Date>
    }

    /// One layer of a running card: a step, or the summary once the session ends.
    nonisolated struct CardLayer: Hashable, Sendable {
        /// The step it shows. Nil for the summary.
        var step: ScheduledStep?
        /// When the card starts showing it. Nil if it shows from the start.
        var shownFrom: Date?
        /// When the card stops showing it. Nil if it stays.
        var shownUntil: Date?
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
