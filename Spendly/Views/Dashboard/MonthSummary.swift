import SwiftData
import SwiftUI

struct CategorySlice: Identifiable {
    let id: PersistentIdentifier?
    let category: ExpenseCategory?
    let total: Decimal
    let count: Int
    /// For a main category with subcategories: one slice per subcategory with spending, largest first,
    /// plus a "No subcategory" slice for expenses on the main category itself.
    var subslices: [CategorySlice] = []
    /// The "No subcategory" slice: expenses on the main category itself.
    var isRemainder = false

    var name: String { isRemainder ? "No subcategory" : (category?.name ?? "Uncategorized") }
    var iconName: String { category?.iconName ?? "questionmark" }
    var color: Color { isRemainder ? Theme.uncategorized : (category?.color ?? Theme.uncategorized) }

    /// Groups expenses by main category, with subcategory spending rolled up into it.
    static func byMainCategory(_ expenses: [Expense]) -> [CategorySlice] {
        Dictionary(grouping: expenses) { $0.category?.mainCategory.persistentModelID }
            .map { id, items in
                let main = items.first?.category?.mainCategory
                return CategorySlice(
                    id: id,
                    category: main,
                    total: items.reduce(0) { $0 + $1.amount },
                    count: items.count,
                    subslices: main.map { $0.hasSubcategories ? bySubcategory(items, of: $0) : [] } ?? []
                )
            }
            .sorted { $0.total > $1.total }
    }

    private static func bySubcategory(_ expenses: [Expense], of main: ExpenseCategory) -> [CategorySlice] {
        let groups = Dictionary(grouping: expenses) { $0.category?.persistentModelID }
        let subslices = groups
            .compactMap { id, items -> CategorySlice? in
                guard let category = items.first?.category, category.isSubcategory else { return nil }
                return CategorySlice(id: id, category: category, total: items.reduce(0) { $0 + $1.amount }, count: items.count)
            }
            .sorted { $0.total > $1.total }
        guard let direct = groups[main.persistentModelID], !direct.isEmpty else { return subslices }
        let remainder = CategorySlice(id: main.persistentModelID, category: main,
                                      total: direct.reduce(0) { $0 + $1.amount }, count: direct.count, isRemainder: true)
        return subslices + [remainder]
    }
}

struct DailyTotal: Identifiable {
    let day: Date
    let total: Decimal
    var id: Date { day }
}

struct MonthSummary {
    let interval: DateInterval
    let expenses: [Expense]
    let total: Decimal
    /// The whole of the month before.
    let previousTotal: Decimal
    let comparison: MonthComparison
    /// Fractional change against the month before, over the same days; nil when there is nothing to compare.
    let changeRatio: Double?
    let slices: [CategorySlice]
    let daily: [DailyTotal]
    let daysCounted: Int

    init(allExpenses: [Expense], month: Date, now: Date = .now, calendar: Calendar = .current) {
        let interval = calendar.monthInterval(for: month)
        let comparison = MonthComparison(month: month, now: now, calendar: calendar)
        let previousInterval = calendar.monthInterval(for: comparison.previousMonth)

        let inMonth = allExpenses.filter { interval.containsHalfOpen($0.date) }
        self.interval = interval
        self.expenses = inMonth.sorted { $0.date > $1.date }
        self.total = inMonth.reduce(0) { $0 + $1.amount }
        self.previousTotal = allExpenses
            .filter { previousInterval.containsHalfOpen($0.date) }
            .reduce(0) { $0 + $1.amount }
        self.comparison = comparison
        self.changeRatio = comparison.changeRatio(of: allExpenses)

        self.slices = CategorySlice.byMainCategory(inMonth)

        let byDay = Dictionary(grouping: inMonth) { calendar.startOfDay(for: $0.date) }
        self.daily = byDay
            .map { DailyTotal(day: $0.key, total: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.day < $1.day }

        let daysInMonth = calendar.range(of: .day, in: .month, for: interval.start)?.count ?? 30
        if interval.containsHalfOpen(now) {
            self.daysCounted = calendar.component(.day, from: now)
        } else if interval.start > now {
            self.daysCounted = 1
        } else {
            self.daysCounted = daysInMonth
        }
    }

    var count: Int { expenses.count }
    var dailyAverage: Decimal { total / Decimal(max(daysCounted, 1)) }
    var largest: Expense? { expenses.max { $0.amount < $1.amount } }

    /// What is left of `budget` for each day from today to the end of the month, today included.
    /// Nil for another month or when nothing is left.
    func dailyAllowance(of budget: Decimal, now: Date = .now, calendar: Calendar = .current) -> Decimal? {
        guard interval.containsHalfOpen(now), budget > total else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: interval.end).day ?? 1
        return (budget - total) / Decimal(max(days, 1))
    }

