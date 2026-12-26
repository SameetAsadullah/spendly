import Charts
import SwiftUI

/// Running totals of two periods by day, with a legend. A second period without expenses gets no line.
struct RunningTotalChart: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    let comparison: PeriodComparison
    let currency: String
    var chartHeight: CGFloat = 180

    private var showsSecond: Bool { comparison.second.hasSpending }

    private var dayCount: Int { max(comparison.first.dayCount, comparison.second.dayCount) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            chart
                .frame(height: chartHeight)
                // Larger axis labels overlap each other.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            FlowLayout(spacing: 14) {
                legend(comparison.name(of: comparison.first), color: .accentColor, dashed: false)
                if showsSecond {
                    legend(comparison.name(of: comparison.second), color: .secondary, dashed: true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
        .accessibilityHidden(hidesAmounts)
    }

    private var chart: some View {
        Chart {
            if showsSecond {
                line(comparison.second.runningTotals, series: "second")
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
            }
            line(comparison.first.runningTotals, series: "first")
                .foregroundStyle(Color.accentColor)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            if let last = comparison.first.runningTotals.last {
                PointMark(
                    x: .value("Day", Double(comparison.first.runningTotals.count - 1)),
                    y: .value("Spent", last.doubleValue)
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(80)
            }
        }
        // The padding keeps the first and last labels, centred on their day, inside the chart.
        .chartXScale(domain: 0...Double(dayCount - 1), range: .plotDimension(startPadding: 16, endPadding: 16))
        .chartXAxis {
            // The default preset starts a label at its value instead of centring it.
            AxisMarks(preset: .aligned, values: labelDays.map(Double.init)) { value in
                AxisValueLabel(anchor: .top) {
                    if let day = value.as(Double.self) {
                        Text(label(forDay: Int(day)))
                    }
                }
            }
        }
        .compactCurrencyYAxis(currency, isVisible: !hidesAmounts)
    }

    private func line(_ totals: [Decimal], series: String) -> some ChartContent {
        ForEach(Array(totals.enumerated()), id: \.offset) { day, total in
            LineMark(
                x: .value("Day", Double(day)),
                y: .value("Spent", total.doubleValue),
                series: .value("Period", series)
            )
        }
    }

    private func date(forDay day: Int) -> Date {
        comparison.calendar.date(byAdding: .day, value: day, to: comparison.first.interval.start)
            ?? comparison.first.interval.start
    }

    private var labelDays: [Int] {
        switch comparison.unit {
        case .week:
            Array(0..<dayCount)
        case .month:
            Array(stride(from: 0, to: dayCount, by: 7))
        case .year:
            (0..<comparison.first.dayCount).filter { comparison.calendar.component(.day, from: date(forDay: $0)) == 1 }
        }
    }

    private func label(forDay day: Int) -> String {
        let style = PeriodLabel.style(comparison.calendar)
        return switch comparison.unit {
        case .week: date(forDay: day).formatted(style.weekday(.abbreviated))
        case .month: "\(day + 1)"
        case .year: date(forDay: day).formatted(style.month(.narrow))
        }
    }

    private func legend(_ name: String, color: Color, dashed: Bool) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(0..<(dashed ? 2 : 1), id: \.self) { _ in
                    Capsule().fill(color).frame(width: dashed ? 5 : 16, height: 3)
                }
            }
            Text(name)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var spokenSummary: String {
        func spoken(_ period: PeriodComparison.Period) -> String {
            "\(comparison.name(of: period)) reached \((period.runningTotals.last ?? 0).formattedCurrency(currency))"
        }
        let lines = showsSecond ? [comparison.first, comparison.second] : [comparison.first]
        return "Running total chart. " + lines.map(spoken).joined(separator: ", ")
    }
}
