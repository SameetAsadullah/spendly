import SwiftUI

/// Open loan totals on the Overview, with the most overdue loan if there is one.
struct LoansOverviewCard: View {
    @Environment(\.selectTab) private var selectTab
    @Environment(\.hidesAmounts) private var hidesAmounts
    let openLoans: [Loan]
    let currency: String

    private func total(_ direction: LoanDirection) -> Decimal {
        openLoans.filter { $0.direction == direction }.reduce(0) { $0 + $1.remaining }
    }

    private var mostOverdue: Loan? {
        openLoans
            .filter { $0.isOverdue() }
            .min { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private func subtitle(_ direction: LoanDirection) -> String {
        let group = openLoans.filter { $0.direction == direction }
        if group.isEmpty { return "Nothing open" }
        let overdue = group.filter { $0.isOverdue() }.count
        if overdue > 0 { return "\(overdue) overdue" }
        if let next = group.compactMap(\.dueDate).min() {
            return "Next due \(next.formatted(.dateTime.month(.abbreviated).day()))"
        }
        return "No due dates"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Loans", subtitle: "\(openLoans.count) open") {
                Button("See all") { selectTab(.loans) }
            }
            HStack(alignment: .top, spacing: 12) {
                side(.borrowed)
                Divider()
                side(.lent)
            }
            .fixedSize(horizontal: false, vertical: true)
            if let loan = mostOverdue, let days = loan.daysUntilDue() {
                Button {
                    selectTab(.loans)
                } label: {
                    HStack(spacing: 10) {
                        PersonAvatar(name: loan.displayPerson, size: 30)
                        Text(overdueText(loan, days: -days))
                            .font(.footnote)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func side(_ direction: LoanDirection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(direction.sectionTitle, systemImage: direction.icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(direction.tint)
            Text(total(direction).formattedCurrency(currency, hidden: hidesAmounts))
                .font(.tileAmount)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(subtitle(direction))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func overdueText(_ loan: Loan, days: Int) -> AttributedString {
        let dayText = "\(days) \(days == 1 ? "day" : "days")"
        let amount = loan.remaining.formattedCurrency(currency, hidden: hidesAmounts)
        var name = AttributedString(loan.displayPerson)
        name.font = .footnote.weight(.semibold)
        switch loan.direction {
        case .lent:
            return name + AttributedString(" is \(dayText) late paying back \(amount)")
        case .borrowed:
            return AttributedString("You are \(dayText) late paying ") + name + AttributedString(" back \(amount)")
        }
    }
}
