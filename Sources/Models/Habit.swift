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

    /// Minutes avant l'heure principale pour une pré-notification (0 = aucune).
    var reminderLeadMinutes: Int = 0
    /// Intervalle de répétition après l'heure principale (0 = aucune).
    var reminderRepeatMinutes: Int = 0

    /// Mode de validation : simple ou minuteur.
    var completionModeRawValue: String = HabitCompletionMode.simple.rawValue
    /// Nombre de validations attendues par jour (quotidienne ou jours précis).
    var dailyTarget: Int = 1
    /// Durée d'une validation en mode minuteur, en secondes.
    var timerGoalSeconds: Int = 600
    /// Début du minuteur en cours, `nil` si le minuteur est arrêté.
    var timerRunningSince: Date?
    /// Temps cumulé par jour, encodé en JSON pour rester compatible.
    var timerProgressData: Data?

    /// Lettre affichée à la place du symbole. Vide = symbole SF Symbols.
    var letterIcon: String = ""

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
        reminderLeadMinutes: Int = 0,
        reminderRepeatMinutes: Int = 0,
        completionMode: HabitCompletionMode = .simple,
        dailyTarget: Int = 1,
        timerGoalSeconds: Int = 600,
        timerRunningSince: Date? = nil,
        timerProgress: [Date: Int] = [:],
        letterIcon: String = "",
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
        self.reminderLeadMinutes = min(max(reminderLeadMinutes, 0), 720)
        self.reminderRepeatMinutes = min(max(reminderRepeatMinutes, 0), 720)
        self.completionModeRawValue = completionMode.rawValue
        self.dailyTarget = min(max(dailyTarget, 1), HabitSnapshot.maxDailyTarget)
        self.timerGoalSeconds = min(
            max(timerGoalSeconds, HabitSnapshot.minTimerGoalSeconds),
            HabitSnapshot.maxTimerGoalSeconds
        )
        self.timerRunningSince = timerRunningSince
        self.timerProgressData = Self.encodeTimerProgress(timerProgress)
        self.letterIcon = String(
            letterIcon.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2)
        )
        self.pausedAt = pausedAt
        self.pausedDaysData = Self.encodePausedDays(pausedDays)
    }
}

extension Habit {
    private struct TimerProgressEntry: Codable {
        let day: Date
        let seconds: Int
    }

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

    var completionMode: HabitCompletionMode {
        get { HabitCompletionMode(rawValue: completionModeRawValue) ?? .simple }
        set { completionModeRawValue = newValue.rawValue }
    }

    var clampedDailyTarget: Int {
        min(max(dailyTarget, 1), HabitSnapshot.maxDailyTarget)
    }

    var effectiveTimerGoalSeconds: Int {
        min(
            max(timerGoalSeconds, HabitSnapshot.minTimerGoalSeconds),
            HabitSnapshot.maxTimerGoalSeconds
        )
    }

    var isPaused: Bool { pausedAt != nil }

