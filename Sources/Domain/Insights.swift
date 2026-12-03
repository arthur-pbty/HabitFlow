import Foundation

/// Un constat tiré des données réelles, affiché dans Progrès.
struct Insight: Identifiable, Hashable, Sendable {
    let id: String
    let symbolName: String
    let text: String
}

/// Repère des tendances dans l'historique : moment de la journée, écart
/// semaine / week-end, meilleur jour, évolution et lien avec l'humeur.
/// Chaque constat exige assez de données pour ne pas tirer de conclusion
/// hâtive.
struct InsightsEngine: Sendable {
    var calendar: Calendar
    /// Fenêtre analysée, en jours.
    var windowDays = 56

    init(calendar: Calendar = .habitFlow) {
        self.calendar = calendar
    }

    /// - Parameters:
    ///   - completionTimes: heures réelles des validations (`createdAt`).
    ///   - dayMoods: humeur moyenne (1 à 5) par jour, issue du journal.
    func insights(
        habits: [HabitSnapshot],
        completionTimes: [Date],
        dayMoods: [Date: Double],
        now: Date = .now,
        limit: Int = 4
    ) -> [Insight] {
        var result: [Insight] = []
        if let insight = trend(habits: habits, now: now) { result.append(insight) }
        if let insight = timeOfDay(completionTimes, now: now) { result.append(insight) }
        if let insight = weekendGap(habits: habits, now: now) { result.append(insight) }
        if let insight = bestWeekday(habits: habits, now: now) { result.append(insight) }
        if let insight = moodLink(habits: habits, dayMoods: dayMoods, now: now) { result.append(insight) }
        return Array(result.prefix(limit))
    }

    // MARK: - Fenêtre

