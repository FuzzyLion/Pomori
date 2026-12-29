import SwiftUI

struct ProductivitySummaryStrip: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let snapshot: ProductivityMetricsSnapshot
    private let contentInset = ProductivityLayout.cardInset
    private let cornerRadius = ProductivityLayout.SummaryCard.cornerRadius

    var body: some View {
        VStack(alignment: .leading, spacing: ProductivityLayout.SummaryCard.stackSpacing) {
            ProductivityPrimarySummaryMetric(
                title: "Focus Time",
                value: ProductivityValueFormatting.lifetimeDurationText(snapshot.totalFocusTime),
                accessibilityValue: ProductivityValueFormatting.lifetimeDurationAccessibilityValue(snapshot.totalFocusTime),
                titleColor: focusTitleColor,
                scopeColor: headerTextColor,
                valueColor: primaryValueColor,
                dynamicTypeSize: dynamicTypeSize
            )

            summaryDivider

            ProductivitySecondaryMetricsRow(
                snapshot: snapshot,
                colorScheme: colorScheme,
                focusLabelColor: focusTitleColor
            )
        }
        .padding(.horizontal, contentInset)
        .padding(.vertical, ProductivityLayout.SummaryCard.verticalPadding)
        .productivityCardChrome(
            colorScheme: colorScheme,
            style: .summary(contentInset: contentInset, cornerRadius: cornerRadius)
        ) {
            summaryAccentOverlay
        }
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(dividerColor)
            .frame(height: 1)
    }

    private var headerTextColor: ContrastAdaptiveColor {
        ProductivityTextColors.secondary(colorScheme)
    }

    private var primaryValueColor: ContrastAdaptiveColor {
        ProductivityTextColors.leadFigure(colorScheme)
    }

    private var dividerColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(ProductivityLayout.SummaryCard.dividerDarkOpacity)
            : Color.black.opacity(ProductivityLayout.SummaryCard.dividerLightOpacity)
    }

    /// Labels of focus metrics take the focus amber; other labels stay neutral.
    private var focusTitleColor: ContrastAdaptiveColor {
        ProductivityTextColors.focus(colorScheme)
    }

    private var summaryAccentOverlay: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                RadialGradient(
                    colors: [
                        VibePalette.warmAmberAccent.opacity(
                            colorScheme == .dark
                                ? ProductivityLayout.SummaryCard.accentGlowDarkPrimaryOpacity
                                : ProductivityLayout.SummaryCard.accentGlowLightPrimaryOpacity
                        ),
                        VibePalette.warmAmberAccent.opacity(
                            colorScheme == .dark
                                ? ProductivityLayout.SummaryCard.accentGlowDarkSecondaryOpacity
                                : ProductivityLayout.SummaryCard.accentGlowLightSecondaryOpacity
                        ),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: ProductivityLayout.SummaryCard.accentGlowStartRadius,
                    endRadius: ProductivityLayout.SummaryCard.accentGlowEndRadius
                )
            )
    }
}

private struct ProductivityPrimarySummaryMetric: View {
    let title: String
    let value: String
    let accessibilityValue: String
    let titleColor: ContrastAdaptiveColor
    /// The summary covers all finished sessions, whatever range the charts below show.
    let scopeColor: ContrastAdaptiveColor
    let valueColor: ContrastAdaptiveColor
    let dynamicTypeSize: DynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: ProductivityLayout.PrimaryMetric.spacing) {
            // One heading row: what the figure is on the left and its scope on the right. This used
            // to be two rows, and the second one helped push the chart under the tab bar.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: ProductivityLayout.PrimaryMetric.scopeSpacing) {
                    titleText
                    Spacer(minLength: 0)
                    scopeText
                }

                VStack(alignment: .leading, spacing: 4) {
                    titleText
                    scopeText
                }
            }

            Text(value)
                .productivityFont(.primaryFigure)
                .foregroundStyle(valueColor)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(
                    dynamicTypeSize.isAccessibilitySize
                        ? ProductivityLayout.PrimaryMetric.accessibilityMinimumScaleFactor
                        : ProductivityLayout.PrimaryMetric.defaultMinimumScaleFactor
                )
                .multilineTextAlignment(.leading)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), all time")
        .accessibilityValue(accessibilityValue)
    }

    private var titleText: some View {
        Text(title)
            .productivityFont(.sectionLabel)
            .foregroundStyle(titleColor)
            .textCase(.uppercase)
            .tracking(ProductivityLayout.PrimaryMetric.titleTracking)
            .fixedSize()
    }

    private var scopeText: some View {
        Text("All Time")
            .productivityFont(.sectionLabel)
            .foregroundStyle(scopeColor)
            .textCase(.uppercase)
            .tracking(ProductivityLayout.SummaryCard.titleTracking)
            .fixedSize()
    }
}

private struct ProductivitySecondaryMetricsRow: View {
    let snapshot: ProductivityMetricsSnapshot
    let colorScheme: ColorScheme
    let focusLabelColor: ContrastAdaptiveColor

    var body: some View {
        ProductivityMetricPair(
            dividerHeight: ProductivityLayout.SecondaryMetrics.verticalDividerHeight,
            first: ProductivitySecondarySummaryItem(
                title: "Daily Focus Avg",
                value: ProductivityValueFormatting.summaryAverageFocusText(snapshot.averageFocusHoursPerDay),
                accessibilityValue: ProductivityValueFormatting.summaryAverageFocusActiveDayAccessibilityValue(snapshot.averageFocusHoursPerDay),
                titleColor: focusLabelColor,
                colorScheme: colorScheme
            ),
            second: ProductivitySecondarySummaryItem(
                title: "Streak",
                value: ProductivityValueFormatting.summaryStreakText(snapshot.streakLength),
                accessibilityValue: ProductivityValueFormatting.summaryStreakAccessibilityValue(snapshot.streakLength),
                titleColor: ProductivityTextColors.secondary(colorScheme),
                colorScheme: colorScheme
            )
        )
    }
}

private struct ProductivitySecondarySummaryItem: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let value: String
    let accessibilityValue: String
    let titleColor: ContrastAdaptiveColor
    let colorScheme: ColorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: ProductivityLayout.SecondaryMetrics.valueSpacing) {
            Text(title)
                .productivityFont(.metricLabel)
                .foregroundStyle(titleColor)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(ProductivityLayout.SecondaryMetrics.labelMinimumScaleFactor)

            Text(value)
                .productivityFont(.secondaryFigure)
                .foregroundStyle(valueColor)
                .minimumScaleFactor(ProductivityLayout.SecondaryMetrics.valueMinimumScaleFactor)
                .lineLimit(1)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilityValue)
    }

    private var valueColor: ContrastAdaptiveColor {
        ProductivityTextColors.primary(colorScheme)
    }
}

struct ProductivityEmptyStateNote: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("No finished sessions yet.")
            .productivityFont(.caption)
            .foregroundStyle(ProductivityTextColors.secondary(colorScheme))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, ProductivityLayout.EmptyState.horizontalPadding)
            .padding(.top, ProductivityLayout.EmptyState.topPadding)
            .padding(.bottom, ProductivityLayout.EmptyState.bottomPadding)
    }
}
