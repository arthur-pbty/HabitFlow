import Foundation

/// Période pendant laquelle une habitude est volontairement suspendue.
///
/// Les jours couverts par une vacance ne sont ni attendus ni comptés comme
/// des occasions manquées. Une période est toujours normalisée au début de
/// journée et stockée avec des bornes incluses.
struct HabitVacation: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var start: Date
    var end: Date

    init(
        id: UUID = UUID(),
        start: Date,
        end: Date,
        calendar: Calendar = .habitFlow
    ) {
        let first = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        self.id = id
        self.start = min(first, last)
        self.end = max(first, last)
    }

    func contains(_ day: Date, calendar: Calendar = .habitFlow) -> Bool {
        contains(normalizedDay: calendar.startOfDay(for: day))
    }

    /// Variante sans normalisation : `day` doit être un début de journée.
    func contains(normalizedDay day: Date) -> Bool {
        day >= start && day <= end
    }

    func intersects(_ interval: DateInterval) -> Bool {
        start < interval.end && end >= interval.start
    }

    var dayCount: Int {
        let days = Calendar.habitFlow.dateComponents([.day], from: start, to: end).day ?? 0
        return max(1, days + 1)
    }
}
