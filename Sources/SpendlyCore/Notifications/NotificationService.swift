import Foundation
import UserNotifications

/// Local notifications only — nothing is pushed from a server. Two kinds: an immediate alert the
/// moment an expense pushes a category over its budget, and a same-day reminder for each active
/// recurring expense, rescheduled whenever the rules change.
@MainActor
public final class NotificationService {
    public static let shared = NotificationService()
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    @discardableResult
    public func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Call right after saving an expense, passing the category's budget status from just before
    /// and just after the save. Fires once, only the instant the category crosses into `.over` —
    /// not on every later save while it's already over, so it doesn't nag.
    public func notifyIfNewlyOverBudget(_ status: BudgetStatus, wasOver: Bool) {
        guard status.level == .over, !wasOver else { return }
        let content = UNMutableNotificationContent()
        content.title = "Over budget: \(status.category.title)"
        content.body = "You've spent \(Money.format(minor: status.spentMinor)) against a "
            + "\(Money.format(minor: status.limitMinor)) limit this month."
        content.sound = .default
        center.add(UNNotificationRequest(identifier: "budget.\(status.category.rawValue)",
                                         content: content, trigger: nil))
    }

    /// Replaces every scheduled recurring-expense reminder with one per active rule, firing at
    /// 9am on each rule's day of the month. Safe to call any time the rules change — stale
    /// reminders for rules that are now inactive or deleted are cleared first.
    public func rescheduleRecurringReminders(_ rules: [RecurringExpense]) async {
        let pending = await center.pendingNotificationRequests()
        let staleIDs = pending.map(\.identifier).filter { $0.hasPrefix("recurring.") }
        center.removePendingNotificationRequests(withIdentifiers: staleIDs)

        for rule in rules where rule.isActive {
            let content = UNMutableNotificationContent()
            content.title = "\(rule.category.title) due today"
            content.body = "\(Money.format(minor: rule.amountMinor, currencyCode: rule.currencyCode)) "
                + "recurring expense is due today."
            content.sound = .default

            var components = DateComponents()
            components.day = rule.dayOfMonth
            components.hour = 9
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            try? await center.add(UNNotificationRequest(identifier: "recurring.\(rule.id)",
                                                         content: content, trigger: trigger))
        }
    }
}
