import Foundation
import SwiftData
import WidgetKit

/// Produit l'instantané du widget « Aujourd'hui » et demande son rafraîchissement.
@MainActor
enum WidgetUpdater {
    static func snapshot(for habits: [Habit], now: Date = .now) -> WidgetSnapshot {
        let calendar = Calendar.habitFlow
        let day = calendar.startOfDay(for: now)
        let active = habits
            .filter { !$0.isPaused }
            .sorted { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder {
                    return lhs.sortOrder < rhs.sortOrder
                }
                return lhs.createdAt < rhs.createdAt
            }
        let due = active.filter { $0.isDue(on: now, now: now) }

        let entries = due.map { habit in
            WidgetHabitEntry(
                id: habit.id,
                name: habit.name,
                symbolName: habit.symbolName,
                letterIcon: habit.displayLetter,
                colorHex: habit.colorHex,
                isCompleted: habit.isCompleted(on: now, calendar: calendar),
                detail: detail(for: habit, on: now, calendar: calendar)
            )
        }
        let completed = due.filter { $0.isCompleted(on: now, calendar: calendar) }.count

        return WidgetSnapshot(
            generatedAt: now,
            day: day,
            completed: completed,
            due: due.count,
            habits: entries
        )
    }

    static func refresh(habits: [Habit], now: Date = .now) {
        WidgetSnapshotStore.save(snapshot(for: habits, now: now))
        WidgetCenter.shared.reloadTimelines(ofKind: HabitFlowShared.widgetKind)
    }

    static func refresh(context: ModelContext, now: Date = .now) {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        refresh(habits: habits, now: now)
    }

    private static func detail(
        for habit: Habit,
        on date: Date,
        calendar: Calendar
    ) -> String? {
        if habit.frequency.usesPeriodTarget {
            let count = habit.periodCompletionCount(containing: date, calendar: calendar)
            return "\(count)/\(habit.effectivePeriodTarget) \(periodLabel(for: habit))"
        }
        let target = habit.clampedDailyTarget
        guard target > 1 else { return nil }
        let count = habit.completionCount(on: date, calendar: calendar)
        return "\(count)/\(target) aujourd'hui"
    }

    private static func periodLabel(for habit: Habit) -> String {
        switch habit.frequency {
        case .weekly:
            return "cette semaine"
        case .everyNWeeks:
            return "sur ce cycle"
        case .monthly:
            return "ce mois-ci"
        case .daily, .specificDays:
            return "aujourd'hui"
        }
    }
}
