import Foundation
import SwiftData

@Model
final class Expense {
    var title: String = ""
    var amount: Decimal = 0
    var date: Date = Date.now
    var notes: String = ""
    // Enums are stored as raw strings so they stay safe in predicates and migrations.
    var paymentMethodRaw: String = "card"
    var tags: [String] = []
    var recurrenceRaw: String = "never"
    var createdAt: Date = Date.now
    var category: ExpenseCategory?

    init(
        title: String = "",
        amount: Decimal = 0,
        date: Date = .now,
        notes: String = "",
        paymentMethod: PaymentMethod = .card,
        tags: [String] = [],
        recurrence: Recurrence = .never
    ) {
        self.title = title
        self.amount = amount
        self.date = date
        self.notes = notes
        self.paymentMethodRaw = paymentMethod.rawValue
        self.tags = tags
        self.recurrenceRaw = recurrence.rawValue
        self.createdAt = .now
    }
}

extension Expense {
    var paymentMethod: PaymentMethod {
        get { PaymentMethod(rawValue: paymentMethodRaw) ?? .other }
        set { paymentMethodRaw = newValue.rawValue }
    }

    var recurrenceRule: RecurrenceRule { RecurrenceRule(rawValue: recurrenceRaw) }

    /// Setting this forgets the intended day of the month.
    var recurrence: Recurrence {
        get { recurrenceRule.recurrence }
        set { recurrenceRaw = newValue.rawValue }
    }

    /// The `recurrenceRaw` to store when the user saves this date and repeat. The intended day changes
    /// only with the day or the repeat, so another edit to a Feb 28 occurrence keeps day 31.
    func recurrenceRaw(on date: Date, repeating recurrence: Recurrence, calendar: Calendar = .current) -> String {
        if recurrence == self.recurrence, calendar.isDate(date, inSameDayAs: self.date) {
            return recurrenceRaw
        }
        return RecurrenceRule(recurrence, startingOn: date, calendar: calendar).rawValue
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? (category?.name ?? "Expense") : trimmed
    }

    func matches(_ query: String) -> Bool {
        let fields = [
            title,
            notes,
            category?.path ?? "Uncategorized",
            tags.joined(separator: " "),
            paymentMethod.title,
            AmountParser.string(from: amount),
        ]
        return fields.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    /// Returns an unsaved copy. Set relationships only after inserting it into a context.
    func makeCopy(on date: Date) -> Expense {
        Expense(
            title: title,
            amount: amount,
            date: date,
            notes: notes,
            paymentMethod: paymentMethod,
            tags: tags
        )
    }
}
