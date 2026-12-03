import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Configuration

/// Habitude proposée dans la configuration du widget « Une habitude ».
///
/// Lue depuis la liste partagée écrite par l'application : l'extension n'a
/// pas accès à la base SwiftData.
struct WidgetHabitChoice: AppEntity, Identifiable, Hashable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Habitude")
    static let defaultQuery = WidgetHabitChoiceQuery()

    let id: UUID
    let name: String
    let symbolName: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbolName))
    }

    init(summary: WidgetHabitSummary) {
        id = summary.id
        name = summary.name
        symbolName = summary.symbolName
    }
}

struct WidgetHabitChoiceQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [WidgetHabitChoice] {
        let wanted = Set(identifiers)
        return WidgetCatalogStore.load().filter { wanted.contains($0.id) }.map(WidgetHabitChoice.init(summary:))
    }

    func suggestedEntities() async throws -> [WidgetHabitChoice] {
        WidgetCatalogStore.load().map(WidgetHabitChoice.init(summary:))
    }

    func defaultResult() async -> WidgetHabitChoice? {
        WidgetCatalogStore.load().first.map(WidgetHabitChoice.init(summary:))
    }
}

struct SingleHabitConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choisir une habitude"
    static let description = IntentDescription("L'habitude suivie par ce widget.")

    @Parameter(title: "Habitude")
    var habit: WidgetHabitChoice?

    init() {}
}

// MARK: - Chronologie

struct SingleHabitEntry: TimelineEntry {
    let date: Date
    let summary: WidgetHabitSummary?
    /// État du jour si l'habitude est prévue aujourd'hui.
    let today: WidgetHabitEntry?
    /// Aucune habitude n'a encore été créée (ou l'app n'a jamais été ouverte).
    let isCatalogEmpty: Bool

    static let placeholder = SingleHabitEntry(
        date: .now,
        summary: WidgetHabitSummary(
            id: UUID(),
            name: "Lecture",
            symbolName: "book.fill",
            letterIcon: "",
            colorHex: "#3E9C7A",
            streak: 12,
            bestStreak: 21,
            streakUnit: "j",
            recentDays: [.done, .done, .missed, .done, .done, .done, .missed]
        ),
        today: nil,
        isCatalogEmpty: false
    )
}

struct SingleHabitProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SingleHabitEntry {
        .placeholder
    }

    func snapshot(for configuration: SingleHabitConfigurationIntent, in context: Context) async -> SingleHabitEntry {
        let current = makeEntry(for: configuration)
        return context.isPreview && current.summary == nil ? .placeholder : current
    }

    func timeline(for configuration: SingleHabitConfigurationIntent, in context: Context) async -> Timeline<SingleHabitEntry> {
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1_800)
        return Timeline(entries: [makeEntry(for: configuration)], policy: .after(refresh))
    }

    private func makeEntry(for configuration: SingleHabitConfigurationIntent) -> SingleHabitEntry {
        let catalog = WidgetCatalogStore.load()
        let summary =
            configuration.habit.flatMap { choice in catalog.first { $0.id == choice.id } }
            ?? (configuration.habit == nil ? catalog.first : nil)
        let today = summary.flatMap { summary in
            WidgetSnapshotStore.load()?.habits.first { $0.id == summary.id }
        }
        return SingleHabitEntry(date: .now, summary: summary, today: today, isCatalogEmpty: catalog.isEmpty)
    }
}

// MARK: - Widget

