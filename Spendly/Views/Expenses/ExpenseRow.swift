import SwiftUI

struct ExpenseRow: View {
    enum Style {
        /// With the payment method, and "Yesterday" or the date under the amount.
        case detailed
        /// For the expense list: one line of details, without the payment method.
        case compact
    }

    let expense: Expense
    let currency: String
    var style = Style.detailed
    /// False when the list shows the date beside the row.
    var showsDay = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.hidesAmounts) private var hidesAmounts

    // Color.secondary, not .secondary: inside a button in a List, .secondary is a shade of the tint.
    private let detailColor = Color.secondary

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let isCompact = style == .compact

        HStack(alignment: isLarge ? .top : .center, spacing: isCompact ? 10 : 12) {
            CategoryIcon(category: expense.category, size: isCompact ? 36 : 42)

            VStack(alignment: .leading, spacing: isCompact ? 1 : 3) {
                Text(expense.displayTitle)
                    .font(isCompact ? .callout.weight(.medium) : .body.weight(.medium))
                    .foregroundStyle(Color.primary)
                    .lineLimit(isLarge ? 3 : 1)

                HStack(spacing: 4) {
                    Text(expense.category?.path ?? "Uncategorized")
                    if !isCompact {
                        Image(systemName: expense.paymentMethod.icon)
                            .accessibilityLabel(expense.paymentMethod.title)
                    }
                    if expense.recurrence != .never {
                        Image(systemName: "repeat")
                            .accessibilityLabel("Repeats \(expense.recurrence.title.lowercased())")
                    }
                    if isCompact, !isLarge, !expense.tags.isEmpty {
                        tagText.layoutPriority(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(detailColor)
                .lineLimit(isLarge ? 2 : 1)

                if !expense.tags.isEmpty, !isCompact || isLarge {
                    tagText
                        .font(.caption2)
                        .lineLimit(isLarge ? 2 : 1)
                }

                if isLarge {
                    amountAndDate(alignment: .leading)
                        .padding(.top, 3)
                }
            }

            if !isLarge {
                Spacer(minLength: 8)
                amountAndDate(alignment: .trailing)
                    .layoutPriority(1)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The compact row has room for one tag beside the category, so more tags become a count.
    private var tagText: some View {
        let tags = expense.tags.map { "#\($0)" }
        let isShort = style == .compact && !dynamicTypeSize.isAccessibilitySize && tags.count > 1
        return Text(isShort ? "\(tags[0]) +\(tags.count - 1)" : tags.joined(separator: " "))
            .fontWeight(.medium)
            .foregroundStyle(.tint)
            .accessibilityLabel(tags.joined(separator: ", "))
    }

    private func amountAndDate(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(expense.amount.formattedCurrency(currency, hidden: hidesAmounts))
                .font(style == .compact ? .callout.weight(.semibold) : .body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .accessibilityLabel(hidesAmounts ? "Amount hidden" : expense.amount.formattedCurrency(currency))
            if showsDay {
                Text(dateText)
                    .font(.caption)
                    .foregroundStyle(detailColor)
            }
        }
    }

    private var dateText: String {
        let calendar = Calendar.current
        let date = expense.date
        if calendar.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        if calendar.isDateInYesterday(date) {
            return "Yesterday"
        }
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}
