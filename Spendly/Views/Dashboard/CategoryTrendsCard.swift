import SwiftUI

/// The top main categories with a six-month bar strip each and a badge for this month's change.
struct CategoryTrendsCard: View {
    let report: CategoryTrendReport
    let month: Date
    let currency: String

    private static let rowLimit = 5

    var body: some View {
        let rows = Array(report.trends.prefix(Self.rowLimit))

        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Category trends", subtitle: subtitle) {
                NavigationLink {
                    TrendsView(endMonth: month)
                } label: {
                    Text("See all")
                }
            }
            VStack(spacing: 6) {
                ForEach(rows) { trend in
                    NavigationLink {
                        TrendsView(endMonth: month, category: trend.category)
                    } label: {
                        CategoryTrendRow(trend: trend, currency: currency, isPartial: report.dayCount != nil)
                    }
                    .buttonStyle(.plain)
                    if trend.id != rows.last?.id {
                        Divider().padding(.leading, 42)
                    }
                }
            }
            if !report.comparisonMonths.isEmpty {
                Text("Red means you spend more than usual, green means less. Tap a category to see its months.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private var subtitle: String {
        guard let first = report.comparisonMonths.first, let last = report.comparisonMonths.last else {
            return "Not enough history to compare yet"
        }
        let monthName = { (date: Date) in date.formatted(.dateTime.month(.abbreviated)) }
        let range = first == last ? monthName(first) : "\(monthName(first))–\(monthName(last))"
        guard let dayCount = report.dayCount else {
            return "\(month.formatted(.dateTime.month(.wide))) against \(range)"
        }
        let days = dayCount == 1 ? "\(monthName(month)) 1" : "\(monthName(month)) 1–\(dayCount)"
        return "\(days) against the same days of \(range)"
    }
}

private struct CategoryTrendRow: View {
    let trend: CategoryTrend
    let currency: String
    let isPartial: Bool

    var body: some View {
        HStack(spacing: 10) {
            CategoryIcon(category: trend.category, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(trend.category.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(isPartial ? "\(trend.current.formattedCurrency(currency)) so far" : trend.current.formattedCurrency(currency))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MonthStrip(months: trend.months, color: trend.category.color)
            ChangeBadge(trend: trend)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trend.category.name)
        .accessibilityValue("\(trend.current.formattedCurrency(currency)), \(ChangeBadge.spokenChange(trend))")
        .accessibilityHint("Shows the category's months")
    }
}

/// Six small bars, oldest first, with the shown month at full colour.
private struct MonthStrip: View {
    let months: [MonthTotal]
    let color: Color

    private static let height: CGFloat = 30

    var body: some View {
        let highest = months.map(\.total).max() ?? 0
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(months.enumerated()), id: \.offset) { index, item in
                let ratio = highest > 0 ? (item.total / highest).doubleValue : 0
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color.opacity(index == months.count - 1 ? 1 : 0.35))
                    .frame(width: 9, height: max(Self.height * ratio, 2))
            }
        }
        .frame(height: Self.height, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

private struct ChangeBadge: View {
    let trend: CategoryTrend

    var body: some View {
        content
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: 66)
            .background(tint.opacity(0.14), in: Capsule())
            .foregroundStyle(tint)
    }

    @ViewBuilder
    private var content: some View {
        if trend.isNew {
            Text("New")
        } else if let change = trend.change, abs(change) >= CategoryTrends.steadyThreshold {
            HStack(spacing: 2) {
                Image(systemName: change > 0 ? "arrow.up" : "arrow.down")
                Text(Self.percent(change))
            }
        } else if trend.change != nil {
            Text("Steady")
        } else {
            Text("–")
        }
    }

    private var tint: Color {
        guard !trend.isNew, let change = trend.change, abs(change) >= CategoryTrends.steadyThreshold else { return .secondary }
        return change > 0 ? .red : .green
    }

    private static func percent(_ change: Double) -> String {
        abs(change).formatted(.percent.precision(.fractionLength(0)))
    }

    static func spokenChange(_ trend: CategoryTrend) -> String {
        if trend.isNew { return "new this month" }
        guard let change = trend.change else { return "nothing to compare with" }
        if abs(change) < CategoryTrends.steadyThreshold { return "steady" }
        return "\(change > 0 ? "up" : "down") \(percent(change)) against usual"
    }
}
