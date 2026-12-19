import Foundation
import UserNotifications

/// Local notifications before a loan's due date. Each loan has at most one, keyed by `reminderID`.
enum LoanReminders {
    private static let hour = 9

    /// Replaces the loan's reminder. Asks for permission the first time a reminder is needed.
    static func schedule(for loan: Loan, currency: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [loan.reminderID])

        guard !loan.isSettled, let dueDate = loan.dueDate, let days = loan.reminder.daysBefore,
              let fireDate = fireDate(dueDate: dueDate, daysBefore: days), fireDate > .now
        else { return }

        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        } else if settings.authorizationStatus != .authorized {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = title(for: loan, days: days)
        content.body = body(for: loan, currency: currency)
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: loan.reminderID, content: content, trigger: trigger))
    }

    static func cancel(for loan: Loan) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [loan.reminderID])
    }

    private static func fireDate(dueDate: Date, daysBefore: Int) -> Date? {
        let calendar = Calendar.current
        guard let day = calendar.date(byAdding: .day, value: -daysBefore, to: calendar.startOfDay(for: dueDate)) else { return nil }
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
    }

    private static func title(for loan: Loan, days: Int) -> String {
        let when = switch days {
        case 0: "today"
        case 1: "tomorrow"
        default: "in \(days) days"
        }
        return switch loan.direction {
        case .borrowed: "Pay \(loan.displayPerson) back \(when)"
        case .lent: "\(loan.displayPerson) pays you back \(when)"
        }
    }

    private static func body(for loan: Loan, currency: String) -> String {
        let left = loan.remaining.formattedCurrency(currency)
        let purpose = loan.purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        return purpose.isEmpty ? "\(left) left." : "\(left) left for \(purpose)."
    }
}
