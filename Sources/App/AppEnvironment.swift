import Foundation
import SwiftData

/// Environnement partagé par l'application et les gestionnaires système.
///
/// Le délégué d'application et le routeur de notifications ont besoin du même
/// conteneur SwiftData que l'interface, y compris lorsqu'une action de
/// notification réveille l'application en arrière-plan.
@MainActor
final class AppEnvironment {
    static let shared = AppEnvironment()

    let container: ModelContainer

    /// Vrai si la base sur disque n'a pas pu être ouverte : l'app affiche
    /// alors un stockage vide en mémoire, qui ne doit rien écraser.
    let isUsingFallbackStore: Bool

    private init() {
        let loaded = ModelContainerFactory.makeWithFallback()
        container = loaded.container
        isUsingFallbackStore = loaded.isUsingFallbackStore
    }
}
