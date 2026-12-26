import Foundation

/// What the month tabs, the category chips and the total bar need from the filter.
extension ExpenseFilter {
    var hasSearch: Bool { !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var hasCategoryFilter: Bool { !categoryIDs.isEmpty || includeUncategorized }

    /// Filters that neither the month tabs nor the category chips show.
    var hasDetailFilters: Bool {
        !paymentMethods.isEmpty || minAmount != nil || maxAmount != nil || !tags.isEmpty || recurringOnly
            || subcategoryIDs.values.contains { !$0.isEmpty }
    }

    /// The month that the dates cover exactly, or nil for All Time and every other range.
    func selectedMonth(now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard let interval = datePreset.interval(customStart: customStart, customEnd: customEnd, now: now, calendar: calendar),
              interval == calendar.monthInterval(for: interval.start)
        else { return nil }
        return interval.start
    }

    /// The current month is stored as "This Month", which is what the filter sheet then shows.
    mutating func select(month: Date, now: Date = .now, calendar: Calendar = .current) {
        if calendar.isDate(month, equalTo: now, toGranularity: .month) {
            setPreset(.thisMonth, now: now, calendar: calendar)
        } else {
            restrict(toMonthOf: month, calendar: calendar)
        }
    }

    mutating func clearCategories() {
        categoryIDs = []
        subcategoryIDs = [:]
        includeUncategorized = false
    }

    /// Shows only this main category, or only uncategorized expenses when nil. A second call shows all again.
    mutating func toggleOnly(_ main: ExpenseCategory?) {
        let only = ExpenseFilter.category(main)
        let isOnly = categoryIDs == only.categoryIDs && includeUncategorized == only.includeUncategorized
        clearCategories()
        if !isOnly {
            categoryIDs = only.categoryIDs
            includeUncategorized = only.includeUncategorized
        }
    }

    /// The selected month against the month before, with every other filter applied to both.
    /// Nil against the month of the first expense, because that month is usually only partly logged.
    func change(in expenses: [Expense], now: Date = .now, calendar: Calendar = .current) -> PeriodChange? {
        // A repeat moves to its newest expense, so past months never hold one.
        guard !hasSearch, !recurringOnly,
              let month = selectedMonth(now: now, calendar: calendar), month <= now
        else { return nil }
        let comparison = MonthComparison(month: month, now: now, calendar: calendar)
        guard let firstDate = expenses.map(\.date).min(),
              comparison.previousMonth > calendar.startOfMonth(for: firstDate)
        else { return nil }
        var undated = self
        undated.datePreset = .allTime
        guard let ratio = comparison.changeRatio(of: undated.apply(to: expenses, now: now)) else { return nil }
        return PeriodChange(ratio: ratio, previous: comparison.label(for: comparison.previousMonth))
    }

    /// The average month for All Time, or nil for other ranges.
    func monthlyAverage(in expenses: [Expense], now: Date = .now, calendar: Calendar = .current) -> Decimal? {
        guard datePreset == .allTime, !hasSearch, !recurringOnly else { return nil }
        let months = ExpenseMonths.all(for: expenses, now: now, calendar: calendar)
        guard let last = months.last else { return nil }
        let totals = MonthlyTrend.totals(for: apply(to: expenses, now: now), monthsEndingAt: last,
                                         count: months.count, calendar: calendar)
        return MonthlyTrend.average(of: totals, history: expenses, now: now, calendar: calendar)
    }
}

struct PeriodChange: Equatable {
    let ratio: Double
    /// "Nov 1–26", or "Nov" when whole months count.
    let previous: String

    private var percent: String { abs(ratio).formatted(.percent.precision(.fractionLength(0))) }
    private var isSame: Bool { (abs(ratio) * 100).rounded() == 0 }

    var text: String { isSame ? "same as \(previous)" : "\(shortText) than \(previous)" }
    var shortText: String { isSame ? "no change" : "\(percent) \(ratio > 0 ? "more" : "less")" }
}

enum ExpenseMonths {
    /// Every month from the first expense to now, oldest first, and later months that already hold an expense.
    static func all(for expenses: [Expense], now: Date = .now, calendar: Calendar = .current) -> [Date] {
        let dates = expenses.map(\.date) + [now]
        guard let first = dates.min(), let last = dates.max() else { return [] }
        var months: [Date] = []
        var month = calendar.startOfMonth(for: first)
        while month <= last {
            months.append(month)
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return months
    }
}
