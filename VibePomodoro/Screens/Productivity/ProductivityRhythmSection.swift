import Charts
import SwiftUI

/// Focus and breaks per slot, stacked like layered liquid, with the range's totals above.
struct ProductivityRhythmCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let buckets: [ProductivityDisplayBucket]
    let range: ProductivityRange
    /// Shared with the sessions card, which lists the tapped slot's sessions.
    @Binding var selectedSlot: Int?

    private let contentInset = ProductivityLayout.cardInset
    private let cornerRadius = ProductivityLayout.TrendCard.cornerRadius

    @ScaledMetric(relativeTo: .caption2) private var labelHeight = ProductivityLayout.TrendCard.chartBottomPadding

    private var selectedBucket: ProductivityDisplayBucket? {
        guard let selectedSlot, buckets.indices.contains(selectedSlot) else { return nil }
        return buckets[selectedSlot]
    }

    var body: some View {
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        let rangeTotals = ProductivityRhythmTotals(buckets)
        // Empty tracks can give up space to the explanation above the card.
        let minimumHeight = rangeTotals.focusTime + rangeTotals.breakTime == 0
            ? ProductivityLayout.TrendCard.emptyChartHeight
            : ProductivityLayout.TrendCard.minimumChartHeight
        let selected = selectedBucket
        let selectionText = selected.map { ProductivityChartFormatting.selectionText(for: $0, range: range) }

        VStack(alignment: .leading, spacing: ProductivityLayout.TrendCard.stackSpacing) {
            HStack(spacing: ProductivityLayout.TrendCard.headerSpacing) {
                Text("Rhythm")
                    .productivityFont(.cardTitle)
                    .foregroundStyle(ProductivityTextColors.primary(colorScheme))

                Spacer(minLength: ProductivityLayout.TrendCard.headerSpacing)

                if !isAccessibilitySize {
                    headerDetail(selectionText: selectionText, alignment: .trailing)
                }
            }

            if isAccessibilitySize {
                headerDetail(selectionText: selectionText, alignment: .leading)
            }

            let shown = selected.map { ProductivityRhythmTotals([$0]) } ?? rangeTotals
            ProductivityMetricPair(
                dividerHeight: 17,
                first: ProductivityLegendItem(
                    title: "Focus",
                    dot: ProductivityPhaseColors.focus(colorScheme),
                    duration: shown.focusTime
                ),
                second: ProductivityLegendItem(
                    title: "Breaks",
                    dot: ProductivityPhaseColors.breaks(colorScheme),
                    duration: shown.breakTime
                )
            )
            .fixedSize(horizontal: false, vertical: true)

            // Let the plot take the remaining space. Keep the labels and their clearance
            // in points even as the scale of the time axis changes.
            GeometryReader { area in
                ProductivityRhythmChart(
                    buckets: buckets,
                    range: range,
                    selectedSlot: $selectedSlot,
                    plotHeight: max(1, area.size.height - labelHeight)
                )
            }
            .frame(
                minHeight: minimumHeight + labelHeight,
                idealHeight: ProductivityLayout.TrendCard.idealChartHeight + labelHeight
            )
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .padding(.horizontal, contentInset)
        .padding(.top, ProductivityLayout.TrendCard.topPadding)
        .padding(.bottom, contentInset)
        .productivityCardChrome(
            colorScheme: colorScheme,
            style: .trend(contentInset: contentInset, cornerRadius: cornerRadius)
        ) {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    VibePalette.amberGold.opacity(
                        colorScheme == .dark
                            ? ProductivityLayout.TrendCard.accentOverlayDarkOpacity
                            : ProductivityLayout.TrendCard.accentOverlayLightOpacity
                    )
                )
        }
    }

    /// The old label is gone before the new one arrives. Both sit at the same edge, and a plain
    /// cross-fade laid one date's letters over the other's for a few frames.
    private static let detailTransition = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.1)),
        removal: .opacity.animation(.easeIn(duration: 0.1))
    )

    /// The chart's window and dates, or a tapped slot's date in their place. They fade where they stand
    /// rather than sliding, since their widths differ.
    private func headerDetail(selectionText: String?, alignment: Alignment) -> some View {
        let dates = ProductivityChartFormatting.rangeDatesText(for: buckets, range: range)
        let lines = ProductivityChartFormatting.rangeCaptionLines(for: buckets, range: range)

        return ZStack(alignment: alignment) {
            if let selectionText {
                detailLabel(selectionText)
                    .id("slot \(selectionText)")
                    .transition(Self.detailTransition)
            } else {
                // The longest line that fits; VoiceOver always hears the whole window.
                ViewThatFits(in: .horizontal) {
                    ForEach(lines, id: \.self) { line in
                        detailLabel(line)
                            .accessibilityLabel("\(range.windowTitle), \(dates)")
                    }
                }
                .id("range \(range.windowTitle) \(dates)")
                .transition(Self.detailTransition)
            }
        }
    }

    private func detailLabel(_ text: String) -> some View {
        Text(text)
            .productivityFont(.caption)
            .foregroundStyle(ProductivityTextColors.secondary(colorScheme))
            .lineLimit(1)
            .monospacedDigit()
    }
}

