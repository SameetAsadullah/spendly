import Foundation

enum Recurrence: String, CaseIterable, Identifiable, Codable {
    case never
    case daily
    case weekly
    case biweekly
    case monthly
    case yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .never: "Never"
        case .daily: "Every Day"
        case .weekly: "Every Week"
        case .biweekly: "Every 2 Weeks"
        case .monthly: "Every Month"
        case .yearly: "Every Year"
        }
    }
}

/// What `Expense.recurrenceRaw` holds: a repeat and, for a monthly or yearly repeat that starts
/// after day 28, the day to return to after a shorter month, as in "monthly:31".
struct RecurrenceRule {
    let recurrence: Recurrence
    let day: Int?

    init(rawValue: String) {
        let parts = rawValue.split(separator: ":")
        recurrence = parts.first.flatMap { Recurrence(rawValue: String($0)) } ?? .never
        day = parts.count > 1 ? Int(parts[1]) : nil
    }

    init(_ recurrence: Recurrence, startingOn date: Date, calendar: Calendar = .current) {
        let day = calendar.component(.day, from: date)
        self.recurrence = recurrence
        self.day = (recurrence == .monthly || recurrence == .yearly) && day > 28 ? day : nil
    }

    var rawValue: String {
        day.map { "\(recurrence.rawValue):\($0)" } ?? recurrence.rawValue
    }

    func nextDate(after date: Date, calendar: Calendar = .current) -> Date? {
        let next: Date? = switch recurrence {
        case .never: nil
        case .daily: calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly: calendar.date(byAdding: .weekOfYear, value: 1, to: date)
        case .biweekly: calendar.date(byAdding: .weekOfYear, value: 2, to: date)
        case .monthly: calendar.date(byAdding: .month, value: 1, to: date)
        case .yearly: calendar.date(byAdding: .year, value: 1, to: date)
        }
        guard let next, let day, let days = calendar.range(of: .day, in: .month, for: next)?.count else { return next }
        let shift = min(day, days) - calendar.component(.day, from: next)
        return calendar.date(byAdding: .day, value: shift, to: next)
    }

    /// How many occurrences after `date` are due by `now`, counted up to `limit`.
    func dueCount(after date: Date, now: Date = .now, limit: Int, calendar: Calendar = .current) -> Int {
        var count = 0
        var current = date
        while count < limit, let next = nextDate(after: current, calendar: calendar), next <= now {
            current = next
            count += 1
        }
        return count
    }
}
