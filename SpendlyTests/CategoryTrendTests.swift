import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct CategoryTrendTests {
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

    private func add(_ amount: Decimal, on date: Date, to category: ExpenseCategory) {
        let expense = Expense(title: "Test", amount: amount, date: date)
        context.insert(expense)
        expense.category = category
    }

    private func category(_ name: String) -> ExpenseCategory {
        let category = ExpenseCategory(name: name, iconName: "tag.fill", colorHex: "#2E86DE")
        context.insert(category)
        return category
    }

    @Test func currentMonthComparesTheSameDays() throws {
        let food = category("Food")
        add(30, on: day(11, 5), to: food)
        add(500, on: day(11, 25), to: food)
        add(60, on: day(12, 3), to: food)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)
        let trend = try #require(report.trends.first)

        #expect(report.dayCount == 20)
        #expect(report.comparisonMonth == calendar.startOfMonth(for: day(11, 1)))
        #expect(trend.current == 60)
        #expect(trend.baseline == 30)
        #expect(trend.change == 1)
    }

    @Test func pastMonthComparesWholeMonthWithTheMonthBefore() throws {
        let food = category("Food")
        add(900, on: day(9, 10), to: food)
        add(150, on: day(10, 2), to: food)
        add(50, on: day(10, 30), to: food)
        add(100, on: day(11, 30), to: food)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(11, 1), now: day(12, 20), calendar: calendar)
        let trend = try #require(report.trends.first)

        #expect(report.dayCount == nil)
        #expect(report.comparisonMonth == calendar.startOfMonth(for: day(10, 1)))
        #expect(trend.baseline == 200)
        #expect(trend.change == -0.5)
    }

    @Test func emptyEarlierMonthsDoNotLowerTheComparison() throws {
        let transport = category("Transport")
        add(1, on: day(9, 29), to: category("Food"))
        add(100, on: day(11, 10), to: transport)
        add(150, on: day(12, 10), to: transport)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)
        let trend = try #require(report.trends.first { $0.category?.name == "Transport" })

        #expect(trend.baseline == 100)
        #expect(trend.change == 0.5)
    }

    @Test func subcategoriesCountTowardTheirMainCategoryAndSortBySpending() throws {
        let food = category("Food")
        let coffee = category("Coffee")
        coffee.parent = food
        let travel = category("Travel")
        add(10, on: day(12, 2), to: coffee)
        add(15, on: day(12, 3), to: food)
        add(20, on: day(12, 4), to: travel)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)

        #expect(report.trends.map(\.category?.name) == ["Food", "Travel"])
        #expect(report.trends.first?.current == 25)
        #expect(report.comparisonMonth == nil)
        #expect(report.trends.first?.change == nil)
    }

    @Test func aCategoryWithNoEarlierSpendingIsNew() throws {
        let food = category("Food")
        let gifts = category("Gifts")
        add(40, on: day(11, 4), to: food)
        add(25, on: day(12, 4), to: gifts)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)

        #expect(report.trends.first { $0.category?.name == "Gifts" }?.isNew == true)
        #expect(report.trends.first { $0.category?.name == "Food" }?.change == -1)
    }

    @Test func aCategoryWithSpendingLaterInThePreviousMonthIsNotNew() throws {
        let rent = category("Rent")
        add(10, on: day(11, 2), to: category("Food"))
        add(900, on: day(11, 28), to: rent)
        add(900, on: day(12, 1), to: rent)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)
        let trend = try #require(report.trends.first { $0.category?.name == "Rent" })

        #expect(!trend.isNew)
        #expect(trend.change == nil)
    }

    @Test func expensesWithoutACategoryHaveATrend() throws {
        let expense = Expense(title: "Parking", amount: 12, date: day(12, 3))
        context.insert(expense)
        add(8, on: day(11, 3), to: category("Food"))

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)
        let trend = try #require(report.trends.first { $0.category == nil })

        #expect(trend.current == 12)
        #expect(trend.isNew)
    }

    @Test func theComparedDaysExistInBothMonths() throws {
        add(40, on: day(11, 30), to: category("Food"))

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 31), calendar: calendar)

        #expect(report.comparison.lastDay(in: day(12, 1)) == 31)
        #expect(report.comparison.lastDay(in: day(11, 1)) == 30)
    }

    @Test func anEmptyPreviousMonthGivesNothingToCompare() throws {
        let food = category("Food")
        add(40, on: day(10, 4), to: food)
        add(25, on: day(12, 4), to: food)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)
        let trend = try #require(report.trends.first)

        #expect(report.comparisonMonth == nil)
        #expect(!trend.isNew)
        #expect(trend.change == nil)
    }
}