private struct ProductivityLegendItem: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let dot: Color
    let duration: TimeInterval

    var body: some View {
        let label = HStack(spacing: ProductivityLayout.RhythmStats.dotSpacing) {
            Circle()
                .fill(dot)
                .frame(width: ProductivityLayout.RhythmStats.dotSize, height: ProductivityLayout.RhythmStats.dotSize)
            Text(title)
                .productivityFont(.legendLabel)
                .foregroundStyle(ProductivityTextColors.secondary(colorScheme))
        }
        let value = Text(ProductivityValueFormatting.compactDurationText(duration))
            .productivityFont(.legendValue)
            .foregroundStyle(ProductivityTextColors.primary(colorScheme))
            .monospacedDigit()

        ViewThatFits(in: .horizontal) {
            HStack(spacing: ProductivityLayout.RhythmStats.labelSpacing) {
                label
                value
            }
            .fixedSize()

            VStack(alignment: .leading, spacing: ProductivityLayout.RhythmStats.labelSpacing) {
                label
                value
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(ProductivityValueFormatting.durationAccessibilityText(duration))
    }
}

private struct ProductivityRhythmChart: View {
    @Environment(\.colorScheme) private var colorScheme
    /// Room the "avg" marker keeps clear on the value axis, growing with the axis labels.
    @ScaledMetric(relativeTo: .caption2) private var averageLabelClearance = ProductivityLayout.RhythmChart.averageLabelClearance

    let buckets: [ProductivityDisplayBucket]
    let range: ProductivityRange
    @Binding var selectedSlot: Int?
    let plotHeight: CGFloat

    var body: some View {
        let axisStyle = ProductivityChartFormatting.timeAxisStyle(
            for: buckets.map { $0.focusTime + $0.breakTime }.max() ?? 0
        )
        let slotDomain = -0.5...(Double(max(buckets.count, 1)) - 0.5)
        let averageFocus = ProductivityRhythmTotals.averageFocus(over: buckets)
        // The liquid's surface line, two points of column height in data units.
        let surfaceHeight = axisStyle.upperBound * ProductivityLayout.RhythmChart.surfaceLineHeight
            / plotHeight

        Chart {
            ForEach(buckets) { bucket in
                let total = bucket.focusTime + bucket.breakTime
                let opacity = barOpacity(for: bucket)

                // An invisible column spanning the whole slot carries it for VoiceOver. A tap on its
                // accessibility frame lands in the slot's own span; iOS 27 frames a mark placed at a single
                // x from that x to one slot further, which would put the tap on the next slot.
                BarMark(
                    xStart: .value("Slot start", bucket.slotValue - 0.5),
                    xEnd: .value("Slot end", bucket.slotValue + 0.5)
                )
                .foregroundStyle(Color.clear)
                .accessibilityLabel(ProductivityChartFormatting.selectionAccessibilityText(for: bucket, range: range))
                .accessibilityValue(ProductivityRhythmTotals([bucket]).accessibilityText)

                // Week and Year draw an empty glass in every slot, so a day without focus still shows its place.
                BarMark(
                    x: .value("Slot", bucket.slotValue),
                    yStart: .value("Track start", 0),
                    yEnd: .value("Track end", axisStyle.upperBound),
                    width: .fixed(range.barWidth)
                )
                .clipShape(TopRoundedBarShape(radius: range.barTopCornerRadius + ProductivityLayout.RhythmChart.trackCornerExtra))
                .foregroundStyle(range.showsBarTracks ? trackColor : Color.clear)
                .accessibilityHidden(true)

                if bucket.focusTime > 0 {
                    BarMark(
                        x: .value("Slot", bucket.slotValue),
                        yStart: .value("Focus start", 0),
                        yEnd: .value("Focus", bucket.focusTime),
                        width: .fixed(range.barWidth)
                    )
                    .clipShape(TopRoundedBarShape(radius: bucket.breakTime > 0 ? 0 : range.barTopCornerRadius))
                    .foregroundStyle(focusFill)
                    .opacity(opacity)
                    .accessibilityHidden(true)
                }

                if bucket.breakTime > 0 {
                    BarMark(
                        x: .value("Slot", bucket.slotValue),
                        yStart: .value("Breaks start", bucket.focusTime),
                        yEnd: .value("Breaks", total),
                        width: .fixed(range.barWidth)
                    )
                    .clipShape(TopRoundedBarShape(radius: range.barTopCornerRadius))
                    .foregroundStyle(breakFill)
                    .opacity(opacity)
                    .accessibilityHidden(true)
                }

                if total > surfaceHeight * 2 {
                    BarMark(
                        x: .value("Slot", bucket.slotValue),
                        yStart: .value("Surface start", total - surfaceHeight),
                        yEnd: .value("Surface", total),
                        width: .fixed(range.barWidth)
                    )
                    .clipShape(TopRoundedBarShape(radius: range.barTopCornerRadius))
                    .foregroundStyle(surfaceFill)
                    .opacity(opacity)
                    .accessibilityHidden(true)
                }
            }

            if averageFocus > 0 {
                RuleMark(y: .value("Average focus", averageFocus))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .foregroundStyle(averageColor)
                    .accessibilityLabel("Average focus")
                    .accessibilityValue(ProductivityValueFormatting.durationAccessibilityText(averageFocus))
            }
        }
        .frame(height: plotHeight)
        .chartLegend(.hidden)
        .chartYScale(domain: 0...axisStyle.upperBound)
        .chartXScale(domain: slotDomain)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: axisStyle.values) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                    .foregroundStyle(gridColor)
                AxisTick().foregroundStyle(.clear)
                AxisValueLabel {
                    // The average's marker takes this column; a step label right beside it steps aside.
                    if let axisValue = value.as(Double.self),
                       !isNearAverage(axisValue, averageFocus: averageFocus, upperBound: axisStyle.upperBound) {
                        ProductivityAxisValueLabel(
                            text: ProductivityChartFormatting.axisDurationText(axisValue),
                            color: ProductivityTextColors.secondary(colorScheme)
                        )
                    }
                }
            }

            AxisMarks(position: .trailing, values: averageFocus > 0 ? [averageFocus] : []) { _ in
                AxisValueLabel {
                    ProductivityAxisValueLabel(text: "avg", color: averageColor)
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let plotAnchor = proxy.plotFrame {
                    let plotFrame = geometry[plotAnchor]

                    ZStack(alignment: .topLeading) {
                        // Taps only, so a drag that starts on the chart still scrolls the page.
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { location in
                                toggleSelection(atX: location.x - plotFrame.minX, plotWidth: plotFrame.width)
                            }
                            .accessibilityHidden(true)

                        ProductivityCustomXAxis(
                            buckets: buckets,
                            range: range,
                            plotFrame: plotFrame,
                            textColor: ProductivityTextColors.secondary(colorScheme)
                        )
                        .offset(y: plotFrame.maxY + ProductivityLayout.TrendCard.xAxisOffset)
                    }
                }
            }
        }
    }

    /// The plot fills the chart's height, so points convert to axis units by that height.
    private func isNearAverage(_ value: Double, averageFocus: Double, upperBound: Double) -> Bool {
        guard averageFocus > 0 else { return false }
        let clearance = upperBound * Double(averageLabelClearance / plotHeight)
        return abs(value - averageFocus) <= clearance
    }

    private func barOpacity(for bucket: ProductivityDisplayBucket) -> Double {
        guard let selectedSlot else { return 1 }
        return bucket.slotIndex == selectedSlot ? 1 : ProductivityLayout.TrendCard.unselectedBarOpacity
    }

    /// Tapping a slot shows it in the stats and the sessions; tapping it again, or the axis labels, returns to the range.
    private func toggleSelection(atX x: CGFloat, plotWidth: CGFloat) {
        let slot = ProductivityChartDisplay.slotIndex(atX: x, plotWidth: plotWidth, slotCount: buckets.count)

        withAnimation(.easeOut(duration: 0.15)) {
            selectedSlot = slot == selectedSlot ? nil : slot
        }
    }

    private var isDark: Bool { colorScheme == .dark }

    /// Deeper toward the bottom, like the Focus vessel's liquid: the longer the light's path, the more tint.
    private var focusFill: LinearGradient {
        LinearGradient(
            colors: [
                VibePalette.amberGold.opacity(isDark ? 0.82 : 0.70),
                VibePalette.amberGoldDeep.opacity(isDark ? 0.98 : 0.95)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var breakFill: LinearGradient {
        LinearGradient(
            colors: [
                VibePalette.softJade.opacity(isDark ? 0.72 : 0.62),
                VibePalette.softJadeDeep.opacity(isDark ? 0.92 : 0.86)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Light along the liquid's surface, fading toward the column's walls rather than outlining it.
    private var surfaceFill: LinearGradient {
        LinearGradient(
            colors: [.white.opacity(0), .white.opacity(isDark ? 0.55 : 0.75), .white.opacity(0)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var trackColor: Color {
        isDark
            ? Color.white.opacity(ProductivityLayout.RhythmChart.trackDarkOpacity)
            : Color.black.opacity(ProductivityLayout.RhythmChart.trackLightOpacity)
    }

    /// The dashed line and its "avg" label share the focus labels' amber.
    private var averageColor: ContrastAdaptiveColor {
        ProductivityTextColors.focus(colorScheme)
    }

    private var gridColor: Color {
        isDark
            ? Color.white.opacity(ProductivityLayout.TrendCard.gridDarkOpacity)
            : Color.black.opacity(ProductivityLayout.TrendCard.gridLightOpacity)
    }
}

/// A fixed column keeps the plot's width steady whatever the axis reads.
private struct ProductivityAxisValueLabel: View {
    @ScaledMetric(relativeTo: .caption2) private var width = ProductivityLayout.ChartAxis.valueLabelWidth

    let text: String
    let color: ContrastAdaptiveColor

    var body: some View {
        Text(text)
            .productivityFont(.axisLabel)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(ProductivityLayout.ChartAxis.labelMinimumScaleFactor)
            .frame(width: width, alignment: .leading)
    }
}

private struct ProductivityCustomXAxis: View {
    @ScaledMetric(relativeTo: .caption2) private var labelCenterY: CGFloat = 8

    let buckets: [ProductivityDisplayBucket]
    let range: ProductivityRange
    let plotFrame: CGRect
    let textColor: ContrastAdaptiveColor

    var body: some View {
        if hasValidPlotFrame {
            ZStack(alignment: .topLeading) {
                ForEach(Array(buckets.enumerated()), id: \.element.id) { index, bucket in
                    if range.showsAxisLabel(atSlot: index, slotCount: buckets.count) {
                        Text(ProductivityChartFormatting.xAxisLabel(for: bucket.labelDate, range: range))
                            .productivityFont(.axisLabel)
                            .foregroundStyle(textColor)
                            .lineLimit(1)
                            .minimumScaleFactor(ProductivityLayout.ChartAxis.labelMinimumScaleFactor)
                            .frame(width: labelWidth, alignment: .center)
                            .position(
                                x: plotFrame.minX + slotWidth * (CGFloat(index) + 0.5),
                                y: labelCenterY
                            )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var hasValidPlotFrame: Bool {
        plotFrame.width.isFinite
            && plotFrame.height.isFinite
            && plotFrame.width > 0
            && plotFrame.height > 0
    }

    private var slotWidth: CGFloat {
        plotFrame.width / CGFloat(max(buckets.count, 1))
    }

    /// A sparse label may use the empty slots around it.
    private var labelWidth: CGFloat {
        slotWidth * CGFloat(range.axisLabelStride)
    }
}

private struct TopRoundedBarShape: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let clampedRadius = min(radius, rect.width / 2, rect.height)
        guard clampedRadius > 0 else {
            return Path(CGRect(origin: rect.origin, size: rect.size))
        }

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + clampedRadius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + clampedRadius, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - clampedRadius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + clampedRadius),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
