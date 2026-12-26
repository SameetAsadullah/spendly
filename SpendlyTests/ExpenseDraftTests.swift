import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct ExpenseDraftTests {
    let container: ModelContainer
    let context: ModelContext
    let coffee: ExpenseCategory
    let defaults: UserDefaults

    init() throws {
        container = try ModelContainer.spendly(inMemory: true)
        context = container.mainContext
        coffee = ExpenseCategory(name: "Coffee", iconName: "cup.and.saucer.fill", colorHex: "#000000")
        context.insert(coffee)
        try context.save()
        let name = "ExpenseDraftTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
    }

    private func expenses() throws -> [Expense] {
        try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date)]))
    }

    @Test func savesANewExpenseAndEditsItInPlace() throws {
        var draft = ExpenseDraft(title: "  Latte ", amount: 4, date: .now, category: coffee,
                                 paymentMethod: .cash, notes: " hot ")
        let expense = try draft.save(in: context)
        #expect(expense.title == "Latte")
        #expect(expense.notes == "hot")
        #expect(expense.category === coffee)
        #expect(expense.paymentMethod == .cash)

        draft.amount = 5
        try draft.save(into: expense, in: context)
        #expect(try expenses().map(\.amount) == [5])
    }

    @Test func addsTheRepeatsThatAreDue() throws {
        let date = try #require(Calendar.current.date(byAdding: .day, value: -2, to: .now))
        try ExpenseDraft(title: "Paper", amount: 1, date: date, category: nil,
                         paymentMethod: .cash, recurrence: .daily).save(in: context)

        #expect(try expenses().map(\.recurrence) == [.never, .never, .daily])
    }

    @Test func quickExpenseTakesCategoryAndPaymentFromHistory() throws {
        try ExpenseDraft(title: "Coffee", amount: 3, date: .now.addingTimeInterval(-60), category: coffee,
                         paymentMethod: .debit).save(in: context)

        let draft = try ExpenseDraft.quick(amount: 4, title: "coffee", category: nil, in: context, defaults: defaults)
        #expect(draft.category === coffee)
        #expect(draft.paymentMethod == .debit)

        PaymentDefault.remember(.mobile, in: defaults)
        let other = try ExpenseDraft.quick(amount: 4, title: "Taxi", category: nil, in: context, defaults: defaults)
        #expect(other.category == nil)
        #expect(other.paymentMethod == .mobile)
    }

    @Test func shortcutCategoryIDSurvivesReopeningTheStore() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(atPath: url.path + suffix)
            }
        }
        let first: String = try {
            let store = try ModelContainer.spendly(url: url)
            let category = ExpenseCategory(name: "Food", iconName: "fork.knife", colorHex: "#000000")
            store.mainContext.insert(category)
            try store.mainContext.save()
            return category.shortcutID
        }()

        let reopened = try ModelContainer.spendly(url: url)
        #expect(try ExpenseCategory.inMenuOrder(in: reopened.mainContext).map(\.shortcutID) == [first])
    }

    @Test func aFailedSaveThrowsAndLeavesNothingBehind() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(atPath: url.path + suffix)
            }
        }
        do {
            let writable = try ModelContainer.spendly(url: url)
            try writable.mainContext.save()
        }
        let readOnly = try ModelContainer(
            for: Schema(versionedSchema: SpendlySchemaV3.self),
            configurations: ModelConfiguration(url: url, allowsSave: false)
        )
        let draft = ExpenseDraft(title: "Latte", amount: 4, date: .now, category: nil, paymentMethod: .cash)

        #expect(throws: (any Error).self) { try draft.save(in: readOnly.mainContext) }
        #expect(!readOnly.mainContext.hasChanges)
    }
}
