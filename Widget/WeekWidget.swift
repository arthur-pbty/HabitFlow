import Foundation
import SwiftUI
import WidgetKit

struct WeekWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct WeekWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekWidgetEntry {
        WeekWidgetEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (WeekWidgetEntry) -> Void
    ) {
        let snapshot = WidgetSnapshotStore.load() ?? .placeholder
        completion(WeekWidgetEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<WeekWidgetEntry>) -> Void
    ) {
        let snapshot = WidgetSnapshotStore.load() ?? .placeholder
        let entry = WeekWidgetEntry(date: .now, snapshot: snapshot)
        let refresh =
            Calendar.current.date(byAdding: .minute, value: 30, to: .now)
            ?? .now.addingTimeInterval(1_800)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: HabitFlowShared.weekWidgetKind,
            provider: WeekWidgetProvider()
        ) { entry in
            WeekWidgetView(entry: entry)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .configurationDisplayName("Semaine")
        .description("La progression de vos habitudes sur les sept jours de la semaine.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct WeekWidgetView: View {
    @Environment(\.widgetFamily) private var family

    let entry: WeekWidgetEntry

    private var week: WidgetWeekSummary? {
        entry.snapshot.week
    }

    private var accent: Color {
        Color(red: 0.243, green: 0.612, blue: 0.478)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if let week {
                weekBars(week)

                if family == .systemLarge {
                    Divider()
                    details(week)
                }
            } else {
                Text("Ouvrez HabitFlow pour synchroniser votre semaine.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) {
            Color(.systemBackground)
        }
        .widgetURL(URL(string: "\(HabitFlowShared.deepLinkScheme)://today"))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Cette semaine")
                    .font(.headline)
                if let week {
                    Text(
                        "\(week.start.formatted(.dateTime.day().month(.abbreviated))) – "
                            + "\(weekEnd(for: week).formatted(.dateTime.day().month(.abbreviated)))"
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if let week {
                Text("\(week.completed)/\(week.expected)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(week.fraction >= 1 ? accent : Color.primary)
                Text("\(Int((week.fraction * 100).rounded())) %")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func weekBars(_ week: WidgetWeekSummary) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(week.days) { day in
                VStack(spacing: 4) {
                    Spacer(minLength: 0)

                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(barColor(for: day))
                        .frame(height: barHeight(for: day))

                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption2.weight(day.date == entry.snapshot.day ? .bold : .regular))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    day.date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
                )
                .accessibilityValue(
                    day.isFuture
                        ? "À venir"
                        : "\(day.completed) sur \(day.expected)"
                )
            }
        }
        .frame(height: family == .systemLarge ? 96 : 68)
    }

    private func details(_ week: WidgetWeekSummary) -> some View {
        HStack(spacing: 18) {
            detailItem(title: "Validations", value: "\(week.completed)")
            detailItem(title: "Occasions", value: "\(week.expected)")
            detailItem(title: "Réussite", value: "\(Int((week.fraction * 100).rounded())) %")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detailItem(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }

    private func weekEnd(for week: WidgetWeekSummary) -> Date {
        Calendar.current.date(byAdding: .day, value: 6, to: week.start) ?? week.start
    }

    private func barHeight(for day: WidgetDayEntry) -> CGFloat {
        guard !day.isFuture else { return 3 }
        let maximumHeight: CGFloat = family == .systemLarge ? 70 : 46
        guard day.expected > 0 else { return 3 }
        return max(4, maximumHeight * day.fraction)
    }

    private func barColor(for day: WidgetDayEntry) -> Color {
        if day.isFuture { return Color.primary.opacity(0.06) }
        guard day.expected > 0 else { return Color.primary.opacity(0.10) }
        return day.fraction >= 1 ? accent : accent.opacity(0.35)
    }
}
