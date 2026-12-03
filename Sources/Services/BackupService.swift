import Foundation
import SwiftData

@MainActor
enum BackupService {
    // MARK: - Export

    static func makeBackup(
        context: ModelContext,
        preferences: PreferencesStore
    ) throws -> HabitFlowBackup {
        let descriptor = FetchDescriptor<Habit>(
            sortBy: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)]
        )
        let habits = try context.fetch(descriptor)
        return makeBackup(habits: habits, preferences: preferences)
    }

    static func makeBackup(
        habits: [Habit],
        preferences: PreferencesStore
    ) -> HabitFlowBackup {
        HabitFlowBackup(
            formatVersion: HabitFlowBackup.currentFormatVersion,
            exportedAt: .now,
            appVersion: appVersion,
            preferences: HabitFlowBackup.Preferences(
                theme: preferences.theme.rawValue,
                notificationsExplained: preferences.notificationsExplained
            ),
            habits: habits.map(HabitFlowBackup.HabitRecord.init(habit:))
        )
    }

    static func encode(_ backup: HabitFlowBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> HabitFlowBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup: HabitFlowBackup
        do {
            backup = try decoder.decode(HabitFlowBackup.self, from: data)
        } catch {
            throw BackupError.invalidFormat
        }
        guard backup.formatVersion <= HabitFlowBackup.currentFormatVersion else {
            throw BackupError.unsupportedVersion(backup.formatVersion)
        }
        return backup
    }

    static func suggestedFilename(now: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "HabitFlow-\(formatter.string(from: now))"
    }

    // MARK: - Restauration

    /// Remplace toutes les habitudes et validations existantes par celles de
    /// la sauvegarde. Le minuteur en cours n'est pas restauré : le temps déjà
    /// cumulé reste enregistré, mais aucun chronomètre ne redémarre tout seul.
    @discardableResult
    static func restore(
        _ backup: HabitFlowBackup,
        context: ModelContext
    ) throws -> [Habit] {
        guard backup.formatVersion <= HabitFlowBackup.currentFormatVersion else {
            throw BackupError.unsupportedVersion(backup.formatVersion)
        }

        do {
            let completions = try context.fetch(FetchDescriptor<HabitCompletion>())
            for completion in completions {
                context.delete(completion)
            }
            let existing = try context.fetch(FetchDescriptor<Habit>())
            for habit in existing {
                context.delete(habit)
            }

            var seenHabitIDs: Set<UUID> = []
            var seenCompletionIDs: Set<UUID> = []
            var restored: [Habit] = []

            for record in backup.habits {
                guard !seenHabitIDs.contains(record.id) else { continue }
                seenHabitIDs.insert(record.id)

                let weekdays = Set(
                    Weekday.allCases.filter { record.weekdaysMask & (1 << $0.rawValue) != 0 }
                )
                let habit = Habit(
                    id: record.id,
                    name: record.name.isEmpty ? "Habitude restaurée" : record.name,
                    details: record.details,
                    symbolName: record.symbolName,
                    colorHex: record.colorHex,
                    createdAt: record.createdAt,
                    updatedAt: record.updatedAt,
                    sortOrder: record.sortOrder,
                    frequency: HabitFrequency(rawValue: record.frequencyRawValue) ?? .daily,
                    weekdays: weekdays,
                    timesPerWeek: record.timesPerWeek,
                    goal: record.goal,
                    reminderEnabled: record.reminderEnabled,
                    reminderHour: record.reminderHour,
                    reminderMinute: record.reminderMinute,
                    reminderLeadMinutes: record.reminderLeadMinutes,
                    reminderRepeatMinutes: record.reminderRepeatMinutes,
                    completionMode: HabitCompletionMode(
                        rawValue: record.completionModeRawValue
                    ) ?? .simple,
                    dailyTarget: record.dailyTarget,
                    timerGoalSeconds: record.timerGoalSeconds,
                    timerRunningSince: nil,
                    timerProgress: record.timerProgress.reduce(into: [:]) { progress, entry in
                        let day = Calendar.habitFlow.startOfDay(for: entry.day)
                        progress[day] = max(progress[day] ?? 0, max(0, entry.seconds))
                    },
                    letterIcon: record.letterIcon,
                    pausedAt: record.pausedAt,
                    pausedDays: Set(record.pausedDays),
                    cycleWeeks: record.cycleWeeks,
                    timesPerMonth: record.timesPerMonth,
                    exceptionDays: Set(record.exceptionDays),
                    vacations: record.vacations,
                    category: HabitCategory(storedValue: record.category ?? ""),
                    timeOfDay: TimeOfDay(storedValue: record.timeOfDay ?? ""),
                    quantityGoal: record.quantityGoal ?? 8,
                    quantityUnit: record.quantityUnit ?? "",
                    quantityStep: record.quantityStep ?? 1,
                    quantityProgress: (record.quantityProgress ?? []).reduce(into: [:]) { progress, entry in
                        let day = Calendar.habitFlow.startOfDay(for: entry.day)
                        progress[day] = max(progress[day] ?? 0, max(0, entry.seconds))
                    },
                    healthMetric: HealthMetric(storedValue: record.healthMetric ?? ""),
                    freezeDays: Set(record.freezeDays ?? []),
                    workoutExercises: record.workoutExercises ?? [],
                    workoutProgress: (record.workoutProgress ?? []).reduce(into: [:]) { progress, entry in
                        let day = Calendar.habitFlow.startOfDay(for: entry.day)
                        progress[day] = max(progress[day] ?? 0, max(0, entry.seconds))
                    },
                    workoutRoutines: record.workoutRoutines ?? [],
                    workoutRestSeconds: record.workoutRestSeconds ?? WorkoutPlan.defaultRestSeconds,
                    workoutAutoProgress: record.workoutAutoProgress ?? false,
                    workoutLog: record.workoutLog ?? [],
                    deadlineGoal: record.deadlineGoal,
                    reminderAdaptive: record.reminderAdaptive ?? false,
                    workoutWarmup: record.workoutWarmup ?? false,
                    workoutCooldown: record.workoutCooldown ?? false,
                    quitRelapses: record.quitRelapses ?? [],
                    nextHabitID: record.nextHabitID
                )
                context.insert(habit)

                for completionRecord in record.completions {
                    var completionID = completionRecord.id
                    if seenCompletionIDs.contains(completionID) {
                        completionID = UUID()
                    }
                    seenCompletionIDs.insert(completionID)

                    let completion = HabitCompletion(
                        day: completionRecord.day,
                        calendar: Calendar.habitFlow
                    )
                    completion.id = completionID
                    completion.createdAt = completionRecord.createdAt
                    completion.durationSeconds = max(0, completionRecord.durationSeconds)
                    completion.note = completionRecord.note ?? ""
                    completion.moodRawValue = min(max(completionRecord.mood ?? 0, 0), 5)
                    context.insert(completion)
                    completion.habit = habit
                }

                restored.append(habit)
            }

            try context.save()
            return restored
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Helpers

    private static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            ?? "1.7.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "8"
        return "\(version) (\(build))"
    }
}

