import Foundation

struct UpcomingRepeat: Identifiable {
    /// The expense that carries the repeat.
    let expense: Expense
    let date: Date

    var id: String { "\(expense.persistentModelID.hashValue)-\(date.timeIntervalSinceReferenceDate)" }

    /// The repeats still to come between now and the end of the month, soonest first.
    static func restOfMonth(for expenses: [Expense], now: Date = .now, calendar: Calendar = .current) -> [UpcomingRepeat] {
        let end = calendar.monthInterval(for: now).end
        var repeats: [UpcomingRepeat] = []
        for expense in expenses where expense.recurrence != .never {
            var date = expense.date
            while let next = expense.recurrenceRule.nextDate(after: date, calendar: calendar), next < end {
                if next > now {
                    repeats.append(UpcomingRepeat(expense: expense, date: next))
                }
                date = next
            }
        }
        return repeats.sorted { $0.date < $1.date }
    }
}
