import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct MonthComparisonTests {
    let container: ModelContainer
    let context: ModelContext
    let calendar = Calendar(identifier: .gregorian)

    init() throws {
        container = try ModelContainer.spendly(inMemory: true)
        context = container.mainContext
    }

    private func day(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    private func add(_ amount: Decimal, on date: Date) {
        context.insert(Expense(title: "Test", amount: amount, date: date))
    }

    private func summary(month: Date, now: Date) throws -> MonthSummary {
        MonthSummary(allExpenses: try context.fetch(FetchDescriptor<Expense>()), month: month, now: now, calendar: calendar)
    }

    @Test func currentMonthBadgeComparesTheSameDays() throws {
        add(100, on: day(11, 10))
        add(900, on: day(11, 28))
        add(150, on: day(12, 5))
        add(70, on: day(12, 29))

        let summary = try summary(month: day(12, 1), now: day(12, 26))

        #expect(summary.changeRatio == 0.5)
        #expect(summary.previousTotal == 1000)
        #expect(summary.comparison.lastDay(in: summary.comparison.previousMonth) == 26)
    }

    @Test func endedMonthBadgeComparesWholeMonths() throws {
        add(100, on: day(10, 30))
        add(50, on: day(11, 2))

        let summary = try summary(month: day(11, 1), now: day(12, 26))

        #expect(summary.changeRatio == -0.5)
        #expect(summary.comparison.lastDay(in: summary.comparison.previousMonth) == nil)
    }

    @Test func noBadgeWithoutSpendingInTheSameDays() throws {
        add(900, on: day(11, 28))
        add(150, on: day(12, 5))

        #expect(try summary(month: day(12, 1), now: day(12, 26)).changeRatio == nil)
    }

    @Test func anEmptyCurrentMonthHasNoBadge() throws {
        add(100, on: day(11, 10))

        #expect(try summary(month: day(12, 1), now: day(12, 26)).changeRatio == nil)
    }

    @Test func theDailyAllowanceSpreadsWhatIsLeftOverTheRemainingDays() throws {
        add(321, on: day(12, 5))
        let summary = try summary(month: day(12, 1), now: day(12, 20))

        #expect(summary.dailyAllowance(of: 1197, now: day(12, 20), calendar: calendar) == 73)
        #expect(summary.dailyAllowance(of: 333, now: day(12, 31), calendar: calendar) == 12)
        #expect(summary.dailyAllowance(of: 321, now: day(12, 20), calendar: calendar) == nil)
        #expect(summary.dailyAllowance(of: 1197, now: day(11, 20), calendar: calendar) == nil)
    }

    @Test func monthRowsCompareAgainstTheMonthBeforeThem() throws {
        add(200, on: day(5, 10))
        add(100, on: day(6, 10))
        add(400, on: day(11, 27))
        add(100, on: day(11, 3))
        add(125, on: day(12, 3))
        let expenses = try context.fetch(FetchDescriptor<Expense>())

        func change(_ month: Int) -> Double? {
            MonthComparison(month: day(month, 1), now: day(12, 26), calendar: calendar).changeRatio(of: expenses)
        }

        #expect(change(12) == 0.25)
        #expect(change(6) == -0.5)
        #expect(change(5) == nil)
    }
}
