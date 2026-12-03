import ActivityKit
import Foundation

/// Live Activity d'une séance : exercice en cours, repos et bouton « Fait »
/// sur l'écran verrouillé et dans le Dynamic Island.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var exerciseName: String
        /// « 20 rép. », « 45 s », « max »…
        var amount: String
        /// « Série 2/3 » ou « Échauffement », vide sinon.
        var detail: String
        var stepIndex: Int
        var stepCount: Int
        /// Fin du repos en cours, `nil` hors repos.
        var restEndsAt: Date?
        var nextName: String?
    }

    let habitID: UUID
    let habitName: String
    let symbolName: String
    let colorHex: String
}
