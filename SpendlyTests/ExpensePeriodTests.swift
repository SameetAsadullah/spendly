import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct ExpensePeriodTests {
    let container: ModelContainer
    let context: ModelContext
    let calendar = Calendar.current
    let now: Date

    init() throws {
        container = try ModelContainer.spendly(inMemory: true)
        context = container.mainContext
        now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))!
    }

    private func day(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @discardableResult
    private func add(_ amount: Decimal, on date: Date, to category: ExpenseCategory? = nil,
                     method: PaymentMethod = .card) -> Expense {
        let expense = Expense(title: "Test", amount: amount, date: date, paymentMethod: method)
        context.insert(expense)
        expense.category = category
        return expense
    }

    private func category(_ name: String) -> ExpenseCategory {
        let category = ExpenseCategory(name: name, iconName: "cart.fill", colorHex: "#1DD1A1")
        context.insert(category)
        return category
    }

    private func all() throws -> [Expense] { try context.fetch(FetchDescriptor<Expense>()) }

    @Test func choosingAMonthSelectsIt() {
        var filter = ExpenseFilter()
        #expect(filter.selectedMonth(now: now) == nil)

        filter.select(month: day(12, 1), now: now)
        #expect(filter.datePreset == .thisMonth)
        #expect(filter.selectedMonth(now: now) == calendar.startOfMonth(for: now))

        filter.select(month: day(2, 14), now: now)
        #expect(filter.datePreset == .custom)
        #expect(filter.selectedMonth(now: now) == calendar.startOfMonth(for: day(2, 1)))
    }

    @Test func otherRangesAreNotAMonth() {
        var filter = ExpenseFilter()
        for preset in [DatePreset.allTime, .today, .thisWeek, .last30Days, .last3Months, .thisYear] {
            filter.setPreset(preset, now: now)
            #expect(filter.selectedMonth(now: now) == nil)
        }
        filter.setPreset(.lastMonth, now: now)
        #expect(filter.selectedMonth(now: now) == calendar.startOfMonth(for: day(11, 1)))
    }

    @Test func monthsRunFromTheFirstExpenseWithoutGaps() throws {
        #expect(ExpenseMonths.all(for: [], now: now) == [calendar.startOfMonth(for: now)])

        add(10, on: day(10, 31, year: 2025))
        add(10, on: day(12, 5))
        let months = ExpenseMonths.all(for: try all(), now: now)
        #expect(months.count == 15)
        #expect(months.first == calendar.startOfMonth(for: day(10, 1, year: 2025)))
        #expect(months.last == calendar.startOfMonth(for: now))
    }

    @Test func aLaterExpenseAddsItsMonth() throws {
        add(10, on: day(1, 1, year: 2027))
        #expect(ExpenseMonths.all(for: try all(), now: now).count == 2)
    }

    @Test func allTimeTotalsEveryExpense() throws {
        add(10, on: day(3, 1, year: 2024))
        add(20, on: day(11, 30))
        add(30, on: day(12, 26))
        var filter = ExpenseFilter()
        filter.select(month: now, now: now)
        #expect(filter.apply(to: try all(), now: now).reduce(0) { $0 + $1.amount } == 30)
        filter.setPreset(.allTime, now: now)
        #expect(filter.apply(to: try all(), now: now).reduce(0) { $0 + $1.amount } == 60)
    }

    @Test func changeComparesTheSameDaysWithTheOtherFilters() throws {
        let food = category("Food")
        add(1, on: day(10, 20))
        add(100, on: day(11, 10), to: food)
        add(500, on: day(11, 28), to: food)
        add(110, on: day(12, 5), to: food)
        add(900, on: day(12, 5))
        var filter = ExpenseFilter.category(food)
        filter.select(month: now, now: now)

        let change = try #require(filter.change(in: try all(), now: now))
        #expect(abs(change.ratio - 0.1) < 0.0001)
        #expect(change.shortText == "10% more")
        #expect(change.text.hasPrefix("10% more than "))
    }

    @Test func noChangeAgainstTheFirstMonth() throws {
        add(10, on: day(10, 30))
        add(500, on: day(11, 10))
        var filter = ExpenseFilter()
        filter.select(month: day(11, 1), now: now)
        #expect(filter.change(in: try all(), now: now) == nil)
    }

    @Test func noChangeForOtherRangesOrASearch() throws {
        add(1, on: day(10, 20))
        add(100, on: day(11, 10))
        add(110, on: day(12, 5))
        var filter = ExpenseFilter()
        #expect(filter.change(in: try all(), now: now) == nil)
        filter.select(month: now, now: now)
        #expect(filter.change(in: try all(), now: now) != nil)
        filter.searchText = "test"
        #expect(filter.change(in: try all(), now: now) == nil)
    }

    @Test func aTinyChangeIsNotZeroPercentMore() {
        let change = PeriodChange(ratio: 0.002, previous: "Nov")
        #expect(change.text == "same as Nov")
        #expect(change.shortText == "no change")
    }

    @Test func averageCountsCompletedMonths() throws {
        add(5, on: day(9, 30))
        add(100, on: day(10, 10))
        add(300, on: day(11, 10))
        add(999, on: day(12, 5))
        var filter = ExpenseFilter()
        #expect(filter.monthlyAverage(in: try all(), now: now) == 200)
        filter.select(month: now, now: now)
        #expect(filter.monthlyAverage(in: try all(), now: now) == nil)
    }

    @Test func aChipShowsOneCategoryAndASecondTapShowsAll() {
        let food = category("Food"), travel = category("Travel")
        var filter = ExpenseFilter()
        filter.toggleOnly(food)
        #expect(filter.categoryIDs == [food.persistentModelID])
        filter.toggleOnly(travel)
        #expect(filter.categoryIDs == [travel.persistentModelID])
        filter.toggleOnly(nil)
        #expect(filter.categoryIDs.isEmpty && filter.includeUncategorized)
        filter.toggleOnly(nil)
        #expect(!filter.hasCategoryFilter)
    }

    @Test func clearingOnThePageKeepsTheMonth() {
        var filter = ExpenseFilter()
        filter.select(month: day(10, 1), now: now)
        filter.paymentMethods = [.cash]
        filter.includeUncategorized = true
        filter.clearFilters(keepingDates: true)
        #expect(filter.selectedMonth(now: now) == calendar.startOfMonth(for: day(10, 1)))
        #expect(!filter.hasDetailFilters && !filter.hasCategoryFilter)
        filter.clearFilters()
        #expect(filter.datePreset == .allTime)
    }
}