    private func days(endingAt now: Date) -> [Date] {
        let today = calendar.startOfDay(for: now)
        // Aujourd'hui n'est pas terminé : on s'arrête à hier.
        return (1...windowDays).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map { calendar.startOfDay(for: $0) }
        }
    }

    private func isDayBased(_ habit: HabitSnapshot) -> Bool {
        habit.frequency == .daily || habit.frequency == .specificDays
    }

    // MARK: - Constats

    func trend(habits: [HabitSnapshot], now: Date) -> Insight? {
        let today = calendar.startOfDay(for: now)
        guard let recentStart = calendar.date(byAdding: .day, value: -28, to: today),
            let previousStart = calendar.date(byAdding: .day, value: -56, to: today)
        else { return nil }
        let statistics = StatisticsCalculator(calendar: calendar)
        let recent = statistics.progress(for: habits, in: DateInterval(start: recentStart, end: today), now: now)
        let previous = statistics.progress(for: habits, in: DateInterval(start: previousStart, end: recentStart), now: now)
        guard recent.expected >= 10, previous.expected >= 10 else { return nil }
        let delta = recent.percentage - previous.percentage
        guard abs(delta) >= 10 else { return nil }
        return delta > 0
            ? Insight(
                id: "trend.up", symbolName: "arrow.up.right",
                text: "En progrès : \(recent.percentage) % de réussite sur 4 semaines, +\(delta) points par rapport aux 4 précédentes.")
            : Insight(
                id: "trend.down", symbolName: "arrow.down.right",
                text: "Petit creux : \(recent.percentage) % sur 4 semaines, \(delta) points par rapport aux 4 précédentes.")
    }

    func timeOfDay(_ times: [Date], now: Date) -> Insight? {
        guard let start = calendar.date(byAdding: .day, value: -windowDays, to: calendar.startOfDay(for: now)) else {
            return nil
        }
        let recent = times.filter { $0 >= start && $0 <= now }
        guard recent.count >= 10 else { return nil }
        let buckets = Dictionary(grouping: recent) { TimeOfDay.current(hour: calendar.component(.hour, from: $0)) }
        guard let top = buckets.max(by: { $0.value.count < $1.value.count }) else { return nil }
        let share = Int((Double(top.value.count) / Double(recent.count) * 100).rounded())
        guard share >= 45 else { return nil }
        let moment: String
        switch top.key {
        case .morning: moment = "le matin"
        case .afternoon: moment = "l'après-midi"
        case .evening, .anytime: moment = "le soir"
        }
        return Insight(id: "time", symbolName: top.key.symbolName, text: "Vous validez surtout \(moment) (\(share) % de vos validations).")
    }

    func weekendGap(habits: [HabitSnapshot], now: Date) -> Insight? {
        let engine = SchedulingEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let window = days(endingAt: now)
        var best: (name: String, week: Int, weekend: Int, gap: Int)?
        for habit in habits where isDayBased(habit) {
            var weekDue = 0, weekDone = 0, endDue = 0, endDone = 0
            for day in window where engine.isDue(habit, normalizedDay: day, today: today) {
                let weekday = calendar.component(.weekday, from: day)
                let done = habit.isCompleted(normalizedDay: day)
                if weekday == 1 || weekday == 7 {
                    endDue += 1; if done { endDone += 1 }
                } else {
                    weekDue += 1; if done { weekDone += 1 }
                }
            }
            guard weekDue >= 8, endDue >= 4 else { continue }
            let weekRate = Int((Double(weekDone) / Double(weekDue) * 100).rounded())
            let endRate = Int((Double(endDone) / Double(endDue) * 100).rounded())
            let gap = abs(weekRate - endRate)
            if gap >= 25, gap > (best?.gap ?? 0) {
                best = (habit.name, weekRate, endRate, gap)
            }
        }
        guard let best else { return nil }
        let text =
            best.week > best.weekend
            ? "« \(best.name) » flanche le week-end : \(best.weekend) % contre \(best.week) % en semaine."
            : "« \(best.name) » marche mieux le week-end : \(best.weekend) % contre \(best.week) % en semaine."
        return Insight(id: "weekend", symbolName: "calendar.badge.exclamationmark", text: text)
    }

    func bestWeekday(habits: [HabitSnapshot], now: Date) -> Insight? {
        let engine = SchedulingEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)
        var due: [Int: Int] = [:]
        var done: [Int: Int] = [:]
        for day in days(endingAt: now) {
            let weekday = calendar.component(.weekday, from: day)
            for habit in habits where isDayBased(habit) && engine.isDue(habit, normalizedDay: day, today: today) {
                due[weekday, default: 0] += 1
                if habit.isCompleted(normalizedDay: day) { done[weekday, default: 0] += 1 }
            }
        }
        let rates = due.compactMap { weekday, count -> (Int, Int)? in
            guard count >= 4 else { return nil }
            return (weekday, Int((Double(done[weekday, default: 0]) / Double(count) * 100).rounded()))
        }
        guard rates.count >= 5,
            let top = rates.max(by: { $0.1 < $1.1 }),
            let low = rates.min(by: { $0.1 < $1.1 }),
            top.1 - low.1 >= 20,
            let topDay = Weekday(rawValue: top.0),
            let lowDay = Weekday(rawValue: low.0)
        else { return nil }
        return Insight(
            id: "weekday",
            symbolName: "calendar",
            text: "Votre meilleur jour : \(topDay.name.lowercased()) (\(top.1) %). Le plus difficile : \(lowDay.name.lowercased()) (\(low.1) %)."
        )
    }

    func moodLink(habits: [HabitSnapshot], dayMoods: [Date: Double], now: Date) -> Insight? {
        let moods = dayMoods.reduce(into: [Date: Double]()) { $0[calendar.startOfDay(for: $1.key)] = $1.value }
        guard moods.count >= 6 else { return nil }
        var best: (name: String, delta: Double)?
        for habit in habits {
            var with: [Double] = [], without: [Double] = []
            for (day, mood) in moods {
                if habit.isCompleted(on: day, calendar: calendar) { with.append(mood) } else { without.append(mood) }
            }
            guard with.count >= 3, without.count >= 3 else { continue }
            let delta = with.reduce(0, +) / Double(with.count) - without.reduce(0, +) / Double(without.count)
            if delta >= 0.5, delta > (best?.delta ?? 0) {
                best = (habit.name, delta)
            }
        }
        guard let best else { return nil }
        let formatted = ((best.delta * 10).rounded() / 10).formatted(.number.locale(Locale(identifier: "fr_FR")))
        return Insight(id: "mood", symbolName: "face.smiling", text: "Humeur meilleure les jours de « \(best.name) » (+\(formatted) en moyenne).")
    }
}
