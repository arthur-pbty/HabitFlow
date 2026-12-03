import Foundation

/// Constantes et modèles partagés entre l'application et l'extension widget.
///
/// L'application écrit un instantané léger de la journée dans un `UserDefaults`
/// de groupe. Le widget le lit sans ouvrir la base SwiftData, qui reste
/// strictement privée à l'application.
enum HabitFlowShared {
    /// Groupe d'applications déclaré dans les entitlements des deux cibles.
    static let declaredAppGroupIdentifier = "group.fr.arthurp.habitflow"

    /// Groupe réellement accordé à l'app et au widget.
    ///
    /// SideStore (comme AltStore) rend chaque groupe unique en y ajoutant
    /// l'identifiant de l'équipe qui signe, et inscrit le nom obtenu dans la
    /// clé `ALTAppGroups` d'Info.plist, pour l'app comme pour l'extension.
    /// Sans cette clé (Xcode, TestFlight), le nom déclaré est utilisé.
    static let appGroupIdentifier: String = {
        var bundles = [Bundle.main]
        // Depuis le widget, l'app qui le contient est deux niveaux au-dessus :
        // HabitFlow.app/PlugIns/HabitFlowWidget.appex.
        if Bundle.main.bundleURL.pathExtension == "appex",
            let app = Bundle(url: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
        {
            bundles.append(app)
        }
        for bundle in bundles {
            guard let groups = bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
                let group = groups.first(where: { $0.hasPrefix(declaredAppGroupIdentifier) }) ?? groups.first
            else { continue }
            return group
        }
        return declaredAppGroupIdentifier
    }()
    /// Identifiant du widget « Aujourd'hui ».
    static let widgetKind = "HabitFlowTodayWidget"
    /// Identifiant du widget « Semaine ».
    static let weekWidgetKind = "HabitFlowWeekWidget"
    /// Identifiant du widget « Série ».
    static let streakWidgetKind = "HabitFlowStreakWidget"
    /// Identifiant du widget « Séance ».
    static let workoutWidgetKind = "HabitFlowWorkoutWidget"
    /// Identifiant du widget « Une habitude ».
    static let singleHabitWidgetKind = "HabitFlowSingleHabitWidget"
    /// Contrôles du Centre de contrôle et du bouton Action (iOS 18).
    static let nextHabitControlKind = "fr.arthurp.habitflow.control.nextHabit"
    static let workoutControlKind = "fr.arthurp.habitflow.control.workout"
    /// Clé de l'instantané JSON dans le stockage partagé.
    static let snapshotKey = "habitflow.widget.snapshot.v1"
    /// Schéma d'URL pour ouvrir une habitude depuis le widget ou une notification.
    static let deepLinkScheme = "habitflow"
}

/// Une habitude telle qu'affichée dans le widget.
struct WidgetHabitEntry: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let symbolName: String
    let letterIcon: String
    let colorHex: String
    let isCompleted: Bool
    /// Complément affiché sous le nom, par exemple « 2/3 cette semaine ».
    let detail: String?
    /// Mode de validation (`simple`, `timer`, `quantity`). Optionnel pour
    /// relire les instantanés des versions précédentes.
    var mode: String? = nil
    /// Avancement du jour, de 0 à 1.
    var progress: Double? = nil
    /// Minuteur en cours.
    var isRunning: Bool? = nil

    var isQuantity: Bool { mode == "quantity" }
    var isTimer: Bool { mode == "timer" }
    var isWorkout: Bool { mode == "workout" }
    var isLimit: Bool { mode == "limit" }
    var isQuit: Bool { mode == "quit" }
    /// Les instantanés d'avant 1.4.0 n'ont pas de mode : validation simple.
    var isSimple: Bool { mode == nil || mode == "simple" }

    /// Copie marquée comme validée ou non, utilisée pour l'affichage
    /// immédiat après un appui sur le widget.
    /// État affiché juste après un appui, avant le rechargement du widget.
    /// Il suit `WidgetActionPerformer` : une habitude simple bascule ; une
    /// habitude « à arrêter » est validée et ne se décoche jamais depuis le
    /// widget (un appui ne déclare pas de rechute) ; les autres modes
    /// progressent d'un pas, l'état réel arrive au rechargement.
    private var completedAfterTap: Bool {
        if isSimple { return !isCompleted }
        if isQuit { return true }
        return isCompleted
    }

    func toggled() -> WidgetHabitEntry {
        WidgetHabitEntry(
            id: id,
            name: name,
            symbolName: symbolName,
            letterIcon: letterIcon,
            colorHex: colorHex,
            isCompleted: completedAfterTap,
            detail: detail,
            mode: mode,
            progress: progress,
            isRunning: isTimer ? !(isRunning ?? false) : isRunning
        )
    }
}

/// Une ligne d'exercice du widget « Séance ».
struct WidgetWorkoutItem: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let amount: String
    let isDone: Bool
    let isNext: Bool
}

/// Séance du jour affichée par le widget « Séance ».
struct WidgetWorkout: Codable, Hashable, Sendable {
    let habitID: UUID
    let name: String
    let symbolName: String
    let colorHex: String
    let routineName: String?
    let done: Int
    let total: Int
    let items: [WidgetWorkoutItem]

    var isFinished: Bool { total > 0 && done >= total }
    var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
}

/// Activité agrégée d'une journée dans le widget hebdomadaire.
struct WidgetDayEntry: Codable, Identifiable, Hashable, Sendable {
    let date: Date
    let completed: Int
    let expected: Int
    /// Indique un jour à venir, affiché sans barre de progression.
    let isFuture: Bool