extension HabitFlowBackup.HabitRecord {
    init(habit: Habit) {
        self.init(
            id: habit.id,
            name: habit.name,
            details: habit.details,
            symbolName: habit.symbolName,
            colorHex: habit.colorHex,
            createdAt: habit.createdAt,
            updatedAt: habit.updatedAt,
            sortOrder: habit.sortOrder,
            frequencyRawValue: habit.frequencyRawValue,
            weekdaysMask: habit.weekdaysMask,
            timesPerWeek: habit.timesPerWeek,
            goal: habit.goal,
            reminderEnabled: habit.reminderEnabled,
            reminderHour: habit.reminderHour,
            reminderMinute: habit.reminderMinute,
            reminderLeadMinutes: habit.reminderLeadMinutes,
            reminderRepeatMinutes: habit.reminderRepeatMinutes,
            completionModeRawValue: habit.completionModeRawValue,
            dailyTarget: habit.dailyTarget,
            timerGoalSeconds: habit.timerGoalSeconds,
            letterIcon: habit.letterIcon,
            pausedAt: habit.pausedAt,
            pausedDays: habit.pausedDays.sorted(),
            cycleWeeks: habit.cycleWeeks,
            timesPerMonth: habit.timesPerMonth,
            exceptionDays: habit.exceptionDays.sorted(),
            vacations: habit.vacations,
            timerProgress: habit.timerProgress
                .map { HabitFlowBackup.TimerProgressRecord(day: $0.key, seconds: $0.value) }
                .sorted { $0.day < $1.day },
            completions: habit.completions
                .map {
                    HabitFlowBackup.CompletionRecord(
                        id: $0.id,
                        day: $0.day,
                        createdAt: $0.createdAt,
                        durationSeconds: $0.durationSeconds,
                        note: $0.trimmedNote.isEmpty ? nil : $0.trimmedNote,
                        mood: $0.mood?.rawValue
                    )
                }
                .sorted { lhs, rhs in
                    if lhs.day != rhs.day { return lhs.day < rhs.day }
                    return lhs.createdAt < rhs.createdAt
                },
            category: habit.categoryRawValue,
            timeOfDay: habit.timeOfDayRawValue,
            quantityGoal: habit.effectiveQuantityGoal,
            quantityUnit: habit.quantityUnit,
            quantityStep: habit.effectiveQuantityStep,
            quantityProgress: habit.quantityProgress
                .map { HabitFlowBackup.TimerProgressRecord(day: $0.key, seconds: $0.value) }
                .sorted { $0.day < $1.day },
            healthMetric: habit.healthMetricRawValue,
            freezeDays: habit.freezeDays.sorted(),
            workoutExercises: habit.workoutRoutines.first.map(\.exercises),
            workoutProgress: habit.workoutProgress.isEmpty
                ? nil
                : habit.workoutProgress
                    .map { HabitFlowBackup.TimerProgressRecord(day: $0.key, seconds: $0.value) }
                    .sorted { $0.day < $1.day },
            workoutRoutines: habit.workoutRoutines.isEmpty ? nil : habit.workoutRoutines,
            workoutRestSeconds: habit.completionMode == .workout ? habit.clampedRestSeconds : nil,
            workoutAutoProgress: habit.workoutAutoProgress ? true : nil,
            workoutLog: habit.workoutLog.isEmpty ? nil : habit.workoutLog,
            deadlineGoal: habit.deadlineGoal,
            reminderAdaptive: habit.reminderAdaptive ? true : nil,
            workoutWarmup: habit.workoutWarmup ? true : nil,
            workoutCooldown: habit.workoutCooldown ? true : nil,
            quitRelapses: habit.quitRelapses.isEmpty ? nil : habit.quitRelapses,
            nextHabitID: habit.nextHabitID
        )
    }
}
