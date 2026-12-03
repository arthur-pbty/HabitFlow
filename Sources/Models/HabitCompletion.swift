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
