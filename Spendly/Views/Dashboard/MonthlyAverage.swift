import Foundation

protocol MonthAmount {
    var month: Date { get }
    var total: Decimal { get }
}

extension MonthTotal: MonthAmount {}
extension SubcategoryMonthTotal: MonthAmount {}

extension MonthlyTrend {
    /// The average of the completed months in `totals` after the month of the first expense in `history`,
    /// because that month is usually only partly logged. It counts alone when there is no later month.
    /// Pass all expenses as `history`, so a rarely used category still averages in its empty months.
    /// Nil when no month qualifies.
    static func average<Total: MonthAmount>(
        of totals: [Total],
        history: [Expense],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Decimal? {
        guard let firstDate = history.map(\.date).min() else { return nil }
        let firstMonth = calendar.startOfMonth(for: firstDate)
        let completed = totals.filter { $0.month < calendar.startOfMonth(for: now) }
        var counted = completed.filter { $0.month > firstMonth }
        if counted.isEmpty {
            counted = completed.filter { $0.month == firstMonth }
        }
        guard !counted.isEmpty else { return nil }
        return counted.reduce(0) { $0 + $1.total } / Decimal(counted.count)
    }
}
