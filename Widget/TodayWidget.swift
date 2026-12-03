import AppIntents
import Foundation
import SwiftUI
import WidgetKit

struct TodayWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct TodayWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayWidgetEntry {
        TodayWidgetEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (TodayWidgetEntry) -> Void
    ) {
        let snapshot = WidgetSnapshotStore.load() ?? .placeholder
        completion(TodayWidgetEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<TodayWidgetEntry>) -> Void
    ) {
        let snapshot = WidgetSnapshotStore.load() ?? .placeholder
        let entry = TodayWidgetEntry(date: .now, snapshot: snapshot)
        let refresh =
            Calendar.current.date(byAdding: .minute, value: 30, to: .now)
            ?? .now.addingTimeInterval(1_800)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: HabitFlowShared.widgetKind,
            provider: TodayWidgetProvider()
        ) { entry in
            TodayWidgetView(entry: entry)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .configurationDisplayName("Aujourd'hui")
        .description("Vos habitudes du jour : touchez le cercle pour valider sans ouvrir l'app.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family

    let entry: TodayWidgetEntry

    private var snapshot: WidgetSnapshot { entry.snapshot }

    /// Couleur d'accent de l'application, reprise sans dépendre du catalogue
    /// d'assets de la cible principale.
    private var accent: Color {
        Color(red: 0.243, green: 0.612, blue: 0.478)
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                compactLayout
            case .accessoryCircular:
                accessoryCircular
            case .accessoryRectangular:
                accessoryRectangular
            case .accessoryInline:
                accessoryInline
            default:
                fullLayout
            }
        }
        .containerBackground(for: .widget) {
            if family == .accessoryCircular
                || family == .accessoryRectangular
                || family == .accessoryInline
            {
                AccessoryWidgetBackground()
            } else {
                Color(.systemBackground)
            }
        }
    }

    // MARK: - Écran verrouillé

    private var accessoryCircular: some View {
        Gauge(value: snapshot.fraction) {
            Image(systemName: snapshot.due == 0 ? "moon.zzz.fill" : "checkmark.circle.fill")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(accent)
        .widgetURL(URL(string: "\(HabitFlowShared.deepLinkScheme)://today"))
        .accessibilityLabel("Progression du jour")
        .accessibilityValue("\(snapshot.completed) sur \(snapshot.due)")
    }

    private var accessoryRectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Aujourd'hui")
                .font(.headline)
                .widgetAccentable()
            Text(
                snapshot.due == 0
                    ? "Aucune habitude prévue"
                    : "\(snapshot.completed)/\(snapshot.due) validées"
            )
            .font(.caption)
            if let next = snapshot.nextHabit {
                Label(next.name, systemImage: next.symbolName)
                    .font(.caption2)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(URL(string: "\(HabitFlowShared.deepLinkScheme)://today"))
    }

    private var accessoryInline: some View {
        Text(
            snapshot.due == 0
                ? "HabitFlow · repos"
                : "HabitFlow · \(snapshot.completed)/\(snapshot.due) aujourd'hui"
        )
    }

    private var compactLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            progressRing
                .frame(width: 62, height: 62)

            Text(snapshot.due == 0 ? "Repos" : "\(snapshot.completed)/\(snapshot.due)")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()

            Text(snapshot.due == 0 ? "Aucune habitude prévue" : "habitudes validées")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "\(HabitFlowShared.deepLinkScheme)://today"))
    }

    private var fullLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Aujourd'hui")
                        .font(.headline)
                    Text(entry.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                Text("\(snapshot.completed)/\(snapshot.due)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(snapshot.fraction >= 1 ? accent : Color.primary)
            }

            if snapshot.habits.isEmpty {
                Text("Rien de prévu aujourd'hui. Profitez-en.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 5) {
                    ForEach(snapshot.habits.prefix(4)) { habit in
                        HabitWidgetRow(habit: habit)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "\(HabitFlowShared.deepLinkScheme)://today"))
    }

    private var progressRing: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: 6)
            Circle()
                .trim(from: 0, to: snapshot.fraction)
                .stroke(
                    accent,
                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text("\(Int((snapshot.fraction * 100).rounded()))%")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .monospacedDigit()
        }
    }
}

private struct HabitWidgetRow: View {
    let habit: WidgetHabitEntry

    private var link: URL? {
        URL(string: "\(HabitFlowShared.deepLinkScheme)://habit/\(habit.id.uuidString)")
    }

    private var tint: Color { Color(widgetHex: habit.colorHex) }

    var body: some View {
        HStack(spacing: 7) {
            Button(intent: ToggleHabitWidgetIntent(habitID: habit.id)) {
                actionIcon
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityAction)

            Link(destination: link ?? URL(string: "\(HabitFlowShared.deepLinkScheme)://today")!) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(habit.name)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .strikethrough(habit.isCompleted, color: .secondary)
                        if let detail = habit.detail {
                            Text(detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .tint(.primary)
        }
    }

    @ViewBuilder
    private var actionIcon: some View {
        if habit.isCompleted {
            Image(systemName: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(tint)
        } else if habit.isQuantity || habit.isTimer || habit.isWorkout {
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.35), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: habit.progress ?? 0)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(
                    systemName: habit.isQuantity
                        ? "plus"
                        : habit.isWorkout
                            ? "forward.fill"
                            : ((habit.isRunning ?? false) ? "pause.fill" : "play.fill")
                )
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(tint)
            }
            .frame(width: 17, height: 17)
        } else {
            Image(systemName: "circle")
                .font(.callout)
                .foregroundStyle(Color.secondary)
        }
    }

    private var accessibilityAction: String {
        if habit.isCompleted { return "Annuler \(habit.name)" }
        if habit.isQuantity { return "Ajouter à \(habit.name)" }
        if habit.isWorkout { return "Exercice suivant de \(habit.name)" }
        if habit.isTimer {
            return (habit.isRunning ?? false)
                ? "Mettre en pause \(habit.name)"
                : "Démarrer \(habit.name)"
        }
        return "Valider \(habit.name)"
    }
}

extension Color {
    /// Version widget de la conversion hexadécimale, sans dépendre du design
    /// system de l'application.
    init(widgetHex: String) {
        var value = widgetHex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }

        var parsed: UInt64 = 0
        Scanner(string: value).scanHexInt64(&parsed)

        let red = Double((parsed >> 16) & 0xFF) / 255
        let green = Double((parsed >> 8) & 0xFF) / 255
        let blue = Double(parsed & 0xFF) / 255

        if value.count == 6 {
            self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
        } else {
            self.init(.sRGB, red: 0.24, green: 0.61, blue: 0.48, opacity: 1)
        }
    }
}
