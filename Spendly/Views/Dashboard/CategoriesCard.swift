import SwiftData
import SwiftUI

/// The shown month's donut, and one row per category with a six-month bar strip and the change badge.
struct CategoriesCard: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    let summary: MonthSummary
    let report: CategoryTrendReport
    let month: Date
    let currency: String

    /// The tapped donut slice. The inner nil is the Uncategorized slice.
    @State private var selectedSliceID: PersistentIdentifier??
    @State private var showsAll = false

    private static let rowLimit = 5

    private struct Row: Identifiable {
        let trend: CategoryTrend
        /// Nil when the category has nothing in the shown month.
        let slice: CategorySlice?

        var id: PersistentIdentifier? { trend.id }
    }

    var body: some View {
        let trends = Dictionary(uniqueKeysWithValues: report.trends.map { ($0.id, $0) })
        let spent = summary.slices.compactMap { slice in trends[slice.id].map { Row(trend: $0, slice: slice) } }
        let sliceIDs = Set(summary.slices.map(\.id))
        let all = spent + report.trends.filter { !sliceIDs.contains($0.id) }.map { Row(trend: $0, slice: nil) }
        let collapsed = Array(spent.prefix(Self.rowLimit))
        var rows = showsAll ? all : collapsed
        if !showsAll, let hidden = spent.dropFirst(Self.rowLimit).first(where: { selectedSliceID == .some($0.id) }) {
            rows.append(hidden)
        }

        return VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Categories", subtitle: subtitle) {
                NavigationLink {
                    CompareView(month: month)
                } label: {
                    Text("Compare")
                }
            }
            CategoryDonutChart(slices: summary.slices, total: summary.total, currency: currency) { slice in
                selectedSliceID = slice.map { $0.id }
            }

            VStack(spacing: 6) {
                ForEach(rows) { row in
                    NavigationLink {
                        destination(for: row)
                    } label: {
                        CategoryTrendRow(trend: row.trend, total: row.slice?.total ?? 0, monthTotal: summary.total,
                                    currency: currency)
                    }
                    .buttonStyle(.plain)

                    if let slice = row.slice, selectedSliceID == .some(slice.id), !slice.subslices.isEmpty {
                        subcategoryRows(slice)
                    }
                    if row.id != rows.last?.id {
                        Divider().padding(.leading, 42)
                    }
                }
            }
            .animation(.snappy, value: selectedSliceID)

            if all.count > collapsed.count {
                Button(showsAll ? "Show fewer" : "Show all \(all.count) categories") {
                    withAnimation(.snappy) { showsAll.toggle() }
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 32)
            }
            if report.comparisonMonth != nil {
                Text("Red means you spent more than last month, green means less.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private var subtitle: String {
        guard let previous = report.comparisonMonth else {
            return "Not enough history to compare yet"
        }
        guard report.dayCount != nil else {
            let name = { (date: Date) in date.formatted(.dateTime.month(.wide)) }
            return "\(name(month)) against \(name(previous))"
        }
        return "\(report.comparison.label(for: month)) against \(report.comparison.label(for: previous))"
    }

    @ViewBuilder
    private func destination(for row: Row) -> some View {
        if let category = row.trend.category {
            CategoryDetailView(category: category, month: month)
        } else {
            ExpenseListView(title: "Uncategorized", filter: monthFilter(for: nil))
        }
    }

    private func subcategoryRows(_ slice: CategorySlice) -> some View {
        VStack(spacing: 8) {
            ForEach(slice.subslices) { sub in
                NavigationLink {
                    ExpenseListView(title: sub.isRemainder ? "\(slice.name) › No subcategory" : (sub.category?.path ?? sub.name),
                                    filter: subcategoryFilter(for: sub, in: slice))
                } label: {
                    subcategoryRow(sub)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 12)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(slice.color)
                .frame(width: 2)
        }
        .padding(.leading, 12)
        .transition(.opacity)
    }

    private func subcategoryRow(_ sub: CategorySlice) -> some View {
        let share = (sub.total / max(summary.total, 1)).doubleValue.formatted(.percent.precision(.fractionLength(0)))

        return HStack(spacing: 10) {
            CategoryIcon(iconName: sub.isRemainder ? "tray" : sub.iconName, color: sub.color, size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(sub.name)
                    .font(.subheadline)
                    .foregroundStyle(Color.primary)
                Text("\(share) · \(sub.count) \(sub.count == 1 ? "expense" : "expenses")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(sub.total.formattedCurrency(currency, hidden: hidesAmounts))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.primary)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private func subcategoryFilter(for sub: CategorySlice, in slice: CategorySlice) -> ExpenseFilter {
        var filter = monthFilter(for: sub.category)
        if sub.isRemainder, let main = slice.category {
            filter.subcategoryIDs[main.persistentModelID] = [main.persistentModelID]
        }
        return filter
    }

    private func monthFilter(for category: ExpenseCategory?) -> ExpenseFilter {
        var filter = ExpenseFilter.category(category)
        filter.restrict(toMonthOf: month)
        return filter
    }
}

private struct CategoryTrendRow: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let trend: CategoryTrend
    /// Spending in the whole shown month.
    let total: Decimal
    let monthTotal: Decimal
    let currency: String

    private var name: String { trend.category?.name ?? "Uncategorized" }
    private var color: Color { trend.category?.color ?? Theme.uncategorized }
    private var budget: Decimal { trend.category?.monthlyBudget ?? 0 }
    private var progress: Double { budget > 0 ? (total / budget).doubleValue : 0 }
    private var amount: String { total.formattedCurrency(currency, hidden: hidesAmounts) }

    private var share: String {
        (total / max(monthTotal, 1)).doubleValue.formatted(.percent.precision(.fractionLength(0)))
    }

    private var budgetText: String {
        let limit = budget.formattedCurrency(currency, fractionDigits: 0, hidden: hidesAmounts)
        if progress > 1 {
            return "\((total - budget).formattedCurrency(currency, hidden: hidesAmounts)) over \(limit)"
        }
        return "\(progress.formatted(.percent.precision(.fractionLength(0)))) of \(limit)"
    }

    var body: some View {
        let stacks = dynamicTypeSize.isAccessibilitySize

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                CategoryIcon(category: trend.category, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(stacks ? nil : 1)
                        .multilineTextAlignment(.leading)
                    Text("\(amount) · \(share)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if stacks {
                        changeColumns
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !stacks {
                    changeColumns
                }
            }
            .frame(minHeight: 44)
            if budget > 0 {
                BudgetBar(progress: progress, tint: color, height: 6)
                Text(budgetText)
                    .font(progress > 1 ? .caption.weight(.semibold) : .caption)
                    .foregroundStyle(progress > 1 ? Color.red : .secondary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(spokenValue)
        .accessibilityHint(trend.category == nil ? "Shows the expenses" : "Shows the category")
    }

    private var changeColumns: some View {
        HStack(spacing: 10) {
            MonthStrip(months: trend.months, color: color)
            ChangeBadge(trend: trend)
        }
    }

    private var spokenValue: String {
        var parts = [hidesAmounts ? "Amount hidden" : amount, "\(share) of the month", ChangeBadge.spokenChange(trend)]
        if budget > 0 {
            let used = progress.formatted(.percent.precision(.fractionLength(0)))
            parts.append(hidesAmounts ? "\(used) of the budget used" : "budget \(budgetText)")
        }
        return parts.joined(separator: ", ")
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
    @ScaledMetric(relativeTo: .caption) private var width: CGFloat = 66
    let trend: CategoryTrend

    var body: some View {
        content
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: width)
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
        guard let change = trend.change else {
            return trend.hasPreviousMonthSpending ? "nothing in the same days of last month" : "nothing to compare with"
        }
        if abs(change) < CategoryTrends.steadyThreshold { return "steady" }
        return "\(change > 0 ? "up" : "down") \(percent(change)) against last month"
    }
}
