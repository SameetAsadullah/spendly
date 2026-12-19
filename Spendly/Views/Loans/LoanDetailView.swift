import SwiftData
import SwiftUI

struct LoanDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.currencyKey) private var currency = AppSettings.defaultCurrency

    let loan: Loan

    @State private var editorRoute: LoanEditorRoute?
    @State private var showPayment = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                summary
            }

            Section("Details") {
                LabeledContent {
                    Text(loan.date.formatted(date: .abbreviated, time: .omitted))
                } label: {
                    Label(loan.direction == .borrowed ? "Borrowed on" : "Lent on", systemImage: "calendar")
                }
                LabeledContent {
                    Text(loan.dueDate?.formatted(date: .abbreviated, time: .omitted) ?? "None")
                } label: {
                    Label("Due date", systemImage: "clock")
                }
                if loan.dueDate != nil {
                    LabeledContent {
                        Text(loan.reminder.title)
                    } label: {
                        Label("Reminder", systemImage: "bell")
                    }
                }
                if !loan.notes.isEmpty {
                    Label(loan.notes, systemImage: "pencil")
                }
            }

            Section {
                ForEach(loan.sortedPayments) { payment in
                    paymentRow(payment)
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) { remove(payment) }
                        }
                }
                startRow
            } header: {
                HStack {
                    Text("History")
                    Spacer()
                    let count = loan.payments?.count ?? 0
                    Text("\(count) \(count == 1 ? "payment" : "payments")")
                }
            } footer: {
                if !(loan.payments ?? []).isEmpty {
                    Text("Swipe left on a payment to remove it.")
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete Loan", systemImage: "trash")
                        .foregroundStyle(.red)
                }
            } footer: {
                Text("Deleting a loan removes its payments too. It does not change your expenses.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(loan.displayPerson)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editorRoute = .edit(loan) }
            }
        }
        .sheet(item: $editorRoute) { route in
            LoanEditorView(route: route) { dismiss() }
        }
        .sheet(isPresented: $showPayment) {
            LoanPaymentView(loan: loan)
        }
        .confirmationDialog("Delete this loan?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: deleteLoan)
        } message: {
            Text("Its payments are deleted too. Your expenses do not change.")
        }
    }

    private var headline: String {
        switch (loan.direction, loan.isSettled) {
        case (.borrowed, false): "You owe \(loan.displayPerson)"
        case (.lent, false): "\(loan.displayPerson) owes you"
        case (.borrowed, true): "You borrowed from \(loan.displayPerson)"
        case (.lent, true): "You lent \(loan.displayPerson)"
        }
    }

    private var summary: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                PersonAvatar(name: loan.displayPerson, size: 64)
                Text(headline)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                Text((loan.isSettled ? loan.amount : loan.remaining).formattedCurrency(currency))
                    .font(.heroAmount)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)

            if !loan.isSettled {
                VStack(spacing: 8) {
                    BudgetBar(progress: loan.progress, tint: loan.direction.tint)
                    HStack {
                        Text("\(loan.paid.formattedCurrency(currency)) paid back").fontWeight(.semibold)
                        Spacer()
                        Text(loan.progress, format: .percent.precision(.fractionLength(0)))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            LoanDueLabel(loan: loan, showsFullDate: true)
                .font(.caption)

            if loan.isSettled {
                if loan.remaining > 0 {
                    Button("Reopen Loan") { reopen() }
                        .buttonStyle(.bordered)
                }
            } else {
                Button {
                    showPayment = true
                } label: {
                    Label("Record Payment", systemImage: "plus")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Theme.brandFill, in: Capsule())
                        .addButtonShadow()
                }
                .buttonStyle(.plain)

                Button {
                    settle()
                } label: {
                    Label("Mark as Settled", systemImage: "checkmark.circle")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
            }
        }
        .padding(.vertical, 8)
    }

    private var subtitle: String {
        let purpose = loan.purpose.isEmpty ? "" : " · \(loan.purpose)"
        if loan.isSettled {
            let unpaid = loan.remaining > 0 ? " · \(loan.remaining.formattedCurrency(currency)) unpaid" : ""
            return "Settled\(unpaid)\(purpose)"
        }
        return "left of \(loan.amount.formattedCurrency(currency))\(purpose)"
    }

    private func paymentRow(_ payment: LoanPayment) -> some View {
        HStack(spacing: 12) {
            Image(systemName: payment.paymentMethod.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.green)
                .frame(width: 36, height: 36)
                .background(Color.green.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Payment")
                Text(paymentDetail(payment))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text("−\(payment.amount.formattedCurrency(currency))")
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func paymentDetail(_ payment: LoanPayment) -> String {
        let base = "\(payment.date.formatted(.dateTime.month(.abbreviated).day())) · \(payment.paymentMethod.title)"
        return payment.notes.isEmpty ? base : "\(base) · \(payment.notes)"
    }

    private var startRow: some View {
        HStack(spacing: 12) {
            Image(systemName: loan.direction.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)
                .background(Color(.tertiarySystemFill), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(loan.direction == .borrowed ? "Borrowed" : "Lent")
                Text(loan.purpose.isEmpty
                     ? loan.date.formatted(.dateTime.month(.abbreviated).day())
                     : "\(loan.date.formatted(.dateTime.month(.abbreviated).day())) · \(loan.purpose)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(loan.amount.formattedCurrency(currency))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func settle() {
        withAnimation {
            loan.settledAt = .now
            LoanReminders.cancel(for: loan)
            try? context.save()
        }
    }

    private func reopen() {
        withAnimation {
            loan.settledAt = nil
            try? context.save()
        }
        Task { await LoanReminders.schedule(for: loan, currency: currency) }
    }

    private func remove(_ payment: LoanPayment) {
        withAnimation {
            loan.remove(payment, in: context)
            try? context.save()
        }
        Task { await LoanReminders.schedule(for: loan, currency: currency) }
    }

    private func deleteLoan() {
        LoanReminders.cancel(for: loan)
        context.delete(loan)
        try? context.save()
        dismiss()
    }
}
