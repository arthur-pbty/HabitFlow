import Foundation
import SwiftData

enum ModelContainerFactory {
    /// Conteneur obtenu au démarrage, avec l'erreur éventuelle du stockage
    /// persistant.
    struct Loaded {
        let container: ModelContainer
        /// Erreur du stockage sur disque. Non `nil` signifie que l'app tourne
        /// sur un stockage de secours en mémoire.
        let persistentStoreError: (any Error)?

        var isUsingFallbackStore: Bool { persistentStoreError != nil }
    }

    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([Habit.self, HabitCompletion.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// En cas d'échec de migration ou de stockage, l'application démarre en
    /// mémoire plutôt que de planter. La base sur disque n'est jamais
    /// supprimée ; l'appelant doit signaler la situation à l'utilisateur et
    /// suspendre tout effet de bord (sauvegarde automatique, widget, rappels)
    /// qui écraserait des données réelles par un état vide.
    static func makeWithFallback() -> Loaded {
        do {
            return Loaded(container: try make(), persistentStoreError: nil)
        } catch {
            #if DEBUG
                print("SwiftData indisponible, repli en mémoire : \(error)")
            #endif
            do {
                return Loaded(container: try make(inMemory: true), persistentStoreError: error)
            } catch {
                // Un conteneur en mémoire ne peut échouer que si le schéma
                // lui-même est invalide : erreur de programmation.
                fatalError("Impossible de créer le stockage de secours : \(error)")
            }
        }
    }
}
