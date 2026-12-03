import Foundation
import Observation

/// Suit les badges débloqués et présente une célébration pour chaque nouveau.
@MainActor
@Observable
final class AchievementCenter {
    static let shared = AchievementCenter()

    /// Badge en cours de célébration, présenté par `RootView`.
    var celebrating: Achievement?

    @ObservationIgnored private var queue: [Achievement] = []
    @ObservationIgnored private let defaults: UserDefaults
    private static let unlockedKey = "habitflow.achievements.unlocked"

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Identifiants déjà débloqués et mémorisés.
    var unlockedIDs: Set<String> {
        Set(defaults.stringArray(forKey: Self.unlockedKey) ?? [])
    }

    /// Recalcule les badges et met en file les nouveaux.
    ///
    /// Au tout premier calcul (mise à jour depuis une version sans badges),
    /// les badges déjà mérités sont enregistrés sans célébration, pour ne pas
    /// afficher une avalanche de félicitations.
    func evaluate(habits: [Habit], now: Date = .now) {
        let journalEntries = habits.reduce(0) { $0 + $1.journalEntryCount }
        let unlocked = AchievementCalculator().unlockedIDs(
            habits: habits.map(\.snapshot),
            journalEntries: journalEntries,
            now: now
        )

        guard defaults.object(forKey: Self.unlockedKey) != nil else {
            defaults.set(Array(unlocked).sorted(), forKey: Self.unlockedKey)
            return
        }

        let known = unlockedIDs
        let fresh = unlocked.subtracting(known)
        guard !fresh.isEmpty else { return }

        defaults.set(Array(known.union(fresh)).sorted(), forKey: Self.unlockedKey)
        let achievements = AchievementCatalog.all.filter { fresh.contains($0.id) }
        queue.append(contentsOf: achievements)
        presentNextIfNeeded()
    }

    /// À appeler lorsque la célébration affichée est fermée.
    func dismissCurrent() {
        celebrating = nil
        presentNextIfNeeded()
    }

    func reset() {
        defaults.removeObject(forKey: Self.unlockedKey)
        queue.removeAll()
        celebrating = nil
    }

    private func presentNextIfNeeded() {
        guard celebrating == nil, !queue.isEmpty else { return }
        celebrating = queue.removeFirst()
    }
}
