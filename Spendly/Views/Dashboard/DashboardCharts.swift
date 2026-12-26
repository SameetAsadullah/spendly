import Charts
import SwiftUI

struct CategoryDonutChart: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    let slices: [CategorySlice]
    let total: Decimal
    let currency: String
    var onSelect: (CategorySlice?) -> Void = { _ in }
    @State private var selectedAngle: Double?

    private var selectedSlice: CategorySlice? {
        guard let selectedAngle else { return nil }
        var cumulative = 0.0
        for slice in slices {
            cumulative += slice.total.doubleValue
            if selectedAngle <= cumulative { return slice }
        }
        return nil
    }

    var body: some View {
        let selected = selectedSlice
        let selectedID = selected.map { $0.id }

        ZStack {
            Chart(slices) { slice in
                SectorMark(
                    angle: .value("Amount", slice.total.doubleValue),
                    innerRadius: .ratio(0.6),
                    outerRadius: .ratio(selectedID == .some(slice.id) ? 1 : 0.9),
                    angularInset: 1.5
                )
                .cornerRadius(5)
                .foregroundStyle(slice.color)
                .opacity(selectedID == nil || selectedID == .some(slice.id) ? 1 : 0.4)
            }
            .chartLegend(.hidden)
            .chartAngleSelection(value: $selectedAngle)
            .accessibilityHidden(hidesAmounts)

            VStack(spacing: 2) {
                if let selected {
                    Text(selected.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(selected.total.formattedCurrency(currency, hidden: hidesAmounts))
                        .font(.headline)
                    Text((selected.total / max(total, 1)).doubleValue.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Total")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(total.formattedCurrency(currency, hidden: hidesAmounts))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Text("Tap a slice")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: 120)
            .allowsHitTesting(false)
        }
        .frame(height: 230)
        .animation(.snappy, value: selectedAngle)
        .onChange(of: selectedAngle) { onSelect(selectedSlice) }
    }
}

struct DailySpendingChart: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    let daily: [DailyTotal]
    let interval: DateInterval
    let average: Decimal
    let currency: String
    var now: Date = .now
    var height: CGFloat = 190

    private var days: [Date] {
        let calendar = Calendar.current
        let count = calendar.range(of: .day, in: .month, for: interval.start)?.count ?? 30
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
    }

    var body: some View {
        let calendar = Calendar.current
        let totals = Dictionary(uniqueKeysWithValues: daily.map { ($0.day, $0.total) })
        let labelDays = days.filter { [1, 8, 15, 22, 29].contains(calendar.component(.day, from: $0)) }

        Chart {
            // Days after today get no mark.
            ForEach(days.filter { $0 <= now }, id: \.self) { day in
                BarMark(
                    x: .value("Day", day, unit: .day),
                    y: .value("Spent", (totals[day] ?? 0).doubleValue)
                )
                .foregroundStyle(Color.accentColor)
                .cornerRadius(3)
            }
            if average > 0 {
                AverageRule(label: "Daily average", average: average, currency: currency, hidden: hidesAmounts)
            }
        }
        .chartXScale(domain: interval.start...interval.end)
        .chartXAxis {
            // A day's bar is centred on its noon.
            AxisMarks(preset: .aligned, values: labelDays.map { $0.addingTimeInterval(43_200) }) { _ in
                AxisValueLabel(format: .dateTime.day(), anchor: .top)
            }
        }
        .currencyYAxis(currency, isVisible: !hidesAmounts)
        .accessibilityHidden(hidesAmounts)
        .frame(height: height)
    }
}

struct MonthlyTrendChart: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    enum Style {
        /// Overview card: no axis, no average, value above the selected bar.
        case compact
        /// Trends: average line and a compact currency axis.
        case detailed
    }

    let totals: [MonthTotal]
    let currency: String
    var highlightedMonth: Date?
    var style: Style = .detailed
    var height: CGFloat = 190
    var tint: Color = .accentColor
    var average: Decimal?

    private var dimmedOpacity: Double { style == .compact ? 0.3 : 0.35 }

    var body: some View {
        Chart {
            ForEach(totals) { item in
                let isHighlighted = highlightedMonth == nil || item.month == highlightedMonth
                BarMark(
                    x: .value("Month", item.month, unit: .month),
                    y: .value("Spent", item.total.doubleValue)
                )
                .foregroundStyle(tint)
                .opacity(isHighlighted ? 1 : dimmedOpacity)
                .cornerRadius(4)
                .annotation(position: .top) {
                    if style == .compact, isHighlighted, item.total > 0 {
                        Text(item.total.formattedCurrency(currency, fractionDigits: 0, hidden: hidesAmounts))
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                    }
                }
            }
            if style == .detailed, let average, average > 0 {
                AverageRule(label: "Monthly average", average: average, currency: currency)
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(totals.count > 6 ? .narrow : .abbreviated), centered: true)
            }
        }
        .compactCurrencyYAxis(currency, isVisible: style == .detailed && !hidesAmounts)
        .accessibilityHidden(hidesAmounts)
        .frame(height: height)
    }
}

/// Monthly totals of one main category, stacked by subcategory.
struct SubcategoryTrendChart: View {
    let totals: [SubcategoryMonthTotal]
    let series: [SubcategorySeries]
    let currency: String
    var highlightedMonth: Date?
    var showsAxis = true
    var showsLegend = true
    var height: CGFloat = 190

    private var monthCount: Int { Set(totals.map(\.month)).count }

    var body: some View {
        Chart(totals) { item in
            BarMark(
                x: .value("Month", item.month, unit: .month),
                y: .value("Spent", item.total.doubleValue)
            )
            .foregroundStyle(by: .value("Subcategory", item.series.name))
            .opacity(highlightedMonth == nil || item.month == highlightedMonth ? 1 : 0.35)
        }
        .chartForegroundStyleScale(domain: series.map(\.name), range: series.map(\.color))
        .chartLegend(showsLegend ? .visible : .hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(monthCount > 6 ? .narrow : .abbreviated), centered: true)
            }
        }
        .compactCurrencyYAxis(currency, isVisible: showsAxis)
        .frame(height: height)
    }
}

struct AverageRule: ChartContent {
    let label: String
    let average: Decimal
    let currency: String
    var hidden = false

    var body: some ChartContent {
        RuleMark(y: .value(label, average.doubleValue))
            .foregroundStyle(Color.orange)
            .lineStyle(Theme.averageLineStyle)
            .annotation(position: .top, alignment: .leading) {
                Text("avg \(average.formattedCurrency(currency, fractionDigits: 0, hidden: hidden))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 4)
                    // Keeps the label readable over a tall bar.
                    .background(Color(.secondarySystemGroupedBackground).opacity(0.9), in: Capsule())
            }
    }
}

extension View {
    /// Trailing axis with compact currency labels ("$1.2K") on iOS 18, whole currency before it.
    func compactCurrencyYAxis(_ currency: String, isVisible: Bool = true) -> some View {
        chartYAxis {
            if isVisible {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            if #available(iOS 18, *) {
                                Text(amount, format: .currency(code: currency).notation(.compactName).precision(.fractionLength(0)))
                            } else {
                                Text(amount, format: .currency(code: currency).precision(.fractionLength(0)))
                            }
                        }
                    }
                }
            }
        }
    }

    func currencyYAxis(_ currency: String, isVisible: Bool = true) -> some View {
        chartYAxis {
            if isVisible {
                AxisMarks(position: .trailing) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount, format: .currency(code: currency).precision(.fractionLength(0)))
                        }
                    }
                }
            }
        }
    }
}
