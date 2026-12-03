import ActivityKit
import Foundation

/// Attributs statiques de la Live Activity du minuteur.
///
/// Le type est partagé par l'application (qui pilote l'activité) et par
/// l'extension widget (qui dessine le contenu du Dynamic Island et de l'écran
/// verrouillé).
struct HabitTimerAttributes: ActivityAttributes {
    /// État dynamique mis à jour au démarrage, à la pause et à la reprise.
    struct ContentState: Codable, Hashable, Sendable {
        /// Instant de départ recalé sur le temps déjà cumulé, pour que le
        /// minuteur du Dynamic Island s'anime sans mise à jour par seconde.
        var startedAt: Date
        /// Temps cumulé au moment de la dernière mise à jour, en secondes.
        var elapsedSeconds: Int
        /// Temps total visé pour la période, en secondes.
        var goalSeconds: Int
        var isRunning: Bool
    }

    let habitID: UUID
    let habitName: String
    let symbolName: String
    let colorHex: String
}
