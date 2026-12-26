import Foundation
import Testing
@testable import Spendly

struct UpcomingRepeatsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: 12))!
    }

    private func expense(_ date: Date, _ recurrence: Recurrence, day: Int? = nil) -> Expense {
        let expense = Expense(amount: 1, date: date, recurrence: recurrence)
        if let day {
            expense.recurrenceRaw = "\(recurrence.rawValue):\(day)"
        }
        return expense
    }

    private func dates(_ expenses: [Expense], now: Date) -> [Date] {
        UpcomingRepeat.restOfMonth(for: expenses, now: now, calendar: calendar).map(\.date)
    }

    @Test func aWeeklyRepeatCanOccurSeveralTimes() {
        let found = dates([expense(date(3, 1), .weekly)], now: date(3, 9))
        #expect(found == [date(3, 15), date(3, 22), date(3, 29)])
    }

    @Test func aMonthlyRepeatOnDay31FallsOnTheLastDayOfAShortMonth() {
        let found = dates([expense(date(1, 31), .monthly, day: 31)], now: date(2, 1))
        #expect(found == [date(2, 28)])
    }

    @Test func nothingAfterTheEndOfTheMonthOrWithoutARepeat() {
        let expenses = [expense(date(3, 20), .monthly), expense(date(3, 2), .never), expense(date(3, 30), .weekly)]
        #expect(dates(expenses, now: date(3, 25)).isEmpty)
    }

    @Test func soonestComesFirst() {
        let found = dates([expense(date(3, 24), .weekly), expense(date(3, 28), .daily)], now: date(3, 29))
        #expect(found == [date(3, 30), date(3, 31), date(3, 31)])
    }
}
