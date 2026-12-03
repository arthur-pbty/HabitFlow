import SwiftUI
import WidgetKit

/// Série en cours : 🔥 12 sur l'écran verrouillé ou l'écran d'accueil.
struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: HabitFlowShared.streakWidgetKind,
            provider: TodayWidgetProvider()
        ) { entry in
            StreakWidgetView(snapshot: entry.snapshot)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .configurationDisplayName("Série")
        .description("Votre série de jours réussis, en un coup d'œil.")
        .supportedFamilies([
            .systemSmall,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot

    private var streak: Int { snapshot.streak ?? 0 }
    private var best: Int { max(snapshot.bestStreak ?? 0, streak) }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 14, weight: .semibold))
                        Text("\(streak)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                    }
                }
                .widgetAccentable()
                .accessibilityLabel("Série de \(streak) jours")
            case .accessoryInline:
                Label("\(streak) j de série", systemImage: "flame.fill")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Label("\(streak) j de série", systemImage: "flame.fill")
                        .font(.headline)
                        .widgetAccentable()
                    Text("Aujourd'hui : \(snapshot.completed)/\(snapshot.due)")
                        .font(.caption)
                    Text("Record : \(best) j")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "flame.fill")
                        .font(.title2)
                        .foregroundStyle(WidgetPalette.ember)
                    Spacer(minLength: 0)
                    Text("\(streak)")
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                    Text(streak == 1 ? "jour de série" : "jours de série")
                        .font(.subheadline.weight(.semibold))
                    Text("Record : \(best) j")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) {
            WidgetPalette.surface
        }
    }
}
