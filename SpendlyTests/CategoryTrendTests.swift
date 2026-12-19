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
        #expect(report.comparisonMonths == [calendar.startOfMonth(for: day(11, 1))])
        #expect(trend.current == 60)
        #expect(trend.baseline == 30)
        #expect(trend.change == 1)
    }

    @Test func pastMonthComparesWholeMonths() throws {
        let food = category("Food")
        add(100, on: day(8, 10), to: food)
        add(200, on: day(9, 28), to: food)
        add(300, on: day(10, 2), to: food)
        add(100, on: day(11, 30), to: food)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(11, 1), now: day(12, 20), calendar: calendar)
        let trend = try #require(report.trends.first)

        #expect(report.dayCount == nil)
        #expect(report.comparisonMonths.count == 3)
        #expect(trend.baseline == 200)
        #expect(trend.change == -0.5)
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

        #expect(report.trends.map(\.category.name) == ["Food", "Travel"])
        #expect(report.trends.first?.current == 25)
        #expect(report.comparisonMonths.isEmpty)
        #expect(report.trends.first?.change == nil)
    }

    @Test func aCategoryWithNoEarlierSpendingIsNew() throws {
        let food = category("Food")
        let gifts = category("Gifts")
        add(40, on: day(11, 4), to: food)
        add(25, on: day(12, 4), to: gifts)

        let report = CategoryTrends.report(for: try context.fetch(FetchDescriptor<Expense>()), month: day(12, 1), now: day(12, 20), calendar: calendar)

        #expect(report.trends.first { $0.category.name == "Gifts" }?.isNew == true)
        #expect(report.trends.first { $0.category.name == "Food" }?.change == -1)
    }
}
