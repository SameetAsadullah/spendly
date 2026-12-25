import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct RecurrenceTests {
    let container: ModelContainer
    let context: ModelContext
    let calendar = Calendar.current

    init() throws {
        container = try ModelContainer.spendly(inMemory: true)
        context = container.mainContext
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// An expense saved as the editor saves it.
    private func saved(on date: Date, repeating recurrence: Recurrence) -> Expense {
        let expense = Expense()
        context.insert(expense)
        expense.recurrenceRaw = expense.recurrenceRaw(on: date, repeating: recurrence)
        expense.amount = 12
        expense.date = date
        return expense
    }

    private func datesAfterProcessing(through now: Date) throws -> [Date] {
        RecurringExpenseProcessor.process(in: context, now: now)
        return try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date)])).map(\.date)
    }

    @Test func monthlyReturnsToTheIntendedDayAfterAShortMonth() throws {
        _ = saved(on: day(2026, 1, 31), repeating: .monthly)

        #expect(try datesAfterProcessing(through: day(2026, 4, 30))
            == [day(2026, 1, 31), day(2026, 2, 28), day(2026, 3, 31), day(2026, 4, 30)])
        let carriers = try context.fetch(FetchDescriptor<Expense>()).filter { $0.recurrence != .never }
        #expect(carriers.map(\.recurrenceRaw) == ["monthly:31"])
    }

    @Test func yearlyReturnsToLeapDay() throws {
        _ = saved(on: day(2024, 2, 29), repeating: .yearly)

        #expect(try datesAfterProcessing(through: day(2028, 3, 1))
            == [day(2024, 2, 29), day(2025, 2, 28), day(2026, 2, 28), day(2027, 2, 28), day(2028, 2, 29)])
    }

    @Test func plainMonthlyKeepsItsOldBehaviour() throws {
        let expense = Expense(amount: 12, date: day(2026, 1, 31), recurrence: .monthly)
        context.insert(expense)

        #expect(try datesAfterProcessing(through: day(2026, 3, 31))
            == [day(2026, 1, 31), day(2026, 2, 28), day(2026, 3, 28)])
    }

    @Test func theDayIsStoredOnlyAbove28() {
        #expect(saved(on: day(2026, 1, 28), repeating: .monthly).recurrenceRaw == "monthly")
        #expect(saved(on: day(2026, 1, 31), repeating: .weekly).recurrenceRaw == "weekly")
        #expect(saved(on: day(2026, 1, 29), repeating: .monthly).recurrenceRaw == "monthly:29")
    }

    @Test func onlyANewDayOrRepeatResetsTheIntendedDay() {
        let expense = saved(on: day(2026, 2, 28), repeating: .monthly)
        expense.recurrenceRaw = "monthly:31"

        #expect(expense.recurrence == .monthly)
        #expect(expense.recurrenceRaw(on: day(2026, 2, 28).addingTimeInterval(60), repeating: .monthly) == "monthly:31")
        #expect(expense.recurrenceRaw(on: day(2026, 2, 27), repeating: .monthly) == "monthly")
        #expect(expense.recurrenceRaw(on: day(2026, 2, 28), repeating: .yearly) == "yearly")
    }

    @Test func countsTheRepeatsThatSavingAdds() {
        let rule = RecurrenceRule(rawValue: "monthly:31")

        #expect(rule.dueCount(after: day(2026, 1, 31), now: day(2026, 4, 30), limit: 400) == 3)
        #expect(rule.dueCount(after: day(2026, 1, 31), now: day(2026, 2, 27), limit: 400) == 0)
        #expect(rule.dueCount(after: day(2026, 1, 31), now: day(2028, 1, 31), limit: 5) == 5)
    }
}
