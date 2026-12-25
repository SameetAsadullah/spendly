import Foundation

/// A month and the month before it, cut to the same days while the month is still running.
struct MonthComparison {
    let month: Date
    let previousMonth: Date
    /// The number of days of each month that count, or nil when whole months count.
    let dayCount: Int?
    let window: DateInterval
    let previousWindow: DateInterval
    private let calendar: Calendar

    init(month: Date, now: Date = .now, calendar: Calendar = .current) {
        let start = calendar.startOfMonth(for: month)
        let previousStart = calendar.date(byAdding: .month, value: -1, to: start) ?? start
        let dayCount: Int? = calendar.isDate(start, equalTo: now, toGranularity: .month)
            ? (calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0) + 1
            : nil

        func window(_ start: Date) -> DateInterval {
            let whole = calendar.monthInterval(for: start)
            guard let dayCount, let end = calendar.date(byAdding: .day, value: dayCount, to: start) else { return whole }
            return DateInterval(start: start, end: min(end, whole.end))
        }

        self.month = start
        self.previousMonth = previousStart
        self.dayCount = dayCount
        self.window = window(start)
        self.previousWindow = window(previousStart)
        self.calendar = calendar
    }

    /// The fractional change against the month before; nil when there is nothing to compare.
    /// A running month with no spending yet is not a fall of 100%.
    func changeRatio(of expenses: [Expense]) -> Double? {
        func total(_ interval: DateInterval) -> Decimal {
            expenses.filter { interval.containsHalfOpen($0.date) }.reduce(0) { $0 + $1.amount }
        }
        let current = total(window)
        let previous = total(previousWindow)
        guard previous > 0, dayCount == nil || current > 0 else { return nil }
        return ((current - previous) / previous).doubleValue
    }

    /// The last day of `month` that counts, or nil when whole months count.
    func lastDay(in month: Date) -> Int? {
        guard let dayCount, let days = calendar.range(of: .day, in: .month, for: month)?.count else { return nil }
        return min(dayCount, days)
    }

    /// "Nov 1–26", or "Nov" when whole months count.
    func label(for month: Date) -> String {
        let name = month.formatted(.dateTime.month(.abbreviated))
        guard let last = lastDay(in: month) else { return name }
        return last == 1 ? "\(name) 1" : "\(name) 1–\(last)"
    }
}