    /// A main category's total includes its subcategories.
    func spent(in category: ExpenseCategory) -> Decimal {
        let main = slices.first { $0.id == category.mainCategory.persistentModelID }
        guard category.isSubcategory else { return main?.total ?? 0 }
        return main?.subslices.first { $0.id == category.persistentModelID && !$0.isRemainder }?.total ?? 0
    }
}

struct MonthTotal: Identifiable {
    let month: Date
    let total: Decimal
    let count: Int
    var id: Date { month }
}

enum MonthlyTrend {
    /// Oldest month first. Months without expenses are included with a zero total.
    static func totals(
        for expenses: [Expense],
        monthsEndingAt end: Date,
        count: Int,
        calendar: Calendar = .current
    ) -> [MonthTotal] {
        let lastMonth = calendar.startOfMonth(for: end)
        let byMonth = Dictionary(grouping: expenses) { calendar.startOfMonth(for: $0.date) }
        return (0..<count).reversed().compactMap { offset in
            guard let month = calendar.date(byAdding: .month, value: -offset, to: lastMonth) else { return nil }
            let items = byMonth[month] ?? []
            return MonthTotal(month: month, total: items.reduce(0) { $0 + $1.amount }, count: items.count)
        }
    }
}

/// One band of a main category's stacked charts: a subcategory, or "No subcategory".
struct SubcategorySeries: Identifiable, Hashable {
    let id: PersistentIdentifier
    let name: String
    let color: Color
    let isRemainder: Bool
}

struct SubcategoryMonthTotal: Identifiable {
    let month: Date
    let series: SubcategorySeries
    let total: Decimal
    var id: String { "\(month.timeIntervalSinceReferenceDate)-\(series.name)" }
}

extension MonthlyTrend {
    /// The subcategories in order, shaded from the parent colour, then "No subcategory" in gray.
    static func series(for main: ExpenseCategory) -> [SubcategorySeries] {
        let subcategories = main.sortedSubcategories
        let shaded = subcategories.enumerated().map { index, subcategory in
            SubcategorySeries(
                id: subcategory.persistentModelID,
                name: subcategory.name,
                color: ExpenseCategory.shade(of: main.color, index: index, count: subcategories.count),
                isRemainder: false
            )
        }
        let remainder = SubcategorySeries(id: main.persistentModelID, name: "No subcategory",
                                          color: Theme.uncategorized, isRemainder: true)
        return shaded + [remainder]
    }

    /// Oldest month first, one entry per month and series, zero totals included.
    static func subcategoryTotals(
        for expenses: [Expense],
        of main: ExpenseCategory,
        monthsEndingAt end: Date,
        count: Int,
        calendar: Calendar = .current
    ) -> [SubcategoryMonthTotal] {
        let series = series(for: main)
        let mainID = main.persistentModelID
        let scoped = expenses.filter { $0.category?.mainCategory.persistentModelID == mainID }
        let months = totals(for: [], monthsEndingAt: end, count: count, calendar: calendar).map(\.month)
        let grouped = Dictionary(grouping: scoped) { expense in
            MonthKey(month: calendar.startOfMonth(for: expense.date), seriesID: expense.category?.persistentModelID ?? mainID)
        }
        return months.flatMap { month in
            series.map { item in
                let items = grouped[MonthKey(month: month, seriesID: item.id)] ?? []
                return SubcategoryMonthTotal(month: month, series: item, total: items.reduce(0) { $0 + $1.amount })
            }
        }
    }

    private struct MonthKey: Hashable {
        let month: Date
        let seriesID: PersistentIdentifier
    }
}
