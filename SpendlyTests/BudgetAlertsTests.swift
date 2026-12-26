import Foundation
import SwiftData
import Testing
@testable import Spendly

struct BudgetAlertsTests {
    private func groceries(_ spent: Decimal) -> [BudgetAlerts.Budget] {
        [BudgetAlerts.Budget(key: "g", name: "Groceries", spent: spent, limit: 100)]
    }

    /// The messages of each step, carrying what was sent from one to the next.
    private func run(_ steps: [Decimal]) -> [[String]] {
        var sent: BudgetAlerts.Sent?
        return steps.map { spent in
            let result = BudgetAlerts.evaluate(groceries(spent), month: "2027-1", sent: sent)
            sent = result.sent
            return result.alerts.map(\.message)
        }
    }

    @Test func alertsOnceAt80AndOnceAt100() {
        #expect(run([79.99, Decimal(string: "82.5")!, 90, 100, 120]) == [
            [], ["Groceries is at 82% of its budget"], [], ["Groceries has used all of its budget"], [],
        ])
    }

    @Test func jumpingPast100SendsOnlyThat() {
        #expect(run([120, 90, 101]) == [["Groceries is over its budget"], [], ["Groceries is over its budget"]])
    }

    @Test func aLevelIsForgottenWhenSpendingFallsBelowIt() {
        #expect(run([80, 10, 80]) == [["Groceries is at 80% of its budget"], [], ["Groceries is at 80% of its budget"]])
    }

    @Test func aNewMonthStartsOver() {
        let january = BudgetAlerts.evaluate(groceries(85), month: "2027-1", sent: nil)
        let february = BudgetAlerts.evaluate(groceries(85), month: "2027-2", sent: january.sent)
        #expect(february.alerts.count == 1)
        #expect(february.sent == BudgetAlerts.Sent(month: "2027-2", levels: ["g": 80]))
    }

    @Test func theMonthlyBudgetHasItsOwnWords() {
        let budget = BudgetAlerts.Budget(key: "month", name: nil, spent: 82, limit: 100)
        #expect(BudgetAlerts.evaluate([budget], month: "2027-1", sent: nil).alerts.map(\.message)
            == ["Your monthly budget is at 82%"])
    }

    @MainActor
    @Test func switchingOnRecordsTheLevelsAndCountsSubcategories() throws {
        let container = try ModelContainer.spendly(inMemory: true)
        let context = container.mainContext
        let name = "BudgetAlertsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defaults.set(1000.0, forKey: AppSettings.monthlyBudgetKey)
        let food = ExpenseCategory(name: "Food", iconName: "fork.knife", colorHex: "#000000", monthlyBudget: 100)
        let coffee = ExpenseCategory(name: "Coffee", iconName: "cup.and.saucer.fill", colorHex: "#000000", monthlyBudget: 50)
        context.insert(food)
        context.insert(coffee)
        coffee.parent = food
        try ExpenseDraft(title: "Latte", amount: 45, date: .now, category: coffee, paymentMethod: .cash).save(in: context)
        try ExpenseDraft(title: "Lunch", amount: 40, date: .now, category: food, paymentMethod: .cash).save(in: context)

        let first = BudgetAlerts.record(in: context, defaults: defaults)
        #expect(first.map(\.message).sorted() == ["Food is at 85% of its budget", "Food › Coffee is at 90% of its budget"])
        #expect(BudgetAlerts.record(in: context, defaults: defaults).isEmpty)
    }
}
