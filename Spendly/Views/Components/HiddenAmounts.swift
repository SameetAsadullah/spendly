import SwiftUI

private struct HidesAmountsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Masks money amounts. The Overview and the expense lists set it, from the same setting.
    var hidesAmounts: Bool {
        get { self[HidesAmountsKey.self] }
        set { self[HidesAmountsKey.self] = newValue }
    }
}

extension Decimal {
    static let hiddenAmount = "••••••"

    func formattedCurrency(_ code: String, fractionDigits: Int? = nil, hidden: Bool) -> String {
        hidden ? Self.hiddenAmount : formattedCurrency(code, fractionDigits: fractionDigits)
    }
}
