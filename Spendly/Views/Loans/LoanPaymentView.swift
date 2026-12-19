import SwiftData
import SwiftUI

struct LoanPaymentView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(AppSettings.currencyKey) private var currency = AppSettings.defaultCurrency

    let loan: Loan

    @State private var amountText: String
    @State private var date: Date = .now
    @State private var paymentMethod: PaymentMethod = .cash
    @State private var addsExpense = false
    @State private var notes = ""
    @FocusState private var amountFocused: Bool

    init(loan: Loan) {
        self.loan = loan
        _amountText = State(initialValue: AmountParser.string(from: loan.remaining))
    }

    private var amount: Decimal? { AmountParser.parse(amountText) }
    private var isTooMuch: Bool { (amount ?? 0) > loan.remaining }
    private var isValid: Bool { (amount ?? 0) > 0 && !isTooMuch }
    private var paysInFull: Bool { isValid && amount == loan.remaining }

    private var half: Decimal {
        var value = loan.remaining / 2
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 2, .plain)
        return rounded
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    header
                }
                .listRowBackground(Color.clear)

                if isTooMuch {
                    Section {
                        Label("Only \(loan.remaining.formattedCurrency(currency)) is left on this loan.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                } else if paysInFull {
                    Section {
                        Label(fullText, systemImage: "checkmark.circle")
                            .foregroundStyle(.green)
                            .fontWeight(.medium)
                    }
                }

                Section {
                    HStack(spacing: 8) {
                        Label("Date", systemImage: "calendar")
                        Spacer(minLength: 0)
                        DatePicker("Date", selection: $date, displayedComponents: .date)
                            .labelsHidden()
                    }
                    HStack {
                        Label(loan.direction == .borrowed ? "Paid with" : "Received as", systemImage: "creditcard")
                        Spacer(minLength: 8)
                        Menu {
                            Picker("Payment", selection: $paymentMethod) {
                                ForEach(PaymentMethod.allCases) { method in
                                    Label(method.title, systemImage: method.icon).tag(method)
                                }
                            }
                        } label: {
                            Label(paymentMethod.title, systemImage: paymentMethod.icon)
                        }
                    }
                }

                if loan.direction == .borrowed {
                    Section {
                        Toggle(isOn: $addsExpense) {
                            Label("Also add as an expense", systemImage: "list.bullet")
                        }
                    } footer: {
                        Text("Turn this on to count the payment in Expenses and toward your monthly budget.")
                    }
                }

                Section("Notes") {
                    TextField("Add a note", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Record Payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(!isValid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        amountFocused = false
                        hideKeyboard()
                    }
                }
            }
        }
    }

    private var fullText: String {
        switch loan.direction {
        case .borrowed: "This pays \(loan.displayPerson) back in full. The loan moves to Settled."
        case .lent: "\(loan.displayPerson) has paid you back in full. The loan moves to Settled."
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            PersonAvatar(name: loan.displayPerson, size: 52)
            Text("\(loan.direction == .borrowed ? "To" : "From") \(loan.displayPerson) · \(loan.remaining.formattedCurrency(currency)) left")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(AppSettings.currencySymbol(for: currency))
                    .font(.editorCurrencySymbol)
                    .foregroundStyle(.secondary)
                TextField("0", text: $amountText)
                    .font(.editorAmount)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .fixedSize()
                    .accessibilityLabel("Amount")
                    .onChange(of: amountText) { _, newValue in
                        let cleaned = newValue.filter { $0.isNumber || $0 == "." || $0 == "," }
                        if cleaned != newValue { amountText = cleaned }
                    }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentShape(Rectangle())
            .onTapGesture { amountFocused = true }
            FlowLayout(spacing: 8) {
                quickChip("Full amount · \(loan.remaining.formattedCurrency(currency))", value: loan.remaining)
                if half > 0, half < loan.remaining {
                    quickChip("Half · \(half.formattedCurrency(currency))", value: half)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private func quickChip(_ text: String, value: Decimal) -> some View {
        let isSelected = amount == value
        return Button {
            amountText = AmountParser.string(from: value)
        } label: {
            Chip(text: text, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func save() {
        guard let amount, isValid else { return }
        let note = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        loan.record(LoanPayment(amount: amount, date: date, paymentMethod: paymentMethod, notes: note), in: context)
        if addsExpense, loan.direction == .borrowed {
            let title = loan.purpose.isEmpty ? "Paid back \(loan.displayPerson)" : "Paid back \(loan.displayPerson) · \(loan.purpose)"
            context.insert(Expense(title: title, amount: amount, date: date, notes: note, paymentMethod: paymentMethod))
        }
        try? context.save()
        if loan.isSettled {
            LoanReminders.cancel(for: loan)
        } else {
            Task { await LoanReminders.schedule(for: loan, currency: currency) }
        }
        dismiss()
    }
}
