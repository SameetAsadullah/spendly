import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct MonthlyAverageTests {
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

    /// The average of the 6 months up to December, seen on December 26. `scope` limits the totals only.
    private func average(scope: (Expense) -> Bool = { _ in true }) throws -> Decimal? {
        let expenses = try context.fetch(FetchDescriptor<Expense>())
        let totals = MonthlyTrend.totals(for: expenses.filter(scope), monthsEndingAt: day(12, 1), count: 6, calendar: calendar)
        return MonthlyTrend.average(of: totals, history: expenses, now: day(12, 26), calendar: calendar)
    }

    @Test func skipsTheFirstRecordedMonthAndTheRunningMonth() throws {
        add(5, on: day(9, 28))
        add(100, on: day(10, 3))
        add(300, on: day(11, 3))
        add(999, on: day(12, 3))

        #expect(try average() == 200)
    }

    @Test func aRarelyUsedCategoryAveragesInItsEmptyMonths() throws {
        add(5, on: day(8, 28))
        add(90, on: day(11, 3))

        #expect(try average { $0.amount == 90 } == 30)
    }

    @Test func usesTheFirstMonthWhenNoLaterMonthHasEnded() throws {
        add(40, on: day(11, 20))
        add(999, on: day(12, 3))

        #expect(try average() == 40)
    }

    @Test func thereIsNoAverageBeforeAMonthHasEnded() throws {
        #expect(try average() == nil)
        add(40, on: day(12, 3))
        #expect(try average() == nil)
    }
}
