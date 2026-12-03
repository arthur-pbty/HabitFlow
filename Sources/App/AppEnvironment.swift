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

    private init() {
        container = ModelContainerFactory.makeWithFallback()
    }
}
