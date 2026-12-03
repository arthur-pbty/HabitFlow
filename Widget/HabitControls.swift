import AppIntents
import SwiftUI
import WidgetKit

/// Valeur affichée par le contrôle « Prochaine habitude ».
struct NextHabitControlValue: Codable, Hashable, Sendable {
    var id: UUID?
    var name: String
    var symbolName: String

    static let none = NextHabitControlValue(id: nil, name: "Tout est fait", symbolName: "checkmark.circle.fill")
}

@available(iOS 18.0, *)
struct NextHabitControlProvider: ControlValueProvider {
    var previewValue: NextHabitControlValue {
        NextHabitControlValue(id: nil, name: "Lecture", symbolName: "book.fill")
    }

    func currentValue() async throws -> NextHabitControlValue {
        guard let snapshot = WidgetSnapshotStore.load(),
              Calendar.current.isDateInToday(snapshot.day),
              let next = snapshot.habits.first(where: { !$0.isCompleted && $0.mode != "quit" })
        else { return .none }
        return NextHabitControlValue(id: next.id, name: next.name, symbolName: next.symbolName)
    }
}

/// Centre de contrôle / bouton Action : valide (ou fait progresser) la
/// prochaine habitude du jour.
@available(iOS 18.0, *)
struct NextHabitControl: ControlWidget {
    private static let placeholderID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: HabitFlowShared.nextHabitControlKind,
            provider: NextHabitControlProvider()
        ) { value in
            ControlWidgetButton(action: ToggleHabitWidgetIntent(habitID: value.id ?? Self.placeholderID)) {
                Label(value.name, systemImage: value.symbolName)
            }
        }
        .displayName("Prochaine habitude")
        .description("Valide la prochaine habitude du jour d'un geste.")
    }
}

/// Centre de contrôle / bouton Action : lance la séance du jour.
@available(iOS 18.0, *)
struct StartWorkoutControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: HabitFlowShared.workoutControlKind) {
            ControlWidgetButton(action: OpenWorkoutControlIntent()) {
                Label("Séance", systemImage: "figure.strengthtraining.traditional")
            }
        }
        .displayName("Lancer la séance")
        .description("Ouvre la séance guidée du jour.")
    }
}
