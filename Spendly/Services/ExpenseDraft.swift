import Foundation
import SwiftData

/// What an expense is saved with. The editor and the Log Expense shortcut both save through this.
struct ExpenseDraft {
    var title: String
    var amount: Decimal
    var date: Date
    var category: ExpenseCategory?
    var paymentMethod: PaymentMethod
    var recurrence: Recurrence = .never
    var tags: [String] = []
    var notes = ""

    /// Writes the draft into `existing`, or into a new expense, saves, and adds the repeats that are due.
    @discardableResult
    func save(into existing: Expense? = nil, in context: ModelContext) throws -> Expense {
        let target: Expense
        if let existing {
            target = existing
        } else {
            target = Expense()
            context.insert(target)
        }
        // Before the date changes: the result depends on the stored one.
        target.recurrenceRaw = target.recurrenceRaw(on: date, repeating: recurrence)
        target.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        target.amount = amount
        target.date = date
        target.category = category
        target.paymentMethod = paymentMethod
        target.tags = tags
        target.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        try context.saveOrRollBack()
        RecurringExpenseProcessor.process(in: context)
        return target
    }

    /// An expense from an amount and a title: the category comes from earlier expenses when none is given.
    static func quick(amount: Decimal, title: String, category: ExpenseCategory?, date: Date = .now,
                      in context: ModelContext, defaults: UserDefaults = .standard) throws -> ExpenseDraft {
        let expenses = try context.fetch(FetchDescriptor<Expense>())
        return ExpenseDraft(
            title: title,
            amount: amount,
            date: date,
            category: category ?? TitleIndex(expenses).match(title)?.category,
            paymentMethod: PaymentDefault.method(for: expenses, defaults: defaults)
        )
    }
}
