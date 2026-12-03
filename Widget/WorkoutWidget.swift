import AppIntents
import SwiftUI
import WidgetKit

/// Séance du jour en grand : la liste des exercices, le suivant mis en
/// avant et validable d'un appui.
struct WorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: HabitFlowShared.workoutWidgetKind,
            provider: TodayWidgetProvider()
        ) { entry in
            WorkoutWidgetView(workout: entry.snapshot.workout)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .configurationDisplayName("Séance")
        .description("La séance du jour : touchez le bouton pour valider l'exercice suivant.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct WorkoutWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let workout: WidgetWorkout?

    var body: some View {
        Group {
            if let workout {
                content(workout)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.title)
                        .foregroundStyle(.secondary)
                    Text("Pas de séance aujourd'hui")
                        .font(.subheadline.weight(.semibold))
                    Text("Créez une habitude « Séance » dans HabitFlow.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .containerBackground(for: .widget) {
            Color(.systemBackground)
        }
    }

    private func content(_ workout: WidgetWorkout) -> some View {
        let tint = Color(widgetHex: workout.colorHex)
        let limit = family == .systemLarge ? 9 : 3
        let visible = visibleItems(workout, limit: limit)
        return VStack(alignment: .leading, spacing: family == .systemLarge ? 10 : 6) {
            HStack(spacing: 8) {
                Image(systemName: workout.symbolName)
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 0) {
                    Text(workout.name)
                        .font(.headline)
                        .lineLimit(1)
                    if let routine = workout.routineName {
                        Text(routine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 6)
                Text("\(workout.done)/\(workout.total)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(tint)
            }

            ProgressView(value: workout.fraction)
                .tint(tint)

            ForEach(visible) { item in
                HStack(spacing: 8) {
                    Image(systemName: item.isDone ? "checkmark.circle.fill" : (item.isNext ? "arrow.right.circle.fill" : "circle"))
                        .foregroundStyle(item.isDone || item.isNext ? tint : Color.secondary)
                    Text(item.name)
                        .font(item.isNext ? .subheadline.weight(.bold) : .subheadline)
                        .strikethrough(item.isDone, color: .secondary)
                        .foregroundStyle(item.isDone ? .secondary : .primary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(item.amount)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if workout.isFinished {
                Label("Séance terminée", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
            } else {
                Button(intent: ToggleHabitWidgetIntent(habitID: workout.habitID)) {
                    Label("Exercice fait", systemImage: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(tint, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Fenêtre d'exercices autour du suivant, pour qu'il reste visible.
    private func visibleItems(_ workout: WidgetWorkout, limit: Int) -> [WidgetWorkoutItem] {
        guard workout.items.count > limit else { return workout.items }
        let nextIndex = workout.items.firstIndex(where: \.isNext) ?? 0
        let start = min(max(0, nextIndex - 1), workout.items.count - limit)
        return Array(workout.items[start..<(start + limit)])
    }
}
