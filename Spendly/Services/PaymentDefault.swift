import Foundation

/// The payment method a new expense starts with.
enum PaymentDefault {
    static func method(for expenses: [Expense], defaults: UserDefaults) -> PaymentMethod {
        if let saved = defaults.string(forKey: AppSettings.lastPaymentMethodKey).flatMap(PaymentMethod.init(rawValue:)) {
            return saved
        }
        return expenses.max { $0.date < $1.date }?.paymentMethod ?? .card
    }

    static func remember(_ method: PaymentMethod, in defaults: UserDefaults) {
        defaults.set(method.rawValue, forKey: AppSettings.lastPaymentMethodKey)
    }
}
