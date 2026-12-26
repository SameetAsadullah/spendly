import SwiftUI

/// The total of the list. It stays above the tab bar while the list scrolls.
struct ExpenseTotalBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(AppSettings.hidesHeroAmountsKey) private var hidesAmounts = false
    let title: String
    let total: Decimal
    let currency: String
    /// The same details from long to short. The first one that fits shows.
    let details: [String]

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))

        HStack(spacing: 4) {
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    ViewThatFits(in: .horizontal) {
                        ForEach(details, id: \.self) { Text($0).lineLimit(1) }
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(total.formattedCurrency(currency, hidden: hidesAmounts))
                    .font(.barTotalAmount)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
                    .accessibilityLabel(hidesAmounts ? "Amount hidden" : total.formattedCurrency(currency))
            }
            .accessibilityElement(children: .combine)

            Button {
                withAnimation(.snappy) { hidesAmounts.toggle() }
            } label: {
                Image(systemName: hidesAmounts ? "eye.slash" : "eye")
                    .font(.subheadline.weight(.medium))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(hidesAmounts ? "Show amounts" : "Hide amounts")
        }
        .foregroundStyle(.white)
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .background(Theme.totalBar, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}
