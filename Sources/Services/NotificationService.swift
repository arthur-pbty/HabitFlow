import Foundation
import UserNotifications

/// Service unique de gestion des rappels locaux.
///
/// Aucune autorisation n'est demandée à l'initialisation : l'interface
/// présente toujours une explication avant de solliciter l'utilisateur.
@MainActor
final class NotificationService {
    static let shared = NotificationService()

    private let center = UNUserNotificationCenter.current()
    private let identifierPrefix = "habitflow.habit."
    private let calendar = Calendar.habitFlow

    private init() {}

    // MARK: - Autorisations

    func authorizationStatus() async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }

    // MARK: - Programmation

    func schedule(for habit: Habit) async {
        cancel(for: habit.id)

        guard habit.reminderEnabled, !habit.isPaused else { return }

        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else {
            return
        }

        for weekday in habit.reminderWeekdays {
            var components = DateComponents()
            components.calendar = calendar
            components.hour = min(max(habit.reminderHour, 0), 23)
            components.minute = min(max(habit.reminderMinute, 0), 59)
            components.weekday = weekday.rawValue

            let content = UNMutableNotificationContent()
            content.title = habit.name
            content.body = notificationBody(for: habit)
            content.sound = .default
            content.threadIdentifier = "habitflow.reminders"

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(
                identifier: identifier(for: habit.id, weekday: weekday.rawValue),
                content: content,
                trigger: trigger
            )

            await add(request)
        }
    }

    func cancel(for habitID: UUID) {
        let identifiers = (1...7).map { identifier(for: habitID, weekday: $0) }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func cancelAll() async {
        let identifiers = await pendingIdentifiers()
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    /// Réaligne les notifications planifiées sur l'état réel des habitudes.
    /// Appelé au lancement et au retour au premier plan, sans jamais demander
    /// d'autorisation.
    func reconcile(habits: [Habit]) async {
        let status = await authorizationStatus()
        let authorized = status == .authorized || status == .provisional || status == .ephemeral

        let pending = await pendingIdentifiers()
        let activeIdentifiers = Set(
            habits
                .filter { $0.reminderEnabled && !$0.isPaused }
                .flatMap { habit in
                    habit.reminderWeekdays.map {
                        identifier(for: habit.id, weekday: $0.rawValue)
                    }
                }
        )
        let orphanIdentifiers = pending.filter {
            $0.hasPrefix(identifierPrefix) && !activeIdentifiers.contains($0)
        }

        if !orphanIdentifiers.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: orphanIdentifiers)
        }

        guard authorized else { return }

        for habit in habits where habit.reminderEnabled && !habit.isPaused {
            await schedule(for: habit)
        }
    }

    // MARK: - Helpers

    private func add(_ request: UNNotificationRequest) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            center.add(request) { _ in
                continuation.resume()
            }
        }
    }

    private func pendingIdentifiers() async -> [String] {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                continuation.resume(returning: requests.map(\.identifier))
            }
        }
    }

    private func identifier(for habitID: UUID, weekday: Int) -> String {
        "\(identifierPrefix)\(habitID.uuidString).\(weekday)"
    }

    private func notificationBody(for habit: Habit) -> String {
        if !habit.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return habit.goal
        }
        if !habit.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return habit.details
        }
        return "Un petit instant pour votre habitude."
    }
}
