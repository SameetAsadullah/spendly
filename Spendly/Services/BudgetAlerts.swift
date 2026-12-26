import Foundation
import SwiftData
import UserNotifications

/// One notification for each budget, month and level: 80% and used up.
enum BudgetAlerts {
    struct Budget {
        let key: String
        /// Nil for the overall monthly budget.
        let name: String?
        let spent: Decimal
        let limit: Decimal
    }

    struct Alert: Equatable {
        let id: String
        /// No amounts, because it can show on the lock screen.
        let message: String
    }

    /// The highest level each budget reached and was told about, for one month.
    struct Sent: Codable, Equatable {
        var month: String
        var levels: [String: Int] = [:]
    }

    /// A budget that falls below a level forgets it, so it can alert again.
    static func evaluate(_ budgets: [Budget], month: String, sent: Sent?) -> (alerts: [Alert], sent: Sent) {
        let previous = sent?.month == month ? sent?.levels ?? [:] : [:]
        var next = Sent(month: month)
        var alerts: [Alert] = []
        for budget in budgets where budget.limit > 0 {
            let level = budget.spent >= budget.limit ? 100 : budget.spent * 5 >= budget.limit * 4 ? 80 : 0
            guard level > 0 else { continue }
            next.levels[budget.key] = level
            if level > previous[budget.key] ?? 0 {
                alerts.append(Alert(id: "budget-\(budget.key)-\(level)", message: message(for: budget)))
            }
        }
        return (alerts, next)
    }

    private static func message(for budget: Budget) -> String {
        if budget.spent > budget.limit {
            return budget.name.map { "\($0) is over its budget" } ?? "You are over your monthly budget"
        }
        if budget.spent == budget.limit {
            return budget.name.map { "\($0) has used all of its budget" } ?? "You have used all of your monthly budget"
        }
        var exact = budget.spent * 100 / budget.limit
        var percent = Decimal()
        NSDecimalRound(&percent, &exact, 0, .down)
        return budget.name.map { "\($0) is at \(percent)% of its budget" } ?? "Your monthly budget is at \(percent)%"
    }

    static func budgets(expenses: [Expense], categories: [ExpenseCategory], monthlyBudget: Decimal,
                        now: Date = .now, calendar: Calendar = .current) -> [Budget] {
        let month = calendar.monthInterval(for: now)
        let inMonth = expenses.filter { month.containsHalfOpen($0.date) }
        func total(_ items: [Expense]) -> Decimal { items.reduce(0) { $0 + $1.amount } }

        let overall = Budget(key: "month", name: nil, spent: total(inMonth), limit: monthlyBudget)
        return [overall] + categories.filter(\.hasBudget).map { category in
            let own = inMonth.filter { $0.category === category || $0.category?.parent === category }
            return Budget(key: category.shortcutID, name: category.path, spent: total(own), limit: category.monthlyBudget)
        }
    }

    /// Sends the alerts that are due. Does nothing while budget alerts are off.
    @MainActor
    static func check(in context: ModelContext, defaults: UserDefaults = .standard) async {
        guard defaults.bool(forKey: AppSettings.budgetAlertsKey) else { return }
        let alerts = record(in: context, defaults: defaults)
        guard !alerts.isEmpty else { return }

        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        for alert in alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.message
            content.sound = .default
            try? await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: nil))
        }
    }

    /// Remembers the current levels and returns the new alerts. Sends nothing.
    @MainActor
    @discardableResult
    static func record(in context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now,
                       calendar: Calendar = .current) -> [Alert] {
        guard let expenses = try? context.fetch(FetchDescriptor<Expense>()),
              let categories = try? context.fetch(FetchDescriptor<ExpenseCategory>())
        else { return [] }
        let budgets = budgets(expenses: expenses, categories: categories,
                              monthlyBudget: Decimal(roundTripping: defaults.double(forKey: AppSettings.monthlyBudgetKey)),
                              now: now, calendar: calendar)
        let month = calendar.dateComponents([.year, .month], from: now)
        let sent = defaults.data(forKey: AppSettings.budgetAlertsSentKey)
            .flatMap { try? JSONDecoder().decode(Sent.self, from: $0) }
        let result = evaluate(budgets, month: "\(month.year ?? 0)-\(month.month ?? 0)", sent: sent)
        defaults.set(try? JSONEncoder().encode(result.sent), forKey: AppSettings.budgetAlertsSentKey)
        return result.alerts
    }
}
