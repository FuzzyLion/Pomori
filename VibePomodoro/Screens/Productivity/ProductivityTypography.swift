import SwiftUI

/// The Productivity page's type scale. Each role keeps its size at the default text size and grows
/// with Dynamic Type along the system text style closest to it.
enum ProductivityTextRole {
    /// Chart axis labels.
    case axisLabel
    /// Daily Focus Avg and Streak.
    case metricLabel
    /// Uppercase card headings such as FOCUS TIME.
    case sectionLabel
    /// The range line, the empty-state note, a selected slot's date, and a session's start.
    case caption
    /// A session row's focus time.
    case rowValue
    case cardTitle
    case legendLabel
    case legendValue
    /// Daily Focus Avg and Streak values.
    case secondaryFigure
    /// Focus Time, the summary's lead.
    case primaryFigure

    var size: CGFloat {
        switch self {
        case .axisLabel, .metricLabel: 11
        case .sectionLabel: 12
        case .caption, .rowValue: 13
        case .cardTitle: 19
        case .legendLabel, .legendValue: 15
        case .secondaryFigure: 24
        case .primaryFigure: 44
        }
    }

    var weight: Font.Weight {
        switch self {
        case .axisLabel, .legendLabel, .caption: .medium
        case .metricLabel, .sectionLabel, .rowValue, .cardTitle, .legendValue, .secondaryFigure, .primaryFigure: .semibold
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .axisLabel, .metricLabel: .caption2
        case .sectionLabel: .caption
        case .caption, .rowValue: .footnote
        case .cardTitle: .title3
        case .secondaryFigure: .title2
        case .legendLabel, .legendValue: .subheadline
        case .primaryFigure: .largeTitle
        }
    }
}

private struct ProductivityScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(_ role: ProductivityTextRole) {
        _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.textStyle)
        weight = role.weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}

extension View {
    func productivityFont(_ role: ProductivityTextRole) -> some View {
        modifier(ProductivityScaledFont(role))
    }
}
