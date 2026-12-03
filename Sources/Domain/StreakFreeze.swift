import Foundation

/// Jokers de série : un jour manqué peut être « gelé » pour ne pas casser
/// la série. Un jour gelé est traité comme un jour d'exception (ni réussite,
/// ni échec), dans la limite d'un nombre de jokers par mois.
struct StreakFreezePolicy: Sendable {
    static let maxPerMonth = 5
    static let defaultPerMonth = 2
    /// Nombre de jours passés pour lesquels un joker peut encore être posé.
    static let lookbackDays = 14

    var perMonth: Int
    var calendar: Calendar

    init(perMonth: Int = StreakFreezePolicy.defaultPerMonth, calendar: Calendar = .habitFlow) {
        self.perMonth = min(max(perMonth, 0), Self.maxPerMonth)
        self.calendar = calendar
    }

    /// Jokers déjà utilisés dans le mois contenant `date`.
    func used(in frozenDays: Set<Date>, monthContaining date: Date) -> Int {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return 0 }
        return frozenDays.filter { month.contains($0) }.count
    }

    /// Jokers restants pour le mois contenant `date`.
    func remaining(in frozenDays: Set<Date>, monthContaining date: Date) -> Int {
        max(0, perMonth - used(in: frozenDays, monthContaining: date))
    }

    /// Indique si un joker peut être posé sur `day`.
    ///
    /// - Le jour doit être passé (pas aujourd'hui), dans la fenêtre récente.
    /// - L'habitude devait être faite ce jour-là et ne l'a pas été.
    /// - Il reste un joker pour le mois de ce jour.
    func canFreeze(
        _ day: Date,
        habit: HabitSnapshot,
        frozenDays: Set<Date>,
        now: Date
    ) -> Bool {
        let target = calendar.startOfDay(for: day)
        let today = calendar.startOfDay(for: now)
        guard target < today else { return false }
        guard let oldest = calendar.date(byAdding: .day, value: -Self.lookbackDays, to: today),
              target >= oldest
        else { return false }
        guard !frozenDays.contains(target) else { return false }
        guard habit.frequency.usesPeriodTarget == false else { return false }
        guard SchedulingEngine(calendar: calendar).isDue(habit, on: target, now: now) else {
            return false
        }
        guard !habit.isCompleted(on: target, calendar: calendar) else { return false }
        return remaining(in: frozenDays, monthContaining: target) > 0
    }

    /// Jours récents manqués sur lesquels un joker peut être posé, du plus
    /// récent au plus ancien.
    func freezableDays(
        habit: HabitSnapshot,
        frozenDays: Set<Date>,
        now: Date
    ) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (1...Self.lookbackDays).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else {
                return nil
            }
            return canFreeze(day, habit: habit, frozenDays: frozenDays, now: now) ? day : nil
        }
    }
}
