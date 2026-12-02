import Foundation
import SwiftData

@Model
final class Habit {
    @Attribute(.unique) var id: UUID
    var name: String
    var details: String
    var symbolName: String
    var colorHex: String
    var createdAt: Date
    var updatedAt: Date
    var sortOrder: Int

    var frequencyRawValue: String
    var weekdaysMask: Int
    var timesPerWeek: Int
    var goal: String

    var reminderEnabled: Bool
    var reminderHour: Int
    var reminderMinute: Int

    /// Date de mise en pause, `nil` si l'habitude est active.
    var pausedAt: Date?

    /// Jours passés en pause, encodés en JSON pour rester compatibles avec
    /// toutes les versions de SwiftData.
    var pausedDaysData: Data?

    @Relationship(deleteRule: .cascade, inverse: \HabitCompletion.habit)
    var completions: [HabitCompletion] = []

    init(
        id: UUID = UUID(),
        name: String,
        details: String = "",
        symbolName: String = "figure.walk",
        colorHex: String = "#3E9C7A",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        sortOrder: Int = 0,
        frequency: HabitFrequency = .daily,
        weekdays: Set<Weekday> = Set(Weekday.allCases),
        timesPerWeek: Int = 3,
        goal: String = "",
        reminderEnabled: Bool = false,
        reminderHour: Int = 9,
        reminderMinute: Int = 0,
        pausedAt: Date? = nil,
        pausedDays: Set<Date> = []
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.sortOrder = sortOrder
        self.frequencyRawValue = frequency.rawValue
        self.weekdaysMask = weekdays.reduce(0) { $0 | (1 << $1.rawValue) }
        self.timesPerWeek = min(max(timesPerWeek, 1), 7)
        self.goal = goal
        self.reminderEnabled = reminderEnabled
        self.reminderHour = reminderHour
        self.reminderMinute = reminderMinute
        self.pausedAt = pausedAt
        self.pausedDaysData = Self.encodePausedDays(pausedDays)
    }
}

extension Habit {
    var frequency: HabitFrequency {
        get { HabitFrequency(rawValue: frequencyRawValue) ?? .daily }
        set { frequencyRawValue = newValue.rawValue }
    }

    var weekdays: Set<Weekday> {
        get {
            Set(Weekday.allCases.filter { weekdaysMask & (1 << $0.rawValue) != 0 })
        }
        set {
            weekdaysMask = newValue.reduce(0) { $0 | (1 << $1.rawValue) }
        }
    }

    var isPaused: Bool { pausedAt != nil }

    /// Tous les jours passés en pause, y compris les pauses terminées.
    var pausedDays: Set<Date> {
        get {
            guard let pausedDaysData,
                  let dates = try? JSONDecoder().decode([Date].self, from: pausedDaysData)
            else { return [] }
            return Set(dates.map { Calendar.habitFlow.startOfDay(for: $0) })
        }
        set {
            pausedDaysData = Self.encodePausedDays(newValue)
        }
    }

    /// Mémorise la journée de pause pour qu'elle reste exclue des
    /// statistiques même après une réactivation.
    func registerPause(on date: Date, calendar: Calendar = .habitFlow) {
        var days = pausedDays
        days.insert(calendar.startOfDay(for: date))
        pausedDays = days
    }

    private static func encodePausedDays(_ days: Set<Date>) -> Data? {
        let calendar = Calendar.habitFlow
        let normalized = days.map { calendar.startOfDay(for: $0) }.sorted()
        return try? JSONEncoder().encode(normalized)
    }

    var scheduleDescription: String {
        switch frequency {
        case .daily:
            return "Tous les jours"
        case .specificDays:
            let description = Weekday.compactDescription(of: weekdays)
            return description.isEmpty ? "Aucun jour sélectionné" : description
        case .weekly:
            return "\(timesPerWeek) fois par semaine"
        }
    }

    var reminderWeekdays: [Weekday] {
        switch frequency {
        case .daily, .weekly:
            return Weekday.mondayFirst
        case .specificDays:
            return Weekday.mondayFirst.filter { weekdays.contains($0) }
        }
    }

    var snapshot: HabitSnapshot {
        let calendar = Calendar.habitFlow
        return HabitSnapshot(
            id: id,
            name: name,
            createdAt: createdAt,
            frequency: frequency,
            weekdays: weekdays,
            timesPerWeek: timesPerWeek,
            pausedAt: pausedAt,
            pausedDays: pausedDays,
            completions: Set(completions.map { calendar.startOfDay(for: $0.day) })
        )
    }

    func completion(on date: Date, calendar: Calendar = .habitFlow) -> HabitCompletion? {
        completions.first { calendar.isDate($0.day, inSameDayAs: date) }
    }

    func isCompleted(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        completion(on: date, calendar: calendar) != nil
    }

    func isDue(on date: Date, now: Date = .now, calendar: Calendar = .habitFlow) -> Bool {
        SchedulingEngine(calendar: calendar).isDue(snapshot, on: date, now: now)
    }

    func completionsThisWeek(now: Date = .now, calendar: Calendar = .habitFlow) -> Int {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return completions.filter { interval.contains($0.day) }.count
    }
}
