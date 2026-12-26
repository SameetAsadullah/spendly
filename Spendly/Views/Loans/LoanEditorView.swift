import SwiftData
import SwiftUI
import UserNotifications

struct LoanEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Loan.createdAt, order: .reverse) private var allLoans: [Loan]
    @AppStorage(AppSettings.currencyKey) private var currency = AppSettings.defaultCurrency

    let route: LoanEditorRoute
    var onDelete: () -> Void = {}

    @State private var direction: LoanDirection
    @State private var amountText: String
    @State private var person: String
    @State private var purpose: String
    @State private var date: Date
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var reminder: LoanReminder
    @State private var notes: String
    @State private var confirmDelete = false
    @State private var saveError: Error?
    @State private var notificationsDenied = false
    @FocusState private var amountFocused: Bool

    init(route: LoanEditorRoute, onDelete: @escaping () -> Void = {}) {
        self.route = route
        self.onDelete = onDelete
        let loan: Loan? = if case .edit(let loan) = route { loan } else { nil }
        _direction = State(initialValue: loan?.direction ?? .borrowed)
        _amountText = State(initialValue: loan.map { AmountParser.string(from: $0.amount) } ?? "")
        _person = State(initialValue: loan?.person ?? "")
        _purpose = State(initialValue: loan?.purpose ?? "")
        _date = State(initialValue: loan?.date ?? .now)
        _hasDueDate = State(initialValue: loan?.dueDate != nil)
        _dueDate = State(initialValue: loan?.dueDate ?? Calendar.current.date(byAdding: .day, value: 30, to: .now) ?? .now)
        _reminder = State(initialValue: loan?.reminder ?? .dayBefore)
        _notes = State(initialValue: loan?.notes ?? "")
    }

    private var editingLoan: Loan? {
        if case .edit(let loan) = route { return loan }
        return nil
    }

    private var amount: Decimal? { AmountParser.parse(amountText) }
    private var trimmedPerson: String { person.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var paid: Decimal { editingLoan?.paid ?? 0 }
    private var isBelowPaid: Bool { amount.map { $0 < paid } ?? false }
    private var isValid: Bool { (amount ?? 0) > 0 && !isBelowPaid && !trimmedPerson.isEmpty }

    private var reminderWarning: String? {
        guard hasDueDate, let days = reminder.daysBefore else { return nil }
        if let fireDate = LoanReminders.fireDate(dueDate: dueDate, daysBefore: days), fireDate <= .now {
            return "The reminder time has passed, so you will not get a reminder."
        }
        if notificationsDenied {
            return "Notifications are off for Spendly, so you will not get a reminder. Turn them on in the Settings app."
        }
        return nil
    }

    /// People from earlier loans, most recent first, without the one already typed.
    private var recentPeople: [String] {
        var seen = Set<String>()
        var names: [String] = []
        for loan in allLoans {
            let name = loan.person.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { continue }
            names.append(name)
        }
        return names.filter { $0.lowercased() != trimmedPerson.lowercased() }.prefix(8).map { $0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Direction", selection: $direction) {
                        ForEach(LoanDirection.allCases) { Text($0.pickerTitle).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                amountSection

                Section("Person") {
                    HStack(spacing: 10) {
                        PersonAvatar(name: trimmedPerson.isEmpty ? "?" : trimmedPerson, size: 30)
                        TextField("Name", text: $person)
                            .textInputAutocapitalization(.words)
                            .textContentType(.name)
                    }
                    if !recentPeople.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Recent")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            FlowLayout(spacing: 6) {
                                ForEach(recentPeople, id: \.self) { name in
                                    Button {
                                        person = name
                                    } label: {
                                        Chip(text: name)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("What for") {
                    TextField("For example, rent share", text: $purpose)
                        .textInputAutocapitalization(.sentences)
                }

                Section {
                    dateRow
                    Toggle(isOn: $hasDueDate.animation()) {
                        Label("Due date", systemImage: "clock")
                    }
                    if hasDueDate {
                        DatePicker("Due on", selection: $dueDate, in: Calendar.current.startOfDay(for: date)..., displayedComponents: .date)
                        Picker(selection: $reminder) {
                            ForEach(LoanReminder.allCases) { Text($0.title).tag($0) }
                        } label: {
                            Label("Reminder", systemImage: "bell")
                        }
                        .pickerStyle(.menu)
                    }
                } header: {
                    Text("Dates")
                } footer: {
                    Text(reminderWarning ?? (hasDueDate
                         ? "Spendly reminds you at 9 AM. Turn the due date off for a loan with no deadline."
                         : "Turn on a due date to get a reminder before it."))
                }

                Section {
                    TextField("Add a note", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Notes")
                } footer: {
                    Text("Loans stay apart from your expenses. They do not count toward your budget.")
                }

                if editingLoan != nil {
                    Section {
                        Button("Delete Loan", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editingLoan == nil ? "New Loan" : "Edit Loan")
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
            .confirmationDialog("Delete this loan?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive, action: deleteLoan)
            } message: {
                Text("Its payments are deleted too. Your expenses do not change.")
            }
            .saveErrorAlert($saveError)
            // Runs again on return from the Settings app.
            .task(id: scenePhase) {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                notificationsDenied = settings.authorizationStatus == .denied
            }
            .task {
                guard editingLoan == nil else { return }
                try? await Task.sleep(for: .milliseconds(350))
                amountFocused = true
            }
        }
    }

    private var amountSection: some View {
        Section {
            VStack(spacing: 2) {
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
                Text(direction == .borrowed ? "You will owe this amount" : "You will be owed this amount")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture { amountFocused = true }
        } footer: {
            if isBelowPaid {
                Text("\(paid.formattedCurrency(currency)) is already paid. The amount cannot be lower than that.")
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
        }
        .listRowBackground(Color.clear)
    }

    private var dateRow: some View {
        let isToday = Calendar.current.isDateInToday(date)
        return HStack(spacing: 8) {
            Label(direction == .borrowed ? "Borrowed on" : "Lent on", systemImage: "calendar")
            Spacer(minLength: 0)
            Button {
                date = .now
            } label: {
                Text("Today")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .foregroundStyle(isToday ? Color.accentColor : Color.primary)
                    .background(isToday ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemFill), in: Capsule())
            }
            .buttonStyle(.borderless)
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .labelsHidden()
        }
    }

    private func save() {
        guard isValid, let amount else { return }
        let target: Loan
        if let editingLoan {
            target = editingLoan
        } else {
            target = Loan()
            context.insert(target)
        }
        target.direction = direction
        target.person = trimmedPerson
        target.purpose = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        target.date = date
        target.dueDate = hasDueDate ? dueDate : nil
        target.reminder = hasDueDate ? reminder : .none
        target.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        target.changeAmount(to: amount)
        do {
            try context.saveOrRollBack()
        } catch {
            saveError = error
            return
        }
        Task { await LoanReminders.schedule(for: target, currency: currency) }
        dismiss()
    }

    private func deleteLoan() {
        guard let editingLoan else { return }
        LoanReminders.cancel(for: editingLoan)
        context.delete(editingLoan)
        do {
            try context.saveOrRollBack()
        } catch {
            saveError = error
            Task { await LoanReminders.schedule(for: editingLoan, currency: currency) }
            return
        }
        dismiss()
        onDelete()
    }
}