    var id: Date { date }

    var fraction: Double {
        guard expected > 0 else { return completed > 0 ? 1 : 0 }
        return min(1, max(0, Double(completed) / Double(expected)))
    }
}

/// Résumé de la semaine affiché par le widget « Semaine » et les accessoires.
struct WidgetWeekSummary: Codable, Hashable, Sendable {
    let start: Date
    let completed: Int
    let expected: Int
    let days: [WidgetDayEntry]

    var fraction: Double {
        guard expected > 0 else { return 0 }
        return min(1, max(0, Double(completed) / Double(expected)))
    }
}

/// Instantané de la journée, produit par l'application à chaque modification.
struct WidgetSnapshot: Codable, Hashable, Sendable {
    let generatedAt: Date
    let day: Date
    let completed: Int
    let due: Int
    let habits: [WidgetHabitEntry]
    /// Données de la semaine. Optionnel pour rester compatible avec les
    /// instantanés écrits par les versions précédentes.
    var week: WidgetWeekSummary? = nil
    /// Série en cours et record, tous objectifs confondus.
    var streak: Int? = nil
    var bestStreak: Int? = nil
    /// Séance du jour pour le widget « Séance ».
    var workout: WidgetWorkout? = nil

    var fraction: Double {
        guard due > 0 else { return 0 }
        return min(1, Double(completed) / Double(due))
    }

    /// Première habitude encore à valider aujourd'hui.
    var nextHabit: WidgetHabitEntry? {
        habits.first { !$0.isCompleted }
    }

    static let placeholder: WidgetSnapshot = {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let monday = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let days = (0..<7).compactMap { offset -> WidgetDayEntry? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: monday) else {
                return nil
            }
            return WidgetDayEntry(
                date: date,
                completed: offset < 3 ? 2 : 0,
                expected: 2,
                isFuture: date > today
            )
        }

        return WidgetSnapshot(
            generatedAt: .now,
            day: today,
            completed: 1,
            due: 3,
            habits: [
                WidgetHabitEntry(
                    id: UUID(),
                    name: "Lecture",
                    symbolName: "book.fill",
                    letterIcon: "",
                    colorHex: "#3E9C7A",
                    isCompleted: true,
                    detail: nil
                ),
                WidgetHabitEntry(
                    id: UUID(),
                    name: "Marche",
                    symbolName: "figure.walk",
                    letterIcon: "",
                    colorHex: "#E08D3C",
                    isCompleted: false,
                    detail: "2/3 cette semaine"
                ),
                WidgetHabitEntry(
                    id: UUID(),
                    name: "Méditation",
                    symbolName: "leaf.fill",
                    letterIcon: "",
                    colorHex: "#5B7CD6",
                    isCompleted: false,
                    detail: nil
                )
            ],
            week: WidgetWeekSummary(
                start: monday,
                completed: 6,
                expected: 14,
                days: days
            )
        )
    }()
}

/// Une habitude active, résumée pour le widget « Une habitude ».
///
/// Contrairement à `WidgetHabitEntry`, toutes les habitudes actives sont
/// listées, prévues aujourd'hui ou non, pour pouvoir être choisies dans la
/// configuration du widget.
struct WidgetHabitSummary: Codable, Identifiable, Hashable, Sendable {
    /// État d'un des sept derniers jours.
    enum DayState: Int, Codable, Hashable, Sendable {
        case notDue = 0
        case missed = 1
        case done = 2
    }

    let id: UUID
    let name: String
    let symbolName: String
    let letterIcon: String
    let colorHex: String
    let streak: Int
    let bestStreak: Int
    /// Unité courte de la série : « j », « sem. », « mois », « cycles ».
    let streakUnit: String
    /// Les sept derniers jours, aujourd'hui en dernier. Un jour d'aujourd'hui
    /// encore à faire est `missed`.
    let recentDays: [DayState]
}

/// Liste des habitudes actives, écrite par l'application à part de
/// l'instantané du jour, car son calcul est fait hors du fil principal.
enum WidgetCatalogStore {
    private static let key = "habitflow.widget.catalog.v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: HabitFlowShared.appGroupIdentifier) ?? .standard
    }

    static func load() -> [WidgetHabitSummary] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([WidgetHabitSummary].self, from: data)) ?? []
    }

    static func save(_ summaries: [WidgetHabitSummary]) {
        guard let data = try? JSONEncoder().encode(summaries) else { return }
        defaults.set(data, forKey: key)
    }
}

/// Lecture et écriture de l'instantané dans le stockage partagé.
enum WidgetSnapshotStore {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: HabitFlowShared.appGroupIdentifier) ?? .standard
    }

    static func load() -> WidgetSnapshot? {
        guard let data = defaults.data(forKey: HabitFlowShared.snapshotKey) else {
            return nil
        }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func save(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: HabitFlowShared.snapshotKey)
    }

    /// Reflète immédiatement un appui dans l'instantané, en attendant que
    /// l'application recalcule l'état réel.
    static func markToggled(_ habitID: UUID) {
        guard let snapshot = load() else { return }
        let habits = snapshot.habits.map { $0.id == habitID ? $0.toggled() : $0 }
        let completed = habits.filter(\.isCompleted).count
        save(
            WidgetSnapshot(
                generatedAt: .now,
                day: snapshot.day,
                completed: completed,
                due: snapshot.due,
                habits: habits,
                week: snapshot.week,
                streak: snapshot.streak,
                bestStreak: snapshot.bestStreak,
                workout: snapshot.workout
            )
        )
    }
}
