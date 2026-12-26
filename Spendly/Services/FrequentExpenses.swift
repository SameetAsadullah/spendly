import Foundation

/// The expenses entered often enough to offer again with one tap.
enum FrequentExpenses {
    private static let days = 90
    private static let minimumCount = 2
    private static let limit = 6

    /// The most recent expense of each frequent title, the most used first.
    static func list(from expenses: [Expense], now: Date = .now, calendar: Calendar = .current) -> [Expense] {
        let start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
        let recent = expenses.filter { $0.date >= start && $0.date <= now }
        return Dictionary(grouping: recent) { $0.title.titleKey }
            .filter { !$0.key.isEmpty && $0.value.count >= minimumCount }
            .compactMap { _, items in
                items.max { $0.date < $1.date }.map { (latest: $0, count: items.count) }
            }
            .sorted { ($0.count, $0.latest.date) > ($1.count, $1.latest.date) }
            .prefix(limit)
            .map(\.latest)
    }
}
