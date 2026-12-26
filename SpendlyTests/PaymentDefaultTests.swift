import Foundation
import Testing
@testable import Spendly

struct PaymentDefaultTests {
    let defaults: UserDefaults

    init() {
        let name = "PaymentDefaultTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
    }

    private let expenses = [
        Expense(date: Date(timeIntervalSince1970: 200), paymentMethod: .cash),
        Expense(date: Date(timeIntervalSince1970: 100), paymentMethod: .debit),
    ]

    @Test func startsAsCreditCard() {
        #expect(PaymentDefault.method(for: [], defaults: defaults) == .card)
    }

    @Test func usesTheMostRecentlyDatedExpenseBeforeTheFirstSave() {
        #expect(PaymentDefault.method(for: expenses, defaults: defaults) == .cash)
    }

    @Test func theLastSavedMethodWins() {
        PaymentDefault.remember(.mobile, in: defaults)
        #expect(PaymentDefault.method(for: expenses, defaults: defaults) == .mobile)
    }
}
