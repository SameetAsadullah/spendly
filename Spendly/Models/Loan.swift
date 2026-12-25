import Foundation
import SwiftData

/// Money borrowed from or lent to one person. Loans stay apart from expenses and the budget.
@Model
final class Loan {
    var person: String = ""
    var purpose: String = ""
    var amount: Decimal = 0
    var directionRaw: String = "borrowed"
    var date: Date = Date.now
    var dueDate: Date?
    var reminderRaw: String = "none"
    var notes: String = ""
    /// Set when the loan is paid back in full or marked as settled.
    var settledAt: Date?
    /// Identifies the loan's reminder notification.
    var reminderID: String = UUID().uuidString
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \LoanPayment.loan)
    var payments: [LoanPayment]? = []

    init(
        person: String = "",
        purpose: String = "",
        amount: Decimal = 0,
        direction: LoanDirection = .borrowed,
        date: Date = .now,
        dueDate: Date? = nil,
        reminder: LoanReminder = .none,
        notes: String = ""
    ) {
        self.person = person
        self.purpose = purpose
        self.amount = amount
        self.directionRaw = direction.rawValue
        self.date = date
        self.dueDate = dueDate
        self.reminderRaw = reminder.rawValue
        self.notes = notes
        self.reminderID = UUID().uuidString
        self.createdAt = .now
    }
}

@Model
final class LoanPayment {
    var amount: Decimal = 0
    var date: Date = Date.now
    var paymentMethodRaw: String = "cash"
    var notes: String = ""
    var createdAt: Date = Date.now
    var loan: Loan?

    init(amount: Decimal = 0, date: Date = .now, paymentMethod: PaymentMethod = .cash, notes: String = "") {
        self.amount = amount
        self.date = date
        self.paymentMethodRaw = paymentMethod.rawValue
        self.notes = notes
        self.createdAt = .now
    }
}

enum LoanDirection: String, CaseIterable, Identifiable {
    /// The user owes the person.
    case borrowed
    /// The person owes the user.
    case lent

    var id: String { rawValue }

    var pickerTitle: String {
        switch self {
        case .borrowed: "I borrowed"
        case .lent: "I lent"
        }
    }

    var sectionTitle: String {
        switch self {
        case .borrowed: "You owe"
        case .lent: "Owed to you"
        }
    }

    var icon: String {
        switch self {
        case .borrowed: "arrow.up.right"
        case .lent: "arrow.down.left"
        }
    }
}

enum LoanReminder: String, CaseIterable, Identifiable {
    case none
    case onDueDate
    case dayBefore
    case threeDaysBefore
    case weekBefore

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        case .onDueDate: "On the due date"
        case .dayBefore: "1 day before"
        case .threeDaysBefore: "3 days before"
        case .weekBefore: "1 week before"
        }
    }

    var daysBefore: Int? {
        switch self {
        case .none: nil
        case .onDueDate: 0
        case .dayBefore: 1
        case .threeDaysBefore: 3
        case .weekBefore: 7
        }
    }
}

extension Loan {
    var direction: LoanDirection {
        get { LoanDirection(rawValue: directionRaw) ?? .borrowed }
        set { directionRaw = newValue.rawValue }
    }

    var reminder: LoanReminder {
        get { LoanReminder(rawValue: reminderRaw) ?? .none }
        set { reminderRaw = newValue.rawValue }
    }

    var paid: Decimal { (payments ?? []).reduce(0) { $0 + $1.amount } }

    var remaining: Decimal { max(amount - paid, 0) }

    var isSettled: Bool { settledAt != nil }

    var progress: Double {
        guard amount > 0 else { return 0 }
        return min(paid.doubleValue / amount.doubleValue, 1)
    }

    var sortedPayments: [LoanPayment] {
        (payments ?? []).sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    var displayPerson: String {
        let trimmed = person.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Someone" : trimmed
    }

    /// Whole days from today to the due date; negative when it has passed.
    func daysUntilDue(now: Date = .now, calendar: Calendar = .current) -> Int? {
        guard let dueDate else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: dueDate)).day
    }

    func isOverdue(now: Date = .now) -> Bool {
        guard !isSettled, let days = daysUntilDue(now: now) else { return false }
        return days < 0
    }

    func matches(_ query: String) -> Bool {
        [person, purpose, notes].contains { $0.localizedCaseInsensitiveContains(query) }
    }

    /// Adds a payment and settles the loan when nothing is left.
    func record(_ payment: LoanPayment, in context: ModelContext) {
        context.insert(payment)
        payment.loan = self
        if remaining <= 0, settledAt == nil {
            settledAt = payment.date
        }
    }

    /// Sets the amount and keeps the settled state true to it. A loan that was marked as settled
    /// with money left stays settled unless the amount goes up.
    func changeAmount(to newAmount: Decimal, now: Date = .now) {
        let isRaised = newAmount > amount
        amount = newAmount
        if remaining <= 0 {
            settledAt = settledAt ?? now
        } else if isRaised {
            settledAt = nil
        }
    }

    /// Removes a payment. A settled loan reopens when money is left after that.
    func remove(_ payment: LoanPayment, in context: ModelContext) {
        payments?.removeAll { $0 == payment }
        context.delete(payment)
        if remaining > 0 {
            settledAt = nil
        }
    }
}

extension LoanPayment {
    var paymentMethod: PaymentMethod {
        get { PaymentMethod(rawValue: paymentMethodRaw) ?? .other }
        set { paymentMethodRaw = newValue.rawValue }
    }
}
