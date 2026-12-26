import SwiftUI

/// A category's budget bar with the line under it.
struct CategoryBudgetBar: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    let spent: Decimal
    let budget: Decimal
    let tint: Color
    let currency: String

    private var progress: Double { (spent / budget).doubleValue }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            BudgetBar(progress: progress, tint: tint, height: 6)
            Text(Self.text(spent: spent, budget: budget, currency: currency, hidden: hidesAmounts))
                .font(progress > 1 ? .caption.weight(.semibold) : .caption)
                .foregroundStyle(progress > 1 ? Color.red : .secondary)
        }
    }

    /// "62% of $120" or "$20.00 over $120".
    static func text(spent: Decimal, budget: Decimal, currency: String, hidden: Bool) -> String {
        let limit = budget.formattedCurrency(currency, fractionDigits: 0, hidden: hidden)
        if spent > budget {
            return "\((spent - budget).formattedCurrency(currency, hidden: hidden)) over \(limit)"
        }
        return "\((spent / budget).doubleValue.formatted(.percent.precision(.fractionLength(0)))) of \(limit)"
    }
}
