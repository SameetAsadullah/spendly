import SwiftUI

/// The repeats that will still be added this month.
struct UpcomingCard: View {
    @Environment(\.hidesAmounts) private var hidesAmounts
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let repeats: [UpcomingRepeat]
    let currency: String
    let onSelect: (Expense) -> Void

    private static let rowLimit = 3

    private var total: Decimal { repeats.reduce(0) { $0 + $1.expense.amount } }

    private var subtitle: String {
        let lastDay = Calendar.current.monthInterval(for: .now).end.addingTimeInterval(-1)
        let count = "\(repeats.count) \(repeats.count == 1 ? "repeat" : "repeats")"
        return "\(count) before \(lastDay.formatted(.dateTime.month(.abbreviated).day()))"
    }

    var body: some View {
        // Large text has no room for amounts beside the titles.
        let stacks = dynamicTypeSize.isAccessibilitySize
        let totalText = Text(total.formattedCurrency(currency, hidden: hidesAmounts))

        VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: "Still to come", subtitle: subtitle) {
                if !stacks {
                    totalText.font(.headline).monospacedDigit()
                }
            }
            if stacks {
                totalText.font(.headline).monospacedDigit()
            }
            ForEach(repeats.prefix(Self.rowLimit)) { item in
                Button {
                    onSelect(item.expense)
                } label: {
                    row(item, stacks: stacks)
                }
                .buttonStyle(.plain)
            }
            if repeats.count > Self.rowLimit {
                Text("and \(repeats.count - Self.rowLimit) more")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func row(_ item: UpcomingRepeat, stacks: Bool) -> some View {
        let amount = Text(item.expense.amount.formattedCurrency(currency, hidden: hidesAmounts))
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()

        return HStack(spacing: 10) {
            CategoryIcon(category: item.expense.category, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.expense.displayTitle)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.leading)
                Text(item.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if stacks {
                    amount
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !stacks {
                amount
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
