import Foundation
import SwiftData

@Model
final class HabitCompletion {
    @Attribute(.unique) var id: UUID
    /// Date normalisée au début de la journée locale.
    var day: Date
    var createdAt: Date
    var habit: Habit?

    init(day: Date, habit: Habit? = nil, calendar: Calendar = .habitFlow) {
        self.id = UUID()
        self.day = calendar.startOfDay(for: day)
        self.createdAt = .now
        self.habit = habit
    }
}
