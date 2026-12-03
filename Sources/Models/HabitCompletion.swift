import Foundation
import SwiftData

@Model
final class HabitCompletion {
    @Attribute(.unique) var id: UUID
    /// Date normalisée au début de la journée locale.
    var day: Date
    var createdAt: Date
    /// Durée associée à la validation pour un minuteur, en secondes.
    var durationSeconds: Int = 0
    /// Note libre du journal (1.4.0).
    var note: String = ""
    /// Humeur du journal : 0 = aucune, 1 à 5 sinon (1.4.0).
    var moodRawValue: Int = 0
    var habit: Habit?

    init(
        day: Date,
        habit: Habit? = nil,
        durationSeconds: Int = 0,
        calendar: Calendar = .habitFlow
    ) {
        self.id = UUID()
        self.day = calendar.startOfDay(for: day)
        self.createdAt = .now
        self.durationSeconds = max(0, durationSeconds)
        self.habit = habit
    }
}

extension HabitCompletion {
    var mood: JournalMood? {
        get { JournalMood(rawValue: moodRawValue) }
        set { moodRawValue = newValue?.rawValue ?? 0 }
    }

    var trimmedNote: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasJournalEntry: Bool {
        !trimmedNote.isEmpty || mood != nil
    }
}
