import Foundation
import UserNotifications

/// Notification du bilan hebdomadaire, programmée à part des rappels.
///
/// Type de premier niveau et non isolé : le délégué de notifications,
/// `nonisolated`, lit ces constantes sans passer par le MainActor.
enum WeeklyReportNotification {
    static let identifier = "habitflow.report.weekly"
    static let routeKey = "route"
    static let route = "report"
    /// Dimanche (calendrier grégorien : 1 = dimanche).
    static let weekday = 1
    static let hour = 19
}

/// Service unique de gestion des rappels locaux.
///
/// Aucune autorisation n'est demandée à l'initialisation : l'interface
/// présente toujours une explication avant de solliciter l'utilisateur.
///
/// Les rappels sont planifiés par créneaux datés sur un horizon glissant.
/// Cela permet de respecter la limite d'iOS (environ 64 notifications en
/// attente) tout en arrêtant les relances d'une journée déjà validée.
@MainActor
final class NotificationService {
    static let shared = NotificationService()

    // MARK: - Actions et catégories

    enum Action {
        static let validate = "habitflow.action.validate"
        static let snooze = "habitflow.action.snooze"
        static let startTimer = "habitflow.action.startTimer"
        static let addQuantity = "habitflow.action.addQuantity"
        static let startWorkout = "habitflow.action.startWorkout"
    }

    enum Category {
        static let simple = "habitflow.category.simple"
        static let timer = "habitflow.category.timer"
        static let quantity = "habitflow.category.quantity"
        static let workout = "habitflow.category.workout"
    }

    /// Enregistre les catégories d'actions proposées sur les notifications.
    /// À appeler au lancement, avant toute programmation.
    static func registerCategories() {
        let validate = UNNotificationAction(
            identifier: Action.validate,
            title: "Valider",
            options: []
        )
        let snooze = UNNotificationAction(
            identifier: Action.snooze,
            title: "Plus tard (10 min)",
            options: []
        )
        let startTimer = UNNotificationAction(
            identifier: Action.startTimer,
            title: "Démarrer le minuteur",
            options: []
        )

        let simple = UNNotificationCategory(
            identifier: Category.simple,
            actions: [validate, snooze],
            intentIdentifiers: [],
            options: []
        )
        let timer = UNNotificationCategory(
            identifier: Category.timer,
            actions: [startTimer, validate, snooze],
            intentIdentifiers: [],
            options: []
        )

        let addQuantity = UNNotificationAction(
            identifier: Action.addQuantity,
            title: "Ajouter",
            options: []
        )
        let reachGoal = UNNotificationAction(
            identifier: Action.validate,
            title: "Objectif atteint",
            options: []
        )
        let startWorkout = UNNotificationAction(
            identifier: Action.startWorkout,
            title: "Commencer la séance",
            options: [.foreground]
        )
        let workoutDone = UNNotificationAction(
            identifier: Action.validate,
            title: "Séance faite",
            options: []
        )
        let quantity = UNNotificationCategory(
            identifier: Category.quantity,
            actions: [addQuantity, reachGoal, snooze],
            intentIdentifiers: [],
            options: []
        )
        let workout = UNNotificationCategory(
            identifier: Category.workout,
            actions: [startWorkout, workoutDone, snooze],
            intentIdentifiers: [],
            options: []
        )

        UNUserNotificationCenter.current().setNotificationCategories([simple, timer, quantity, workout])
    }

    private struct Candidate {
        let date: Date
        let kind: String
    }

    private let center = UNUserNotificationCenter.current()
    private let identifierPrefix = "habitflow.habit."
    private let calendar = Calendar.habitFlow

