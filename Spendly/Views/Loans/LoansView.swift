import SwiftData
import SwiftUI

enum LoanEditorRoute: Identifiable {
    case new
    case edit(Loan)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let loan): "edit-\(loan.persistentModelID.hashValue)"
        }
    }
}

struct LoansView: View {
    private enum Status: String, CaseIterable, Identifiable {
        case open, settled
        var id: String { rawValue }
        var title: String { self == .open ? "Open" : "Settled" }
    }

    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Loan.date, order: .reverse), SortDescriptor(\Loan.createdAt, order: .reverse)])
    private var loans: [Loan]
    @AppStorage(AppSettings.currencyKey) private var currency = AppSettings.defaultCurrency

    @State private var status: Status = .open
    @State private var search = ""
    @State private var editorRoute: LoanEditorRoute?
    @State private var loanToDelete: Loan?

    private var openLoans: [Loan] { loans.filter { !$0.isSettled } }

    private var shownLoans: [Loan] {
        let byStatus = loans.filter { status == .open ? !$0.isSettled : $0.isSettled }
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? byStatus : byStatus.filter { $0.matches(query) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if loans.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Loans")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editorRoute = .new
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add Loan")
                }
            }
            .sheet(item: $editorRoute) { route in
                LoanEditorView(route: route)
            }
            .confirmationDialog(
                "Delete this loan?",
                isPresented: Binding(get: { loanToDelete != nil }, set: { if !$0 { loanToDelete = nil } }),
                titleVisibility: .visible,
                presenting: loanToDelete
            ) { loan in
                Button("Delete", role: .destructive) { delete(loan) }
            } message: { _ in
                Text("Its payments are deleted too. Your expenses do not change.")
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No loans yet", systemImage: "arrow.left.arrow.right")
        } description: {
            Text("Keep track of money you owe people and money people owe you. Loans do not count toward your budget.")
        } actions: {
            Button("Add Loan") { editorRoute = .new }
                .buttonStyle(.borderedProminent)
                .tint(Theme.brandFill)
        }
    }

    private var list: some View {
        List {
            Section {
                totals
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                Picker("Show", selection: $status) {
                    ForEach(Status.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
            } footer: {
                netLine
            }

            if shownLoans.isEmpty {
                Section {
                    Text(emptyListText)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                }
            }

            ForEach(LoanDirection.allCases) { direction in
                let group = shownLoans.filter { $0.direction == direction }
                if !group.isEmpty {
                    Section {
                        ForEach(group) { loan in
                            NavigationLink {
                                LoanDetailView(loan: loan)
                            } label: {
                                LoanRow(loan: loan, currency: currency)
                            }
                            .swipeActions(edge: .trailing) {
                                Button("Delete", systemImage: "trash", role: .destructive) { loanToDelete = loan }
                                if !loan.isSettled {
                                    Button("Settle", systemImage: "checkmark.circle") { settle(loan) }
                                        .tint(.green)
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text(direction.sectionTitle)
                            Spacer()
                            if status == .open {
                                Text(group.reduce(0) { $0 + $1.remaining }.formattedCurrency(currency))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }

            if status == .open, !shownLoans.isEmpty {
                Section {
                } footer: {
                    Text("Tap a loan to record a payment. Swipe left to mark it as settled.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $search, prompt: "Search people or notes")
    }

    private var emptyListText: String {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty { return "No loans match your search." }
        return status == .open ? "Nothing open. Every loan is settled." : "No settled loans yet."
    }

    private func total(_ direction: LoanDirection) -> Decimal {
        openLoans.filter { $0.direction == direction }.reduce(0) { $0 + $1.remaining }
    }

    private func peopleCount(_ direction: LoanDirection) -> Int {
        Set(openLoans.filter { $0.direction == direction }.map { $0.displayPerson.lowercased() }).count
    }

    private var totals: some View {
        HStack(spacing: 12) {
            ForEach(LoanDirection.allCases) { direction in
                let count = peopleCount(direction)
                VStack(alignment: .leading, spacing: 6) {
                    Label(direction.sectionTitle, systemImage: direction.icon)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(direction.tint)
                    Text(total(direction).formattedCurrency(currency))
                        .font(.listTotalAmount)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(count == 0 ? "Nobody" : "\(count) \(count == 1 ? "person" : "people")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 14)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private var netLine: some View {
        let net = total(.borrowed) - total(.lent)
        if net > 0 {
            Text("Overall you owe \(net.formattedCurrency(currency)) more than you are owed.")
        } else if net < 0 {
            Text("Overall you are owed \((-net).formattedCurrency(currency)) more than you owe.")
        } else if !openLoans.isEmpty {
            Text("What you owe and what you are owed are even.")
        }
    }

    private func settle(_ loan: Loan) {
        withAnimation {
            loan.settledAt = .now
            LoanReminders.cancel(for: loan)
            try? context.save()
        }
    }

    private func delete(_ loan: Loan) {
        LoanReminders.cancel(for: loan)
        context.delete(loan)
        try? context.save()
    }
}
