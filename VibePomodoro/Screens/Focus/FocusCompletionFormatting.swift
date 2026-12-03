import Foundation

enum FocusCompletionFormatting {
    /// One number and its unit, such as 40 and "m".
    struct DurationPart: Equatable {
        let value: String
        let unit: String
    }

    static func durationText(_ duration: TimeInterval) -> String {
        durationParts(duration)
            .map { $0.value + $0.unit }
            .joined(separator: " ")
    }

    /// The duration as numbers with their units, for layouts that set the units smaller than the
    /// numbers: 1h 40m, 25m, or 45s.
    static func durationParts(_ duration: TimeInterval) -> [DurationPart] {
        let totalSeconds = max(0, Int(duration.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            let hourPart = DurationPart(value: "\(hours)", unit: "h")
            return minutes > 0 ? [hourPart, DurationPart(value: "\(minutes)", unit: "m")] : [hourPart]
        }
        if minutes > 0 {
            return [DurationPart(value: "\(minutes)", unit: "m")]
        }
        return [DurationPart(value: "\(seconds)", unit: "s")]
    }

    /// The completed focus blocks out of the planned ones, such as 3 of 4 focus blocks. The summary
    /// and the session-complete notification both use it, so they read the same.
    static func focusBlocksText(completed: Int, targetRounds: Int) -> String {
        let rounds = max(1, targetRounds)
        return "\(completed) of \(rounds) focus \(rounds == 1 ? "block" : "blocks")"
    }

    /// The same count without focus, such as 10 of 10 blocks, for the Live Activity's column under
    /// the camera, which the longer line can overflow.
    static func blocksText(completed: Int, targetRounds: Int) -> String {
        let rounds = max(1, targetRounds)
        return "\(completed) of \(rounds) \(rounds == 1 ? "block" : "blocks")"
    }

    static func accessibilityDurationText(_ duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            if minutes > 0 {
                return "\(hourText(hours)) \(minuteText(minutes))"
            }
            return hourText(hours)
        }
        if minutes > 0 {
            if seconds > 0 {
                return "\(minuteText(minutes)) \(secondText(seconds))"
            }
            return minuteText(minutes)
        }
        return secondText(seconds)
    }

    private static func hourText(_ count: Int) -> String {
        count == 1 ? "1 hour" : "\(count) hours"
    }

    private static func minuteText(_ count: Int) -> String {
        count == 1 ? "1 minute" : "\(count) minutes"
    }

    private static func secondText(_ count: Int) -> String {
        count == 1 ? "1 second" : "\(count) seconds"
    }
}