    /// Nombre de jours anticipés lors de la programmation.
    private let horizonDays = 8
    /// Nombre maximal de relances programmées par jour.
    private let maxRepeatsPerDay = 12
    /// Budget global prudent, sous la limite d'iOS.
    private let globalBudget = 60
    /// Budget maximal pour une seule habitude.
    private let perHabitBudget = 52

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
        await exclusively {
            await removeScheduled(for: habit.id)

            guard habit.reminderEnabled, !habit.isPaused else { return }

            let status = await authorizationStatus()
            guard status == .authorized || status == .provisional || status == .ephemeral else {
                return
            }

            let requests = makeRequests(
                for: habit,
                now: .now,
                limit: perHabitBudget
            )
            for request in requests {
                await add(request)
            }
        }
    }

    func cancel(for habitID: UUID) {
        Task { await exclusively { await removeScheduled(for: habitID) } }
    }

    func cancelAll() async {
        await exclusively { await removeAllSchedules() }
    }

    /// Réaligne les notifications planifiées sur l'état réel des habitudes.
    /// Appelé au lancement et au retour au premier plan, sans jamais demander
    /// d'autorisation.
    func reconcile(habits: [Habit]) async {
        await exclusively {
            await removeAllSchedules()

            let status = await authorizationStatus()
            let authorized = status == .authorized || status == .provisional || status == .ephemeral
            guard authorized else { return }

            let active = habits.filter { $0.reminderEnabled && !$0.isPaused }
            guard !active.isEmpty else { return }

            var remaining = globalBudget
            for (index, habit) in active.enumerated() {
                guard remaining > 0 else { break }
                let remainingHabits = active.count - index
                let limit = min(
                    perHabitBudget,
                    max(8, remaining / max(remainingHabits, 1))
                )
                let requests = makeRequests(for: habit, now: .now, limit: limit)
                for request in requests {
                    guard remaining > 0 else { break }
                    await add(request)
                    remaining -= 1
                }
            }
        }
    }

    // MARK: - File d'attente

    /// Une passe de programmation est en cours.
    private var isBusy = false
    /// Passes en attente, reprises dans l'ordre d'arrivée.
    private var waiters: [CheckedContinuation<Void, Never>] = []

    /// Exécute une passe (suppression puis ajout de rappels) après la
    /// précédente.
    ///
    /// Le service est isolé au MainActor, mais chaque `await` laisse une autre
    /// passe démarrer : la suppression globale de `reconcile` pouvait alors
    /// effacer des rappels qu'une autre passe venait d'ajouter, et une passe
    /// calculée avant une validation pouvait reprogrammer un rappel pour une
    /// journée déjà faite. Les habitudes étant lues au moment où la passe
    /// s'exécute, une passe en attente part de l'état le plus récent.
    private func exclusively(_ operation: () async -> Void) async {
        if isBusy {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                waiters.append(continuation)
            }
        } else {
            isBusy = true
        }
        await operation()
        if waiters.isEmpty {
            isBusy = false
        } else {
            waiters.removeFirst().resume()
        }
    }

    // MARK: - Construction des rappels

    private func makeRequests(
        for habit: Habit,
        now: Date,
        limit: Int
    ) -> [UNNotificationRequest] {
        guard limit > 0 else { return [] }

        let today = calendar.startOfDay(for: now)
        let reminderTime = habit.effectiveReminderTime
        let mainMinutes = reminderTime.hour * 60 + reminderTime.minute
        let leadMinutes = min(max(habit.reminderLeadMinutes, 0), 720)
        let repeatMinutes = min(max(habit.reminderRepeatMinutes, 0), 720)

        var core: [Candidate] = []
        var repeats: [Candidate] = []

        for offset in 0..<horizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else {
                continue
            }
            guard reminderDay(for: habit, on: day) else { continue }
            guard !habit.isExcluded(on: day, calendar: calendar) else { continue }
            guard !habit.isTargetReached(on: day, calendar: calendar) else { continue }

            guard
                let mainDate = calendar.date(
                    byAdding: .minute,
                    value: mainMinutes,
                    to: day
                )
            else { continue }

            if leadMinutes > 0 {
                core.append(
                    Candidate(
                        date: mainDate.addingTimeInterval(Double(-leadMinutes * 60)),
                        kind: "lead"
                    ))
            }
            core.append(Candidate(date: mainDate, kind: "main"))

            guard repeatMinutes > 0 else { continue }
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else {
                continue
            }
            for index in 1...maxRepeatsPerDay {
                let date = mainDate.addingTimeInterval(
                    Double(index * repeatMinutes * 60)
                )
                guard date < nextDay else { break }
                repeats.append(Candidate(date: date, kind: "repeat\(index)"))
            }
        }

        let threshold = now.addingTimeInterval(60)
        let ordered =
            core.filter { $0.date > threshold }
            + repeats.filter { $0.date > threshold }
        let selected = ordered.prefix(limit)

        return selected.map { candidate in
            let content = notificationContent(for: habit, kind: candidate.kind)
            var components = calendar.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: candidate.date
            )
            components.calendar = calendar
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: components,
                repeats: false
            )
            return UNNotificationRequest(
                identifier: identifier(for: habit.id, date: candidate.date, kind: candidate.kind),
                content: content,
                trigger: trigger
            )
        }
    }

    private func reminderDay(for habit: Habit, on date: Date) -> Bool {
        switch habit.frequency {
        case .daily, .weekly, .everyNWeeks, .monthly:
            return true
        case .specificDays:
            let weekday =
                Weekday(
                    rawValue: calendar.component(.weekday, from: date)
                ) ?? .monday
            return habit.weekdays.contains(weekday)
        }
    }

    private func notificationContent(
        for habit: Habit,
        kind: String
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = habit.name
        let body = notificationBody(for: habit)

        if kind == "lead" {
            content.body = "Dans \(max(habit.reminderLeadMinutes, 1)) min : \(body)"
        } else if kind == "main" {
            content.body = body
        } else {
            content.body = "Toujours à faire : \(body)"
        }

        content.sound = .default
        content.threadIdentifier = "habitflow.reminders"
        switch habit.completionMode {
        case .timer: content.categoryIdentifier = Category.timer
        case .quantity: content.categoryIdentifier = Category.quantity
        case .workout: content.categoryIdentifier = Category.workout
        case .simple, .quit, .limit: content.categoryIdentifier = Category.simple
        }
        content.userInfo = ["habitID": habit.id.uuidString]
        return content
    }

    /// Reprogramme un rappel unique dans quelques minutes.
    func snooze(for habit: Habit, minutes: Int = 10) async {
        guard habit.reminderEnabled, !habit.isPaused else { return }

        let content = notificationContent(for: habit, kind: "main")
        content.body = "Toujours à faire : \(notificationBody(for: habit))"
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: Double(max(1, minutes) * 60),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: "\(identifierPrefix(for: habit.id))snooze.\(Int(Date.now.timeIntervalSince1970))",
            content: content,
            trigger: trigger
        )
        await add(request)
    }

    // MARK: - Bilan hebdomadaire

    /// Programme (ou retire) la notification du bilan, chaque dimanche à 19 h.
    func scheduleWeeklyReport(enabled: Bool) async {
        center.removePendingNotificationRequests(withIdentifiers: [WeeklyReportNotification.identifier])
        guard enabled else { return }

        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "Votre bilan de la semaine"
        content.body = "Découvrez vos réussites de la semaine et préparez la suivante."
        content.sound = .default
        content.threadIdentifier = "habitflow.report"
        content.userInfo = [WeeklyReportNotification.routeKey: WeeklyReportNotification.route]

        var components = DateComponents()
        components.weekday = WeeklyReportNotification.weekday
        components.hour = WeeklyReportNotification.hour
        components.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(
            identifier: WeeklyReportNotification.identifier,
            content: content,
            trigger: trigger
        )
        await add(request)
    }

    // MARK: - Série en danger

    private static let streakRiskIdentifiers = ["habitflow.streakRisk.today", "habitflow.streakRisk.tomorrow"]

    /// Une seule alerte le soir (20 h 30), seulement si une série d'au moins
    /// 3 jours risque de casser. Replanifiée à chaque changement.
    func scheduleStreakRisk(habits: [Habit], enabled: Bool, now: Date = .now) async {
        center.removePendingNotificationRequests(withIdentifiers: Self.streakRiskIdentifiers)
        guard enabled else { return }
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let calendar = Calendar.habitFlow
        let snapshots = habits.filter { !$0.isPaused }.map(\.snapshot)
        let today = calendar.startOfDay(for: now)
        for (offset, identifier) in Self.streakRiskIdentifiers.enumerated() {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                let fire = calendar.date(
                    bySettingHour: StreakRisk.defaultHour,
                    minute: StreakRisk.defaultMinute,
                    second: 0,
                    of: day
                ),
                fire > now
            else { continue }
            let items = StreakRisk.atRisk(snapshots, now: fire, calendar: calendar)
            guard let body = StreakRisk.message(for: items) else { continue }

            let content = UNMutableNotificationContent()
            content.title = "Série en danger 🔥"
            content.body = body
            content.sound = .default
            content.threadIdentifier = "habitflow.streak"
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            await add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }

    // MARK: - Suppression

    private func removeScheduled(for habitID: UUID) async {
        let prefix = identifierPrefix(for: habitID)
        let pending = await pendingIdentifiers()
        let delivered = await deliveredIdentifiers()
        let identifiers = Array(
            Set(pending + delivered).filter { $0.hasPrefix(prefix) }
        )
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    private func removeAllSchedules() async {
        let pending = await pendingIdentifiers()
        let delivered = await deliveredIdentifiers()
        let identifiers = Array(
            Set(pending + delivered).filter { $0.hasPrefix(identifierPrefix) }
        )
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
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

    private func deliveredIdentifiers() async -> [String] {
        await withCheckedContinuation { continuation in
            center.getDeliveredNotifications { notifications in
                continuation.resume(returning: notifications.map(\.request.identifier))
            }
        }
    }

    private func identifierPrefix(for habitID: UUID) -> String {
        "\(identifierPrefix)\(habitID.uuidString)."
    }

    private func identifier(for habitID: UUID, date: Date, kind: String) -> String {
        let timestamp = Int(date.timeIntervalSince1970)
        return "\(identifierPrefix(for: habitID))\(timestamp).\(kind)"
    }

    private func notificationBody(for habit: Habit) -> String {
        if !habit.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return habit.goal
        }
        if !habit.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return habit.details
        }
        if habit.completionMode == .timer {
            let minutes = max(1, habit.effectiveTimerGoalSeconds / 60)
            return "Prenez \(minutes) min pour cette habitude."
        }
        if habit.completionMode == .workout {
            let names = habit.workoutExercises.prefix(3).map(\.displayName).joined(separator: ", ")
            return names.isEmpty ? "C'est l'heure de votre séance." : "Au programme : \(names)."
        }
        if habit.completionMode == .quantity {
            // Le contenu est figé à la programmation : on rappelle l'objectif
            // plutôt qu'une progression qui serait déjà dépassée.
            let unit = habit.displayQuantityUnit
            let goal = habit.effectiveQuantityGoal
            return unit.isEmpty ? "Objectif du jour : \(goal)." : "Objectif du jour : \(goal) \(unit)."
        }
        return "Un petit instant pour votre habitude."
    }
}
