import Foundation
import SwiftData

/// One main category's spending over recent months, and how the shown month compares with the months before.
struct CategoryTrend: Identifiable {
    let category: ExpenseCategory
    /// Oldest first; the last entry is the shown month.
    let months: [MonthTotal]
    /// Spending in the shown month, up to today when it is the current month.
    let current: Decimal
    /// Average spending in the same days of the comparison months; nil when there are no such months.
    let baseline: Decimal?

    var id: PersistentIdentifier { category.persistentModelID }

    /// The change against the baseline as a ratio, nil when there is nothing to compare with.
    var change: Double? {
        guard let baseline, baseline > 0 else { return nil }
        return ((current - baseline) / baseline).doubleValue
    }

    var isNew: Bool { baseline == 0 && current > 0 }
}

struct CategoryTrendReport {
    let trends: [CategoryTrend]
    /// The months the shown month is compared with, oldest first.
    let comparisonMonths: [Date]
    /// The number of days of each month that count, or nil when whole months count.
    let dayCount: Int?
}

enum CategoryTrends {
    static let monthCount = 6
    static let comparisonCount = 3
    /// Changes smaller than this count as steady.
    static let steadyThreshold = 0.05

    /// Main categories with spending in the last `monthCount` months, sorted by spending in the shown month.
    /// Comparison months before the first recorded expense are left out, so a new install does not look like a rise.
    static func report(
        for expenses: [Expense],
        month: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> CategoryTrendReport {
        let shownMonth = calendar.startOfMonth(for: month)
        let isCurrent = calendar.isDate(shownMonth, equalTo: now, toGranularity: .month)
        let dayCount: Int? = isCurrent
            ? (calendar.dateComponents([.day], from: shownMonth, to: calendar.startOfDay(for: now)).day ?? 0) + 1
            : nil

        let firstMonth = expenses.map(\.date).min().map { calendar.startOfMonth(for: $0) }
        let comparisonMonths: [Date] = (1...comparisonCount).reversed().compactMap { offset in
            guard let candidate = calendar.date(byAdding: .month, value: -offset, to: shownMonth),
                  let firstMonth, candidate >= firstMonth else { return nil }
            return candidate
        }

        func window(_ start: Date) -> DateInterval {
            let whole = calendar.monthInterval(for: start)
            guard let dayCount, let end = calendar.date(byAdding: .day, value: dayCount, to: start) else { return whole }
            return DateInterval(start: start, end: min(end, whole.end))
        }

        let shownWindow = window(shownMonth)
        let comparisonWindows = comparisonMonths.map(window)
        let byCategory = Dictionary(grouping: expenses.filter { $0.category != nil }) {
            $0.category!.mainCategory.persistentModelID
        }

        let trends: [CategoryTrend] = byCategory.compactMap { _, items in
            guard let category = items.first?.category?.mainCategory else { return nil }
            let months = MonthlyTrend.totals(for: items, monthsEndingAt: shownMonth, count: monthCount, calendar: calendar)
            guard months.contains(where: { $0.total > 0 }) else { return nil }
            func sum(_ interval: DateInterval) -> Decimal {
                items.filter { interval.containsHalfOpen($0.date) }.reduce(0) { $0 + $1.amount }
            }
            let baseline: Decimal? = comparisonWindows.isEmpty
                ? nil
                : comparisonWindows.reduce(0) { $0 + sum($1) } / Decimal(comparisonWindows.count)
            return CategoryTrend(category: category, months: months, current: sum(shownWindow), baseline: baseline)
        }
        .sorted { lhs, rhs in
            if lhs.current != rhs.current { return lhs.current > rhs.current }
            let lhsTotal = lhs.months.reduce(0) { $0 + $1.total }
            let rhsTotal = rhs.months.reduce(0) { $0 + $1.total }
            if lhsTotal != rhsTotal { return lhsTotal > rhsTotal }
            return lhs.category.name < rhs.category.name
        }

        return CategoryTrendReport(trends: trends, comparisonMonths: comparisonMonths, dayCount: dayCount)
    }
}