    var displayLetter: String {
        String(letterIcon.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2)).uppercased()
    }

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

    /// Temps cumulé par jour, hors minuteur en cours.
    var timerProgress: [Date: Int] {
        get {
            guard let timerProgressData,
                  let entries = try? JSONDecoder().decode(
                    [TimerProgressEntry].self,
                    from: timerProgressData
                  )
            else { return [:] }
            let calendar = Calendar.habitFlow
            var result: [Date: Int] = [:]
            for entry in entries where entry.seconds > 0 {
                result[calendar.startOfDay(for: entry.day)] = entry.seconds
            }
            return result
        }
        set {
            timerProgressData = Self.encodeTimerProgress(newValue)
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

    private static func encodeTimerProgress(_ progress: [Date: Int]) -> Data? {
        let calendar = Calendar.habitFlow
        let entries = progress
            .filter { $0.value > 0 }
            .map {
                TimerProgressEntry(
                    day: calendar.startOfDay(for: $0.key),
                    seconds: $0.value
                )
            }
            .sorted { $0.day < $1.day }
        return try? JSONEncoder().encode(entries)
    }

    var scheduleDescription: String {
        switch frequency {
        case .daily:
            return clampedDailyTarget > 1
                ? "Tous les jours · \(clampedDailyTarget) fois"
                : "Tous les jours"
        case .specificDays:
            let description = Weekday.compactDescription(of: weekdays)
            let base = description.isEmpty ? "Aucun jour sélectionné" : description
            return clampedDailyTarget > 1 ? "\(base) · \(clampedDailyTarget) fois" : base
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

    /// Nombre de validations enregistrées pour une journée.
    func completionCount(on date: Date, calendar: Calendar = .habitFlow) -> Int {
        completions.filter { calendar.isDate($0.day, inSameDayAs: date) }.count
    }

    /// Nombre de validations de la semaine contenant `date`.
    func completionCountThisWeek(now date: Date = .now, calendar: Calendar = .habitFlow) -> Int {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        return completions.filter { interval.contains($0.day) }.count
    }

    /// Validations restantes pour la période de la date donnée.
    func remainingCompletions(on date: Date, calendar: Calendar = .habitFlow) -> Int {
        if frequency == .weekly {
            return max(0, timesPerWeek - completionCountThisWeek(now: date, calendar: calendar))
        }
        return max(0, clampedDailyTarget - completionCount(on: date, calendar: calendar))
    }

    var snapshot: HabitSnapshot {
        let calendar = Calendar.habitFlow
        var counts: [Date: Int] = [:]
        for completion in completions {
            let day = calendar.startOfDay(for: completion.day)
            counts[day, default: 0] += 1
        }
        return HabitSnapshot(
            id: id,
            name: name,
            createdAt: createdAt,
            frequency: frequency,
            weekdays: weekdays,
            timesPerWeek: timesPerWeek,
            completionMode: completionMode,
            dailyTarget: clampedDailyTarget,
            timerGoalSeconds: effectiveTimerGoalSeconds,
            pausedAt: pausedAt,
            pausedDays: pausedDays,
            completions: Set(counts.keys),
            completionCounts: counts,
            timerSeconds: timerProgress
        )
    }

    func completion(on date: Date, calendar: Calendar = .habitFlow) -> HabitCompletion? {
        completions.first { calendar.isDate($0.day, inSameDayAs: date) }
    }

    /// Une journée est terminée lorsque son objectif quotidien est atteint.
    /// Pour une habitude hebdomadaire, une validation suffit à marquer la
    /// journée, l'objectif restant évalué sur la semaine.
    func isCompleted(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        if frequency == .weekly {
            return completionCount(on: date, calendar: calendar) > 0
        }
        return completionCount(on: date, calendar: calendar) >= clampedDailyTarget
    }

    /// Indique si l'objectif de la période est atteint (jour ou semaine).
    func isTargetReached(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        if frequency == .weekly {
            return completionCountThisWeek(now: date, calendar: calendar) >= timesPerWeek
        }
        return completionCount(on: date, calendar: calendar) >= clampedDailyTarget
    }

    func isDue(on date: Date, now: Date = .now, calendar: Calendar = .habitFlow) -> Bool {
        SchedulingEngine(calendar: calendar).isDue(snapshot, on: date, now: now)
    }

    func completionsThisWeek(now: Date = .now, calendar: Calendar = .habitFlow) -> Int {
        completionCountThisWeek(now: now, calendar: calendar)
    }

    /// Temps cumulé pour une journée. Le minuteur en cours est inclus.
    func timerSeconds(on date: Date, now: Date = .now, calendar: Calendar = .habitFlow) -> Int {
        let day = calendar.startOfDay(for: date)
        var seconds = timerProgress[day] ?? 0
        if let timerRunningSince,
           calendar.isDate(timerRunningSince, inSameDayAs: day) {
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: day) ?? now
            let effectiveNow = min(now, endOfDay)
            seconds += max(0, Int(effectiveNow.timeIntervalSince(timerRunningSince)))
        }
        return max(0, seconds)
    }

    func setTimerProgress(_ seconds: Int, on date: Date, calendar: Calendar = .habitFlow) {
        var progress = timerProgress
        let day = calendar.startOfDay(for: date)
        let clamped = max(0, seconds)
        if clamped == 0 {
            progress.removeValue(forKey: day)
        } else {
            progress[day] = clamped
        }
        timerProgress = progress
    }
}
