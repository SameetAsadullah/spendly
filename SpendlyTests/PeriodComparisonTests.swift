import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct PeriodComparisonTests {
    let container: ModelContainer
    let context: ModelContext
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }()

    init() throws {
        container = try ModelContainer.spendly(inMemory: true)
        context = container.mainContext
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func midnight(_ year: Int, _ month: Int, _ day: Int) -> Date {
        self.day(year, month, day, hour: 0)
    }

    @discardableResult
    private func add(_ amount: Decimal, on date: Date, to category: ExpenseCategory? = nil,
                     by method: PaymentMethod = .card) -> Expense {
        let expense = Expense(title: "Test", amount: amount, date: date, paymentMethod: method)
        context.insert(expense)
        expense.category = category
        return expense
    }

    private func category(_ name: String, parent: ExpenseCategory? = nil) -> ExpenseCategory {
        let category = ExpenseCategory(name: name, iconName: "tag.fill", colorHex: "#2E86DE")
        context.insert(category)
        category.parent = parent
        return category
    }

    private func comparison(_ unit: PeriodUnit, _ first: Date, _ second: Date, now: Date,
                            sameDaysOnly: Bool = true) throws -> PeriodComparison {
        PeriodComparison(unit: unit, first: first, second: second, sameDaysOnly: sameDaysOnly,
                         expenses: try context.fetch(FetchDescriptor<Expense>()), now: now, calendar: calendar)
    }

    @Test func weeksAreCutToTheElapsedDays() throws {
        // 2026-12-16 is a Wednesday; weeks start on Monday here.
        add(10, on: day(2026, 12, 9))
        add(90, on: day(2026, 12, 11))
        add(30, on: day(2026, 12, 15))

        let result = try comparison(.week, day(2026, 12, 16), day(2026, 12, 9), now: day(2026, 12, 16))

        #expect(result.first.range == DateInterval(start: midnight(2026, 12, 14), end: midnight(2026, 12, 17)))
        #expect(result.second.range == DateInterval(start: midnight(2026, 12, 7), end: midnight(2026, 12, 10)))
        #expect(result.first.total == 30)
        #expect(result.second.total == 10)
        #expect(result.second.runningTotals == [0, 0, 10, 10, 100, 100, 100])
        #expect(result.first.runningTotals == [0, 30, 30])
    }

    @Test func monthsAreCutToTheElapsedDaysWithinTheirLength() throws {
        let shorter = try comparison(.month, day(2026, 12, 1), day(2026, 11, 1), now: day(2026, 12, 31))
        #expect(shorter.first.range.end == midnight(2027, 1, 1))
        #expect(shorter.second.range.end == midnight(2026, 12, 1))

        let february = try comparison(.month, day(2026, 3, 1), day(2026, 2, 1), now: day(2026, 3, 31))
        #expect(february.second.range.end == midnight(2026, 3, 1))

        let early = try comparison(.month, day(2026, 3, 1), day(2026, 2, 1), now: day(2026, 3, 5))
        #expect(early.second.range.end == midnight(2026, 2, 6))
    }

    @Test func yearsAreCutByMonthAndDay() throws {
        let leap = try comparison(.year, day(2028, 1, 1), day(2027, 1, 1), now: day(2028, 3, 1))
        #expect(leap.first.range.end == midnight(2028, 3, 2))
        #expect(leap.second.range.end == midnight(2027, 3, 2))

        let leapDay = try comparison(.year, day(2028, 1, 1), day(2027, 1, 1), now: day(2028, 2, 29))
        #expect(leapDay.second.range.end == midnight(2027, 3, 1))
    }

    @Test func wholePeriodsCountWhenSameDaysIsOffOrNeitherIsRunning() throws {
        add(10, on: day(2026, 11, 28))

        let off = try comparison(.month, day(2026, 12, 1), day(2026, 11, 1), now: day(2026, 12, 5), sameDaysOnly: false)
        #expect(off.second.total == 10)

        let ended = try comparison(.month, day(2026, 11, 1), day(2026, 10, 1), now: day(2026, 12, 5))
        #expect(!ended.hasRunningPeriod)
        #expect(ended.first.total == 10)
    }

    @Test func monthsAgreeWithTheHero() throws {
        add(100, on: day(2026, 11, 10))
        add(900, on: day(2026, 11, 28))
        add(150, on: day(2026, 12, 5))

        let result = try comparison(.month, day(2026, 12, 1), day(2026, 11, 1), now: day(2026, 12, 26))
        let month = MonthComparison(month: day(2026, 12, 1), now: day(2026, 12, 26), calendar: calendar)

        #expect(result.first.range == month.window)
        #expect(result.second.range == month.previousWindow)
    }

    @Test(arguments: CompareGrouping.allCases)
    func rowsAddUpToTheTotals(grouping: CompareGrouping) throws {
        let food = category("Food")
        let coffee = category("Coffee", parent: food)
        let travel = category("Travel")
        add(4, on: day(2026, 12, 2), to: coffee, by: .cash)
        add(6, on: day(2026, 12, 3), to: food)
        add(20, on: day(2026, 12, 4), to: travel, by: .debit)
        add(7, on: day(2026, 12, 5))
        add(50, on: day(2026, 11, 2), to: coffee)
        add(9, on: day(2026, 11, 3), by: .mobile)

        let result = try comparison(.month, day(2026, 12, 1), day(2026, 11, 1), now: day(2026, 12, 20))
        let rows = result.rows(by: grouping)

        #expect(rows.reduce(0) { $0 + $1.first } == result.first.total)
        #expect(rows.reduce(0) { $0 + $1.second } == result.second.total)
        for row in rows {
            let listed = result.filter(for: row).apply(to: result.first.expenses + result.second.expenses)
            #expect(listed.reduce(0) { $0 + $1.amount } == (row.firstCount > 0 ? row.first : row.second))
        }
    }

    @Test func subcategoryRowsAreNamedAndSortedByDifference() throws {
        let food = category("Food")
        let coffee = category("Coffee", parent: food)
        add(4, on: day(2026, 12, 2), to: coffee)
        add(6, on: day(2026, 12, 3), to: food)
        add(20, on: day(2026, 12, 4), to: category("Travel"))
        add(50, on: day(2026, 11, 2), to: coffee)

        let result = try comparison(.month, day(2026, 12, 1), day(2026, 11, 1), now: day(2026, 12, 20))

        #expect(result.rows(by: .subcategory).map(\.name) == ["Food › Coffee", "Travel", "Food › No subcategory"])
    }

    @Test func pickingTheOtherSidesPeriodSwapsThem() {
        var selection = CompareSelection(month: day(2026, 12, 1), now: day(2026, 12, 20), calendar: calendar)
        let december = midnight(2026, 12, 1)
        let november = midnight(2026, 11, 1)

        selection.chooseFirst(november)
        #expect(selection.first == november)
        #expect(selection.second == december)

        selection.chooseSecond(november)
        #expect(selection.first == december)
        #expect(selection.second == november)
    }

    @Test func changingTheUnitKeepsTheFirstPeriodsPlace() {
        var current = CompareSelection(month: day(2026, 12, 1), now: day(2026, 12, 20), calendar: calendar)
        current.changeUnit(to: .week)
        #expect(current.first == midnight(2026, 12, 14))
        #expect(current.second == midnight(2026, 12, 7))

        var past = CompareSelection(month: day(2025, 6, 1), now: day(2026, 12, 20), calendar: calendar)
        past.changeUnit(to: .year)
        #expect(past.first == midnight(2025, 1, 1))
        #expect(past.second == midnight(2024, 1, 1))
    }

    @Test func periodListRunsFromTheFirstExpenseAndCapsWeeks() {
        var selection = CompareSelection(month: day(2026, 12, 1), now: day(2026, 12, 20), calendar: calendar)
        #expect(selection.periods(firstExpense: nil, selected: selection.first)
                == [midnight(2026, 12, 1), midnight(2026, 11, 1)])
        #expect(selection.periods(firstExpense: day(2026, 9, 30), selected: selection.first).count == 4)

        selection.changeUnit(to: .week)
        #expect(selection.periods(firstExpense: day(2020, 1, 1), selected: selection.first).count == CompareSelection.weekLimit)
    }

    @Test func noPercentAgainstAZeroTotal() throws {
        let empty = try comparison(.month, day(2026, 12, 1), day(2026, 11, 1), now: day(2026, 12, 20))
        #expect(empty.differenceSentence(currency: "USD") == "No expenses in either period")

        add(10, on: day(2026, 12, 2))
        let result = try comparison(.month, day(2026, 12, 1), day(2026, 11, 1), now: day(2026, 12, 20))
        #expect(result.differenceSentence(currency: "USD") == "You spent \(Decimal(10).formattedCurrency("USD")) more")
    }

    @Test func paceSubtitleFollowsTheInputs() throws {
        add(30, on: day(2026, 12, 2))
        let now = day(2026, 12, 20)
        func subtitle(_ first: Date, _ second: Date, hidden: Bool = false) throws -> String {
            try comparison(.month, first, second, now: now).paceSubtitle(currency: "USD", hidden: hidden)
        }
        let december = day(2026, 12, 1)
        let november = day(2026, 11, 1)
        let nothing = try comparison(.month, december, november, now: now)

        #expect(try subtitle(december, november) == "Nothing in \(nothing.name(of: nothing.second)) to compare with")

        add(10, on: day(2026, 11, 2))
        add(50, on: day(2026, 10, 2))
        let name = nothing.name(of: nothing.second)
        let twenty = Decimal(20).formattedCurrency("USD")
        #expect(try subtitle(december, november) == "\(twenty) more than \(name) by day 20")
        #expect(try subtitle(december, november, hidden: true) == "\(Decimal.hiddenAmount) more than \(name) by day 20")

        let ended = try comparison(.month, november, day(2026, 10, 1), now: now)
        #expect(ended.paceSubtitle(currency: "USD", hidden: false)
                == "\(Decimal(40).formattedCurrency("USD")) less than \(ended.name(of: ended.second))")

        add(20, on: day(2026, 11, 3))
        #expect(try subtitle(december, november) == "Same as \(name) by day 20")
    }
}
