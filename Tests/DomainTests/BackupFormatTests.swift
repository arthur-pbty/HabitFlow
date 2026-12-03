import Foundation
import Testing

@testable import HabitFlowDomain

struct BackupFormatTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func day(_ year: Int, _ month: Int, _ dayOfMonth: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: dayOfMonth, hour: 9))!
    }

    private func makeBackup() -> HabitFlowBackup {
        let habitID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let completionID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let created = day(2026, 1, 5)

        return HabitFlowBackup(
            formatVersion: HabitFlowBackup.currentFormatVersion,
            exportedAt: day(2026, 6, 1),
            appVersion: "1.3.0 (4)",
            preferences: .init(theme: "dark", notificationsExplained: true),
            habits: [
                .init(
                    id: habitID,
                    name: "Lecture",
                    details: "20 minutes",
                    symbolName: "book.fill",
                    colorHex: "#3E9C7A",
                    createdAt: created,
                    updatedAt: created,
                    sortOrder: 0,
                    frequencyRawValue: "weekly",
                    weekdaysMask: 0b0011111,
                    timesPerWeek: 3,
                    goal: "Lire plus",
                    reminderEnabled: true,
                    reminderHour: 20,
                    reminderMinute: 30,
                    reminderLeadMinutes: 10,
                    reminderRepeatMinutes: 0,
                    completionModeRawValue: "timer",
                    dailyTarget: 1,
                    timerGoalSeconds: 1_200,
                    letterIcon: "L",
                    pausedAt: nil,
                    pausedDays: [],
                    cycleWeeks: 1,
                    timesPerMonth: 8,
                    exceptionDays: [day(2026, 5, 1)],
                    vacations: [
                        HabitVacation(
                            start: day(2026, 8, 1),
                            end: day(2026, 8, 15),
                            calendar: calendar
                        )
                    ],
                    timerProgress: [
                        .init(day: day(2026, 5, 20), seconds: 300)
                    ],
                    completions: [
                        .init(
                            id: completionID,
                            day: day(2026, 5, 20),
                            createdAt: day(2026, 5, 20),
                            durationSeconds: 1_200
                        )
                    ]
                )
            ]
        )
    }

    private func encode(_ backup: HabitFlowBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    private func decode(_ data: Data) throws -> HabitFlowBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(HabitFlowBackup.self, from: data)
    }

    @Test("Une sauvegarde survit à un aller-retour JSON")
    func roundTrip() throws {
        let backup = makeBackup()
        let decoded = try decode(encode(backup))

        #expect(decoded.formatVersion == HabitFlowBackup.currentFormatVersion)
        #expect(decoded.appVersion == "1.3.0 (4)")
        #expect(decoded.preferences.theme == "dark")
        #expect(decoded.preferences.notificationsExplained)
        #expect(decoded.habits.count == 1)

        let habit = try #require(decoded.habits.first)
        #expect(habit.id == backup.habits[0].id)
        #expect(habit.name == "Lecture")
        #expect(habit.timerGoalSeconds == 1_200)
        #expect(habit.reminderLeadMinutes == 10)
        #expect(habit.exceptionDays.count == 1)
        #expect(habit.vacations.count == 1)
        #expect(habit.timerProgress.first?.seconds == 300)
        #expect(habit.completions.count == 1)
        #expect(habit.completions.first?.id == backup.habits[0].completions[0].id)
    }

    @Test("Un fichier quelconque est rejeté comme sauvegarde invalide")
    func invalidFormat() {
        let data = Data("{\"bonjour\": true}".utf8)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(HabitFlowBackup.self, from: data)
        }
    }

    @Test("Une version de format inconnue est signalée")
    func unsupportedVersionDescription() {
        let error = BackupError.unsupportedVersion(99)
        #expect(error.errorDescription?.contains("99") == true)
        #expect(error.errorDescription?.contains("plus récent") == true)
    }

    @Test("Les dates restent stables au format ISO 8601")
    func iso8601Dates() throws {
        let backup = makeBackup()
        let text = try #require(String(data: encode(backup), encoding: .utf8))
        #expect(text.contains("2026-01-05T09:00:00Z"))
        #expect(text.contains("2026-05-20T09:00:00Z"))
    }
}
