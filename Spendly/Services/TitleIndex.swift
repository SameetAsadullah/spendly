import Foundation

extension String {
    /// Titles that differ only in case, accents or outer spaces count as the same.
    var titleKey: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}

/// The categorised expenses by title, to suggest a category for a new expense.
struct TitleIndex {
    private static let minimumPrefixLength = 3

    private let entries: [(key: String, expense: Expense)]

    init(_ expenses: [Expense]) {
        entries = expenses
            .filter { $0.category != nil }
            .sorted { $0.date > $1.date }
            .map { ($0.title.titleKey, $0) }
            .filter { !$0.0.isEmpty }
    }

    /// The most recent expense with this title, else the most recent whose title starts with it.
    func match(_ title: String) -> Expense? {
        let key = title.titleKey
        guard !key.isEmpty else { return nil }
        if let exact = entries.first(where: { $0.key == key }) { return exact.expense }
        guard key.count >= Self.minimumPrefixLength else { return nil }
        return entries.first { $0.key.hasPrefix(key) }?.expense
    }
}

/// The editor's category choice. A suggestion never replaces the user's own pick.
struct CategorySelection {
    private(set) var category: ExpenseCategory?
    private(set) var subcategory: ExpenseCategory?
    /// The title of the earlier expense the selection comes from, while it is only a suggestion.
    private(set) var suggestedFrom: String?
    private var isPicked: Bool

    init(_ initial: ExpenseCategory? = nil, isPicked: Bool = false) {
        category = initial?.mainCategory
        subcategory = initial?.isSubcategory == true ? initial : nil
        self.isPicked = isPicked
    }

    /// What the expense gets.
    var selected: ExpenseCategory? { subcategory ?? category }

    mutating func pick(_ choice: ExpenseCategory?) {
        self = CategorySelection(choice, isPicked: true)
    }

    mutating func suggest(for title: String, from index: TitleIndex) {
        guard !isPicked else { return }
        if let match = index.match(title) {
            self = CategorySelection(match.category)
            suggestedFrom = match.title.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if suggestedFrom != nil {
            self = CategorySelection()
        }
    }
}
