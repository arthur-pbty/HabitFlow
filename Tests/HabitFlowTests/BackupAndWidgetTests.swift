import Foundation
import SwiftData
import Testing

@testable import HabitFlow

@Suite(.serialized)
@MainActor
struct BackupAndWidgetTests {
    @Test("Une sauvegarde restitue les réglages ajoutés en 1.6, 1.7 et 1.8")
    func backupRoundTripKeepsRecentFields() throws {
        let calendar = Calendar.habitFlow
        let today = calendar.startOfDay(for: .now)
        let created = try #require(calendar.date(byAdding: .day, value: -10, to: today))
        // Seconde entière : le format ISO 8601 de la sauvegarde ne garde pas
        // les fractions de seconde.
        let relapse = try #require(calendar.date(byAdding: .hour, value: -30, to: today))

        let sourceContainer = try ModelContainerFactory.make(inMemory: true)
        let source = ModelContext(sourceContainer)
        let quit = Habit(name: "Tabac", createdAt: created, completionMode: .quit, quitRelapses: [relapse])
        let workout = Habit(
            name: "Gainage",
            createdAt: created,
            completionMode: .workout,
            reminderAdaptive: true,
            workoutWarmup: true,
            workoutCooldown: true,
            nextHabitID: quit.id,
            timeWindow: HabitTimeWindow(startMinutes: 360, endMinutes: 480)
        )
        let limit = Habit(
            name: "Café",
            createdAt: created,
            completionMode: .limit,
            quantityGoal: 2,
            quantityUnit: "cafés"
        )
        for habit in [quit, workout, limit] {
            source.insert(habit)
        }
        try source.save()

        let defaults = try #require(UserDefaults(suiteName: "habitflow.tests.backup.\(UUID().uuidString)"))
        let backup = BackupService.makeBackup(
            habits: [quit, workout, limit],
            preferences: PreferencesStore(defaults: defaults)
        )
        let decoded = try BackupService.decode(BackupService.encode(backup))

        let targetContainer = try ModelContainerFactory.make(inMemory: true)
        let target = ModelContext(targetContainer)
        let restored = try BackupService.restore(decoded, context: target)
        let byName = Dictionary(uniqueKeysWithValues: restored.map { ($0.name, $0) })

        #expect(restored.count == 3)
        #expect(byName["Tabac"]?.completionMode == .quit)
        #expect(byName["Tabac"]?.quitRelapses == [relapse])
        #expect(byName["Gainage"]?.workoutWarmup == true)
        #expect(byName["Gainage"]?.workoutCooldown == true)
        #expect(byName["Gainage"]?.reminderAdaptive == true)
        #expect(byName["Gainage"]?.nextHabitID == quit.id)
        #expect(byName["Gainage"]?.timeWindow == HabitTimeWindow(startMinutes: 360, endMinutes: 480))
        #expect(byName["Café"]?.completionMode == .limit)
        #expect(byName["Café"]?.quantityGoal == 2)
        #expect(byName["Café"]?.quantityUnit == "cafés")
    }

    @Test("L'affichage immédiat du widget suit l'action réelle de l'appui")
    func widgetToggleMatchesTapAction() {
        func entry(_ mode: String?, completed: Bool) -> WidgetHabitEntry {
            WidgetHabitEntry(
                id: UUID(),
                name: "Habitude",
                symbolName: "star",
                letterIcon: "",
                colorHex: "#3E9C7A",
                isCompleted: completed,
                detail: nil,
                mode: mode
            )
        }

        // Instantané d'avant 1.4.0 (sans mode) et habitude simple : bascule.
        #expect(entry(nil, completed: false).toggled().isCompleted)
        #expect(!entry("simple", completed: true).toggled().isCompleted)
        // « À arrêter » : validée par l'appui, jamais décochée.
        #expect(entry("quit", completed: false).toggled().isCompleted)
        #expect(entry("quit", completed: true).toggled().isCompleted)
        // Les modes progressifs gardent leur état jusqu'au rechargement.
        #expect(!entry("limit", completed: false).toggled().isCompleted)
        #expect(entry("limit", completed: true).toggled().isCompleted)
        #expect(entry("quantity", completed: true).toggled().isCompleted)
        #expect(!entry("workout", completed: false).toggled().isCompleted)
    }
}
