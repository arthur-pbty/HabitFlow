import Foundation
import SwiftData

enum ModelContainerFactory {
    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([Habit.self, HabitCompletion.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// En cas d'échec de migration ou de stockage, l'application démarre en
    /// mémoire plutôt que de planter brutalement. Les données existantes ne
    /// sont jamais supprimées par ce repli.
    static func makeWithFallback() -> ModelContainer {
        do {
            return try make()
        } catch {
            #if DEBUG
            print("SwiftData indisponible, repli en mémoire : \(error)")
            #endif
            do {
                return try make(inMemory: true)
            } catch {
                fatalError("Impossible de créer le stockage de secours : \(error)")
            }
        }
    }
}
