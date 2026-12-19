import SwiftUI

extension LoanDirection {
    var tint: Color {
        switch self {
        case .borrowed: .red
        case .lent: .green
        }
    }
}

/// The person's initial on a colour picked from their name, so it stays the same between launches.
struct PersonAvatar: View {
    let name: String
    var size: CGFloat = 42

    private var color: Color {
        let palette = CategoryPalette.colors
        let seed = name.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return Color(hex: palette[seed % palette.count])
    }

    private var initial: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        Text(initial)
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: Circle())
            .accessibilityHidden(true)
    }
}

struct LoanDueLabel: View {
    let loan: Loan
    var showsFullDate = false

    var body: some View {
        if let settledAt = loan.settledAt {
            Label("Settled \(settledAt.formatted(.dateTime.month(.abbreviated).day()))", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        } else if let dueDate = loan.dueDate, let days = loan.daysUntilDue() {
            let date = showsFullDate
                ? dueDate.formatted(date: .abbreviated, time: .omitted)
                : dueDate.formatted(.dateTime.month(.abbreviated).day())
            if days < 0 {
                Label("Overdue by \(-days) \(-days == 1 ? "day" : "days")", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .fontWeight(.semibold)
            } else if days <= 3 {
                Label("Due \(date) · \(Self.relative(days))", systemImage: "clock")
                    .foregroundStyle(.orange)
                    .fontWeight(.semibold)
            } else {
                Label("Due \(date) · \(Self.relative(days))", systemImage: "clock")
                    .foregroundStyle(.secondary)
            }
        } else {
            Label("No due date", systemImage: "clock")
                .foregroundStyle(.secondary)
        }
    }

    static func relative(_ days: Int) -> String {
        switch days {
        case 0: "today"
        case 1: "tomorrow"
        default: "in \(days) days"
        }
    }
}

struct LoanRow: View {
    let loan: Loan
    let currency: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PersonAvatar(name: loan.displayPerson)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(loan.displayPerson)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text((loan.isSettled ? loan.amount : loan.remaining).formattedCurrency(currency))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(loan.purpose.isEmpty ? loan.direction.sectionTitle : loan.purpose)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if !loan.isSettled {
                        Text(loan.paid > 0 ? "of \(loan.amount.formattedCurrency(currency))" : "not paid yet")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                LoanDueLabel(loan: loan)
                    .font(.caption)
                    .labelStyle(.titleAndIcon)
                if !loan.isSettled, loan.paid > 0 {
                    BudgetBar(progress: loan.progress, tint: loan.direction.tint, height: 6)
                        .padding(.top, 5)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
