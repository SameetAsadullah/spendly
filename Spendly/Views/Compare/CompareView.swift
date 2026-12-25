import SwiftData
import SwiftUI

/// Two weeks, months or years side by side.
struct CompareView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @AppStorage(AppSettings.currencyKey) private var currency = AppSettings.defaultCurrency

    @State private var selection: CompareSelection
    @State private var grouping: CompareGrouping = .category

    init(month: Date = .now) {
        _selection = State(initialValue: CompareSelection(month: month))
    }

    var body: some View {
        let comparison = selection.comparison(of: expenses)

        ScrollView {
            if !expenses.isEmpty {
                VStack(spacing: 16) {
                    Picker("Period", selection: unit) {
                        ForEach(PeriodUnit.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    periodPickers(comparison)
                    if comparison.hasRunningPeriod {
                        sameDaysCard(comparison)
                    }
                    totalsCard(comparison)
                    changesCard(comparison)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
        .overlay {
            if expenses.isEmpty {
                ContentUnavailableView("No expenses yet", systemImage: "chart.pie",
                                       description: Text("Add an expense to compare your spending."))
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.large)
    }

    private var unit: Binding<PeriodUnit> {
        Binding(get: { selection.unit }, set: { selection.changeUnit(to: $0) })
    }

    private var stacksColumns: Bool { dynamicTypeSize.isAccessibilitySize }

    // MARK: Cards

    private func periodPickers(_ comparison: PeriodComparison) -> some View {
        let layout = stacksColumns
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        return layout {
            periodPicker("Compare", period: comparison.first, comparison: comparison,
                         selection: Binding(get: { selection.first }, set: { selection.chooseFirst($0) }))
            Text("vs")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            periodPicker("With", period: comparison.second, comparison: comparison,
                         selection: Binding(get: { selection.second }, set: { selection.chooseSecond($0) }))
        }
    }

    private func periodPicker(_ label: String, period: PeriodComparison.Period, comparison: PeriodComparison,
                              selection start: Binding<Date>) -> some View {
        func title(_ interval: DateInterval) -> String {
            PeriodLabel.title(of: interval, unit: comparison.unit, now: comparison.now, calendar: comparison.calendar)
        }

        return Menu {
            Picker(label, selection: start) {
                ForEach(selection.periods(firstExpense: expenses.last?.date, selected: start.wrappedValue), id: \.self) { date in
                    Text(title(comparison.unit.period(containing: date, calendar: comparison.calendar))).tag(date)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                HStack(spacing: 5) {
                    Text(title(period.interval))
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.bold))
                }
                Text(PeriodLabel.range(period.range, now: comparison.now, calendar: comparison.calendar))
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
            .card()
        }
    }

    private func sameDaysCard(_ comparison: PeriodComparison) -> some View {
        Toggle(isOn: $selection.sameDaysOnly) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Same days only")
                    .font(.subheadline.weight(.medium))
                Text(comparison.runningCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func totalsCard(_ comparison: PeriodComparison) -> some View {
        let layout = stacksColumns
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        return VStack(alignment: .leading, spacing: 14) {
            layout {
                total(comparison.first, in: comparison, color: .primary)
                total(comparison.second, in: comparison, color: .secondary)
            }
            Text(comparison.differenceSentence(currency: currency))
                .font(.subheadline.weight(.semibold))
            RunningTotalChart(comparison: comparison, currency: currency)
        }
        .card()
    }

    private func total(_ period: PeriodComparison.Period, in comparison: PeriodComparison, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(period.total.formattedCurrency(currency))
                .font(.listTotalAmount)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(PeriodLabel.range(period.range, now: comparison.now, calendar: comparison.calendar))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func changesCard(_ comparison: PeriodComparison) -> some View {
        let rows = comparison.rows(by: grouping)
        let largest = rows.map { max($0.first, $0.second) }.max() ?? 0
        let firstName = comparison.name(of: comparison.first)
        let secondName = comparison.name(of: comparison.second)

        return VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: "Biggest changes", subtitle: "Top bar is \(firstName), faded bar is \(secondName)")
            Picker("Group by", selection: $grouping) {
                ForEach(CompareGrouping.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            VStack(spacing: 10) {
                ForEach(rows) { row in
                    NavigationLink {
                        ExpenseListView(title: row.name, filter: comparison.filter(for: row))
                    } label: {
                        CompareRowView(row: row, largest: largest, currency: currency,
                                       firstName: firstName, secondName: secondName)
                    }
                    .buttonStyle(.plain)
                    if row.id != rows.last?.id {
                        Divider().padding(.leading, 46)
                    }
                }
            }
            if !rows.isEmpty {
                Text("Red means you spent more, green means less. Tap a row to see its expenses.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private struct CompareRowView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let row: CompareRow
    /// The amount a full-width bar stands for.
    let largest: Decimal
    let currency: String
    let firstName: String
    let secondName: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CategoryIcon(iconName: row.iconName, color: row.color, size: 36)
            VStack(alignment: .leading, spacing: 6) {
                if dynamicTypeSize.isAccessibilitySize {
                    name
                    change
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        name
                        Spacer(minLength: 0)
                        change
                    }
                }
                bar(row.first, opacity: 1)
                    .font(.footnote.weight(.semibold))
                bar(row.second, opacity: 0.35)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.name)
        .accessibilityValue("\(firstName) \(row.first.formattedCurrency(currency)), \(secondName) \(row.second.formattedCurrency(currency)), \(spokenChange)")
        .accessibilityHint("Shows the expenses")
    }

    private var name: some View {
        Text(row.name)
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.leading)
    }

    private var change: some View {
        let difference = row.difference
        let amount = abs(difference).formattedCurrency(currency)
        return Text(difference == 0 ? "No change" : "\(difference > 0 ? "+" : "−")\(amount)")
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(difference == 0 ? Color.secondary : difference > 0 ? .red : .green)
    }

    private var spokenChange: String {
        if row.difference == 0 { return "no change" }
        return "\(abs(row.difference).formattedCurrency(currency)) \(row.difference > 0 ? "more" : "less")"
    }

    private func bar(_ amount: Decimal, opacity: Double) -> some View {
        let ratio = largest > 0 ? max((amount / largest).doubleValue, 0) : 0

        return HStack(spacing: 12) {
            GeometryReader { geometry in
                Capsule()
                    .fill(row.color.opacity(opacity))
                    .frame(width: ratio > 0 ? max(geometry.size.width * ratio, 8) : 0)
            }
            .frame(height: 8)
            // The hidden largest amount gives every row the same bar width.
            Text(largest.formattedCurrency(currency))
                .hidden()
                .overlay(alignment: .trailing) {
                    Text(amount.formattedCurrency(currency))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .monospacedDigit()
        }
    }
}

#if DEBUG
private struct ComparePreview: View {
    var variant: PreviewVariant
    var container: ModelContainer?

    var body: some View {
        NavigationStack {
            CompareView()
        }
        .modelContainer(container ?? PreviewData.container)
        .previewVariant(variant)
    }
}

#Preview("Light") { ComparePreview(variant: .light) }
#Preview("Dark") { ComparePreview(variant: .dark) }
#Preview("Accessibility 3") { ComparePreview(variant: .accessibility) }
#Preview("No expenses") { ComparePreview(variant: .light, container: PreviewData.emptyContainer) }
#endif
