import Foundation
import SwiftData

/// One main category's (or Uncategorized) spending over recent months, and how the shown month compares with the months before.
struct CategoryTrend: Identifiable {
    /// Nil for expenses without a category.
    let category: ExpenseCategory?
    /// Oldest first; the last entry is the shown month.
    let months: [MonthTotal]
    /// Spending in the shown month, up to today when it is the current month.
    let current: Decimal
    /// Spending in the same days of the month before; nil when there is no data for that month.
    let baseline: Decimal?
    /// Whether the month before has spending in this category on any day, not only the compared ones.
    let hasPreviousMonthSpending: Bool

    var id: PersistentIdentifier? { category?.persistentModelID }

    /// The change against the baseline as a ratio, nil when there is nothing to compare with.
    var change: Double? {
        guard let baseline, baseline > 0 else { return nil }
        return ((current - baseline) / baseline).doubleValue
    }

    var isNew: Bool { baseline != nil && !hasPreviousMonthSpending && current > 0 }
}

struct CategoryTrendReport {
    let trends: [CategoryTrend]
    /// The month before the shown month, or nil when it has no expenses.
    let comparisonMonth: Date?
    let comparison: MonthComparison

    /// The number of days of each month that count, or nil when whole months count.
    var dayCount: Int? { comparison.dayCount }
}

enum CategoryTrends {
    static let monthCount = 6
    /// Changes smaller than this count as steady.
    static let steadyThreshold = 0.05

    /// Main categories and Uncategorized with spending in the last `monthCount` months, sorted by spending in the shown month.
    /// Each is compared with the same days of the month before. A longer average would count months the
    /// user barely logged as zero spending and show false rises.
    static func report(
        for expenses: [Expense],
        month: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> CategoryTrendReport {
        let comparison = MonthComparison(month: month, now: now, calendar: calendar)
        let previousMonth = calendar.monthInterval(for: comparison.previousMonth)
        let comparisonMonth = expenses.contains { previousMonth.containsHalfOpen($0.date) }
            ? comparison.previousMonth : nil
        let byCategory = Dictionary(grouping: expenses) { $0.category?.mainCategory.persistentModelID }

        let trends: [CategoryTrend] = byCategory.compactMap { _, items in
            let category = items.first?.category?.mainCategory
            let months = MonthlyTrend.totals(for: items, monthsEndingAt: comparison.month, count: monthCount, calendar: calendar)
            guard months.contains(where: { $0.total > 0 }) else { return nil }
            func sum(_ interval: DateInterval) -> Decimal {
                items.filter { interval.containsHalfOpen($0.date) }.reduce(0) { $0 + $1.amount }
            }
            let baseline = comparisonMonth.map { _ in sum(comparison.previousWindow) }
            return CategoryTrend(category: category, months: months, current: sum(comparison.window), baseline: baseline,
                                 hasPreviousMonthSpending: items.contains { previousMonth.containsHalfOpen($0.date) })
        }
        .sorted { lhs, rhs in
            if lhs.current != rhs.current { return lhs.current > rhs.current }
            let lhsTotal = lhs.months.reduce(0) { $0 + $1.total }
            let rhsTotal = rhs.months.reduce(0) { $0 + $1.total }
            if lhsTotal != rhsTotal { return lhsTotal > rhsTotal }
            return (lhs.category?.name ?? "Uncategorized") < (rhs.category?.name ?? "Uncategorized")
        }

        return CategoryTrendReport(trends: trends, comparisonMonth: comparisonMonth, comparison: comparison)
    }
}
