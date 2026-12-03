import Foundation

/// Constantes et modèles partagés entre l'application et l'extension widget.
///
/// L'application écrit un instantané léger de la journée dans un `UserDefaults`
/// de groupe. Le widget le lit sans ouvrir la base SwiftData, qui reste
/// strictement privée à l'application.
enum HabitFlowShared {
    /// Groupe d'applications déclaré dans les entitlements des deux cibles.
    static let appGroupIdentifier = "group.fr.arthurp.habitflow"
    /// Identifiant du widget « Aujourd'hui ».
    static let widgetKind = "HabitFlowTodayWidget"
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
}

/// Instantané de la journée, produit par l'application à chaque modification.
struct WidgetSnapshot: Codable, Hashable, Sendable {
    let generatedAt: Date
    let day: Date
    let completed: Int
    let due: Int
    let habits: [WidgetHabitEntry]

    var fraction: Double {
        guard due > 0 else { return 0 }
        return min(1, Double(completed) / Double(due))
    }

    static let placeholder = WidgetSnapshot(
        generatedAt: .now,
        day: Calendar.current.startOfDay(for: .now),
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
        ]
    )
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
}
