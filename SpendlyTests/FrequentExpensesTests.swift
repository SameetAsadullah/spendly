import Foundation
import Testing
@testable import Spendly

struct FrequentExpensesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func expense(_ title: String, daysAgo: Int, amount: Decimal = 1) -> Expense {
        Expense(title: title, amount: amount, date: now.addingTimeInterval(-Double(daysAgo) * 86_400))
    }

    private func titles(_ expenses: [Expense]) -> [String] {
        FrequentExpenses.list(from: expenses, now: now).map(\.title)
    }

    @Test func ordersByCountThenByMostRecent() {
        let expenses = [
            expense("Lunch", daysAgo: 1), expense("Lunch", daysAgo: 2),
            expense("Taxi", daysAgo: 3), expense("Taxi", daysAgo: 4),
            expense("Coffee", daysAgo: 30), expense("Coffee", daysAgo: 31), expense("coffee ", daysAgo: 32),
        ]
        #expect(titles(expenses) == ["Coffee", "Lunch", "Taxi"])
    }

    @Test func takesTheMostRecentExpenseOfATitle() {
        let expenses = [expense("Coffee", daysAgo: 9, amount: 3), expense("Coffee", daysAgo: 1, amount: 5)]
        #expect(FrequentExpenses.list(from: expenses, now: now).map(\.amount) == [5])
    }

    @Test func leavesOutRareOldFutureAndUntitledExpenses() {
        let expenses = [
            expense("Once", daysAgo: 1),
            expense("Old", daysAgo: 1), expense("Old", daysAgo: 91),
            expense("Later", daysAgo: -1), expense("Later", daysAgo: -2),
            expense("", daysAgo: 1), expense("", daysAgo: 2),
        ]
        #expect(titles(expenses).isEmpty)
    }

    @Test func showsAtMostSix() {
        let expenses = (1...8).flatMap { [expense("Item \($0)", daysAgo: $0), expense("Item \($0)", daysAgo: $0 + 10)] }
        #expect(titles(expenses) == (1...6).map { "Item \($0)" })
    }
}