/// Une seule habitude : sa série, ses sept derniers jours et, si elle est
/// prévue aujourd'hui, le bouton pour la valider.
struct SingleHabitWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: HabitFlowShared.singleHabitWidgetKind,
            intent: SingleHabitConfigurationIntent.self,
            provider: SingleHabitProvider()
        ) { entry in
            SingleHabitWidgetView(entry: entry)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .configurationDisplayName("Une habitude")
        .description("Une habitude choisie : sa série et sa validation en un appui.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct SingleHabitWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SingleHabitEntry

    var body: some View {
        Group {
            if let summary = entry.summary {
                content(for: summary)
                    .widgetURL(URL(string: "\(HabitFlowShared.deepLinkScheme)://habit/\(summary.id.uuidString)"))
            } else {
                emptyState
                    .widgetURL(URL(string: "\(HabitFlowShared.deepLinkScheme)://today"))
            }
        }
        .containerBackground(for: .widget) {
            if family == .systemSmall {
                Color(.systemBackground)
            } else {
                AccessoryWidgetBackground()
            }
        }
    }

    @ViewBuilder
    private func content(for summary: WidgetHabitSummary) -> some View {
        let tint = Color(widgetHex: summary.colorHex)
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: isDone ? "checkmark" : summary.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(summary.streak)")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                }
            }
            .widgetAccentable()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(summary.name), série de \(summary.streak) \(summary.streakUnit)\(isDone ? ", faite aujourd'hui" : "")")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(summary.name, systemImage: summary.symbolName)
                    .font(.headline)
                    .lineLimit(1)
                    .widgetAccentable()
                Text("Série : \(summary.streak) \(summary.streakUnit) · record \(summary.bestStreak)")
                    .font(.caption)
                    .lineLimit(1)
                Text(todayLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    icon(for: summary, tint: tint)
                    Spacer(minLength: 4)
                    toggleButton(tint: tint)
                }
                Spacer(minLength: 6)
                Text(summary.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(summary.streak)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(summary.streakUnit)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Série de \(summary.streak) \(summary.streakUnit)")
                recentDays(summary.recentDays, tint: tint)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private var isDone: Bool { entry.today?.isCompleted ?? (entry.summary?.recentDays.last == .done) }

    private var todayLabel: String {
        guard let today = entry.today else {
            return isDone ? "Faite aujourd'hui" : "Pas prévue aujourd'hui"
        }
        if today.isCompleted { return "Faite aujourd'hui" }
        return today.detail ?? "À faire aujourd'hui"
    }

    private func icon(for summary: WidgetHabitSummary, tint: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.16))
            if summary.letterIcon.isEmpty {
                Image(systemName: summary.symbolName)
                    .font(.system(size: 17, weight: .semibold))
            } else {
                Text(summary.letterIcon)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
            }
        }
        .foregroundStyle(tint)
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func toggleButton(tint: Color) -> some View {
        if let today = entry.today {
            Button(intent: ToggleHabitWidgetIntent(habitID: today.id)) {
                ZStack {
                    Circle()
                        .stroke(tint.opacity(today.isCompleted ? 0 : 0.35), lineWidth: 2.5)
                    if today.isCompleted {
                        Circle().fill(tint)
                        Image(systemName: "checkmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Circle()
                            .trim(from: 0, to: today.progress ?? 0)
                            .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: actionSymbol(for: today))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(tint)
                    }
                }
                .frame(width: 36, height: 36)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(today.isCompleted ? "Annuler \(today.name)" : "Valider \(today.name)")
        } else {
            Text("Repos")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
    }

    private func actionSymbol(for today: WidgetHabitEntry) -> String {
        if today.isQuantity { return "plus" }
        if today.isWorkout { return "forward.fill" }
        if today.isTimer { return (today.isRunning ?? false) ? "pause.fill" : "play.fill" }
        return "checkmark"
    }

    private func recentDays(_ days: [WidgetHabitSummary.DayState], tint: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, state in
                Capsule()
                    .fill(color(for: state, tint: tint))
                    .frame(height: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(days.filter { $0 == .done }.count) jours faits sur les 7 derniers")
    }

    private func color(for state: WidgetHabitSummary.DayState, tint: Color) -> Color {
        switch state {
        case .done: tint
        case .missed: Color.primary.opacity(0.12)
        case .notDue: Color.primary.opacity(0.04)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "square.dashed")
                .font(.title3)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(entry.isCatalogEmpty ? "Ouvrez HabitFlow" : "Habitude introuvable")
                .font(.subheadline.weight(.semibold))
            Text(entry.isCatalogEmpty ? "pour afficher vos habitudes." : "Touchez longuement pour en choisir une.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
