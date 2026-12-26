import AppIntents
import Foundation
import SwiftData

/// What a shortcut asks the open app to do.
@MainActor
@Observable
final class ShortcutRequests {
    static let shared = ShortcutRequests()
    var wantsNewExpense = false
}

struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Expense"
    static let description = IntentDescription("Opens Spendly on a new expense.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRequests.shared.wantsNewExpense = true
        return .result()
    }
}

struct LogExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Expense"
    static let description = IntentDescription("Saves an expense without opening Spendly.")

    @Parameter(title: "Amount")
    var amount: Double

    @Parameter(title: "Title")
    var expenseTitle: String?

    @Parameter(title: "Category")
    var category: CategoryEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Log an expense of \(\.$amount)") {
            \.$expenseTitle
            \.$category
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount > 0, amount.isFinite else { throw LogExpenseError.amountNotPositive }
        let context = ModelContainer.app.mainContext
        let chosen = try category.flatMap { entity in
            try ExpenseCategory.inMenuOrder(in: context).first { $0.shortcutID == entity.id }
        }
        let expense = try ExpenseDraft.quick(amount: Decimal(roundTripping: amount), title: expenseTitle ?? "",
                                             category: chosen, in: context).save(in: context)
        await BudgetAlerts.check(in: context)

        let currency = UserDefaults.standard.string(forKey: AppSettings.currencyKey) ?? AppSettings.defaultCurrency
        let added = "Added \(expense.amount.formattedCurrency(currency))"
        let name = expense.title.isEmpty ? expense.category?.name : expense.title
        let message = name.map { "\(added) for \($0)." } ?? "\(added)."
        return .result(dialog: "\(message)")
    }
}

enum LogExpenseError: Error, CustomLocalizedStringResourceConvertible {
    case amountNotPositive

    var localizedStringResource: LocalizedStringResource {
        "The amount must be more than 0."
    }
}

struct SpendlyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpenseIntent(),
            phrases: ["Add an expense in \(.applicationName)"],
            shortTitle: "Add Expense",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: LogExpenseIntent(),
            phrases: ["Log an expense in \(.applicationName)"],
            shortTitle: "Log Expense",
            systemImageName: "square.and.pencil"
        )
    }
}
