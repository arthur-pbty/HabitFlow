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

    /// Nombre de semaines d'un cycle pour la fréquence `everyNWeeks`.
    var cycleWeeks: Int = 1
    /// Nombre de validations attendues par mois pour la fréquence `monthly`.
    var timesPerMonth: Int = 8
    /// Jours d'exception, exclus des occasions prévues (JSON).
    var exceptionDaysData: Data?
    /// Périodes de vacances ou de suspension programmée (JSON).
    var vacationsData: Data?

    // MARK: 1.4.0

    /// Catégorie (`HabitCategory.rawValue`), vide si aucune.
    var categoryRawValue: String = ""
    /// Moment de la journée (`TimeOfDay.rawValue`).
    var timeOfDayRawValue: String = TimeOfDay.anytime.rawValue
    /// Quantité correspondant à une validation (mode quantité).
    var quantityGoal: Int = 8
    /// Unité affichée, par exemple « verres » ou « pages ».
    var quantityUnit: String = ""
    /// Pas d'incrément proposé par les boutons +/-.
    var quantityStep: Int = 1
    /// Quantité cumulée par jour, encodée en JSON.
    var quantityProgressData: Data?
    /// Source Santé alimentant automatiquement la quantité du jour.
    var healthMetricRawValue: String = ""
    /// Jours couverts par un joker de série (JSON).
    var freezeDaysData: Data?
    /// Exercices d'une habitude « Séance », encodés en JSON.
    var workoutExercisesData: Data?
    /// Nombre d'étapes de séance faites, par jour.
    var workoutProgressData: Data?
    /// Programmes de séance en rotation (prend le pas sur
    /// `workoutExercisesData` lorsqu'il est renseigné).
    var workoutRoutinesData: Data?
    /// Repos entre deux étapes de séance, en secondes (0 = sans repos).
    var workoutRestSeconds: Int = 30
    /// Propose d'augmenter la difficulté après quelques séances.
    var workoutAutoProgress: Bool = false
    /// Séances terminées depuis la dernière augmentation proposée.
    var workoutSessionsSinceIncrease: Int = 0
    /// Ce qui a vraiment été fait à chaque étape, encodé en JSON.
    var workoutLogData: Data?
    /// Objectif à échéance, encodé en JSON.
    var deadlineGoalData: Data?
    /// Rappel décalé vers l'heure habituelle de validation.
    var reminderAdaptive: Bool = false

    // MARK: 1.7.0

    /// Échauffement ajouté avant la séance.
    var workoutWarmup: Bool = false
    /// Étirements ajoutés après la séance.
    var workoutCooldown: Bool = false
    /// Habitude « à arrêter » : instants des rechutes, encodés en JSON.
    var quitRelapsesData: Data?
    /// Habitude proposée juste après celle-ci (enchaînement).
    var nextHabitID: UUID?

    // MARK: 1.9.0

    /// Créneau horaire de validation (`HabitTimeWindow`), encodé en JSON.
    var timeWindowData: Data?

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
        pausedDays: Set<Date> = [],
        cycleWeeks: Int = 1,
        timesPerMonth: Int = 8,
        exceptionDays: Set<Date> = [],
        vacations: [HabitVacation] = [],
        category: HabitCategory = .none,
        timeOfDay: TimeOfDay = .anytime,
        quantityGoal: Int = 8,
        quantityUnit: String = "",
        quantityStep: Int = 1,
        quantityProgress: [Date: Int] = [:],
        healthMetric: HealthMetric = .none,
        freezeDays: Set<Date> = [],
        workoutExercises: [WorkoutExercise] = [],
        workoutProgress: [Date: Int] = [:],
        workoutRoutines: [WorkoutRoutine] = [],
        workoutRestSeconds: Int = WorkoutPlan.defaultRestSeconds,
        workoutAutoProgress: Bool = false,
        workoutLog: [WorkoutLogEntry] = [],
        deadlineGoal: DeadlineGoal? = nil,
        reminderAdaptive: Bool = false,
        workoutWarmup: Bool = false,
        workoutCooldown: Bool = false,
        quitRelapses: [Date] = [],
        nextHabitID: UUID? = nil,
        timeWindow: HabitTimeWindow? = nil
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
        let boundedWeeks = min(max(cycleWeeks, 1), HabitSnapshot.maxCycleWeeks)
        let maximumTarget = frequency == .everyNWeeks ? 7 * boundedWeeks : 7
        self.timesPerWeek = min(max(timesPerWeek, 1), maximumTarget)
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
        self.cycleWeeks = boundedWeeks
        self.timesPerMonth = min(max(timesPerMonth, 1), HabitSnapshot.maxMonthlyTarget)
        self.exceptionDaysData = Self.encodePausedDays(exceptionDays)
        self.vacationsData = try? JSONEncoder().encode(vacations)
        self.categoryRawValue = category.rawValue
        self.timeOfDayRawValue = timeOfDay.rawValue
        self.quantityGoal = min(max(quantityGoal, 1), QuantityMath.maxGoal)
        self.quantityUnit = quantityUnit.trimmingCharacters(in: .whitespacesAndNewlines)
        self.quantityStep = min(max(quantityStep, 1), QuantityMath.maxStep)
        self.quantityProgressData = Self.encodeTimerProgress(quantityProgress)
        self.healthMetricRawValue = healthMetric.rawValue
        self.freezeDaysData = Self.encodePausedDays(freezeDays)
        self.workoutExercisesData = Self.encodeWorkout(workoutExercises)
        self.workoutProgressData = Self.encodeTimerProgress(workoutProgress)
        self.workoutRoutinesData = workoutRoutines.isEmpty ? nil : try? JSONEncoder().encode(workoutRoutines)
        self.workoutRestSeconds = min(max(workoutRestSeconds, 0), WorkoutPlan.maxRestSeconds)
        self.workoutAutoProgress = workoutAutoProgress
        self.workoutLogData = workoutLog.isEmpty ? nil : try? JSONEncoder().encode(workoutLog)
        self.deadlineGoalData = deadlineGoal.flatMap { try? JSONEncoder().encode($0) }
        self.reminderAdaptive = reminderAdaptive
        self.workoutWarmup = workoutWarmup
        self.workoutCooldown = workoutCooldown
        self.quitRelapsesData = quitRelapses.isEmpty ? nil : try? JSONEncoder().encode(quitRelapses.sorted())
        self.nextHabitID = nextHabitID
        self.timeWindowData = timeWindow.flatMap { try? JSONEncoder().encode($0) }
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

    /// Nombre de semaines d'un cycle, borné.
    var clampedCycleWeeks: Int {
        min(max(cycleWeeks, 1), HabitSnapshot.maxCycleWeeks)
    }

    /// Nombre de validations mensuelles visé, borné.
    var clampedTimesPerMonth: Int {
        min(max(timesPerMonth, 1), HabitSnapshot.maxMonthlyTarget)
    }

    /// Objectif de la période en cours selon la fréquence.
    var effectivePeriodTarget: Int {
        switch frequency {
        case .daily, .specificDays:
            return clampedDailyTarget
        case .weekly:
            return min(max(timesPerWeek, 1), 7)
        case .everyNWeeks:
            return min(max(timesPerWeek, 1), 7 * clampedCycleWeeks)
        case .monthly:
            return clampedTimesPerMonth
        }
    }

    /// Libellé de la période en cours, pour les compteurs de progression.
    var periodLabel: String {
        switch frequency {
        case .weekly:
            return "cette semaine"
        case .everyNWeeks:
            return "sur ce cycle"
        case .monthly:
            return "ce mois-ci"
        case .daily, .specificDays:
            return "aujourd'hui"
        }
    }

    var isPaused: Bool { pausedAt != nil }

    var category: HabitCategory {
        get { HabitCategory(storedValue: categoryRawValue) }
        set { categoryRawValue = newValue.rawValue }
    }

    var timeOfDay: TimeOfDay {
        get { TimeOfDay(storedValue: timeOfDayRawValue) }
        set { timeOfDayRawValue = newValue.rawValue }
    }

    var healthMetric: HealthMetric {
        get { HealthMetric(storedValue: healthMetricRawValue) }
        set { healthMetricRawValue = newValue.rawValue }
    }

    /// Quantité d'une validation, bornée.
    var effectiveQuantityGoal: Int {
        min(max(quantityGoal, 1), QuantityMath.maxGoal)
    }

    /// Quantité visée sur une journée : l'objectif d'une validation multiplié
    /// par l'objectif quotidien (une seule tranche pour les fréquences à
    /// objectif de période).
    var dailyQuantityGoal: Int {
        frequency.usesPeriodTarget
            ? effectiveQuantityGoal
            : effectiveQuantityGoal * clampedDailyTarget
    }

    /// Pas d'incrément, borné.
    var effectiveQuantityStep: Int {
        min(max(quantityStep, 1), QuantityMath.maxStep)
    }

    /// Unité affichée, avec une valeur par défaut lisible.
    var displayQuantityUnit: String {
        let unit = quantityUnit.trimmingCharacters(in: .whitespacesAndNewlines)
        if !unit.isEmpty { return unit }
        return healthMetric.unit
    }

    /// Quantité cumulée par jour.
    var quantityProgress: [Date: Int] {
        get { Self.decodeDailyValues(quantityProgressData) }
        set { quantityProgressData = Self.encodeTimerProgress(newValue) }
    }

    func quantity(on date: Date, calendar: Calendar = .habitFlow) -> Int {
        quantityProgress[calendar.startOfDay(for: date)] ?? 0
    }

    func setQuantity(_ amount: Int, on date: Date, calendar: Calendar = .habitFlow) {
        var progress = quantityProgress
        let day = calendar.startOfDay(for: date)
        let clamped = max(0, amount)
        if clamped == 0 {
            progress.removeValue(forKey: day)
        } else {
            progress[day] = clamped
        }
        quantityProgress = progress
    }

    // MARK: - Séance

    /// Tous les programmes. Une ancienne habitude n'ayant qu'une liste
    /// d'exercices est vue comme un programme unique.
    var workoutRoutines: [WorkoutRoutine] {
        get {
            if let workoutRoutinesData,
                let routines = try? JSONDecoder().decode([WorkoutRoutine].self, from: workoutRoutinesData),
                !routines.isEmpty
            {
                return routines
            }
            guard let workoutExercisesData,
                let exercises = try? JSONDecoder().decode([WorkoutExercise].self, from: workoutExercisesData),
                !exercises.isEmpty
            else { return [] }
            return [WorkoutRoutine(id: id, name: WorkoutRoutine.defaultName(at: 0), exercises: exercises)]
        }
        set {
            let routines = Array(newValue.prefix(WorkoutRoutine.maxRoutines))
            workoutRoutinesData = routines.isEmpty ? nil : try? JSONEncoder().encode(routines)
            workoutExercisesData = Self.encodeWorkout(routines.first?.exercises ?? [])
        }
    }

    /// Programme prévu ce jour-là, selon la rotation.
    func workoutRoutine(on date: Date, calendar: Calendar = .habitFlow) -> WorkoutRoutine? {
        let routines = workoutRoutines
        guard routines.count > 1 else { return routines.first }
        let day = calendar.startOfDay(for: date)
        let sessionsBefore = Set(
            completions
                .map { calendar.startOfDay(for: $0.day) }
                .filter { $0 < day }
        ).count
        let index = WorkoutPlan.routineIndex(
            completedSessionsBefore: sessionsBefore,
            routineCount: routines.count
        )
        return routines[index]
    }

    func workoutExercises(on date: Date, calendar: Calendar = .habitFlow) -> [WorkoutExercise] {
        workoutRoutine(on: date, calendar: calendar)?.exercises ?? []
    }

    /// Exercices du programme du jour. Le setter remplace tout par un
    /// programme unique.
    var workoutExercises: [WorkoutExercise] {
        get { workoutExercises(on: .now) }
        set {
            workoutRoutines =
                newValue.isEmpty
                ? []
                : [WorkoutRoutine(id: id, name: WorkoutRoutine.defaultName(at: 0), exercises: newValue)]
        }
    }

    /// Tous les exercices, tous programmes confondus.
    var allWorkoutExercises: [WorkoutExercise] {
        workoutRoutines.flatMap(\.exercises)
    }

    /// Exercices réellement enchaînés ce jour-là : échauffement éventuel,
    /// programme du jour, étirements éventuels.
    func workoutSessionExercises(on date: Date, calendar: Calendar = .habitFlow) -> [WorkoutExercise] {
        WorkoutPlan.sessionExercises(
            workoutExercises(on: date, calendar: calendar),
            warmup: workoutWarmup,
            cooldown: workoutCooldown
        )
    }

    func workoutSteps(on date: Date, calendar: Calendar = .habitFlow) -> [WorkoutStep] {
        WorkoutPlan.steps(for: workoutSessionExercises(on: date, calendar: calendar))
    }

    func workoutStepCount(on date: Date, calendar: Calendar = .habitFlow) -> Int {
        WorkoutPlan.stepCount(for: workoutSessionExercises(on: date, calendar: calendar))
    }

    var workoutSteps: [WorkoutStep] { workoutSteps(on: .now) }
    var workoutStepCount: Int { workoutStepCount(on: .now) }

    var workoutProgress: [Date: Int] {
        get { Self.decodeDailyValues(workoutProgressData) }
        set { workoutProgressData = Self.encodeTimerProgress(newValue) }
    }

    /// Étapes de séance faites ce jour-là.
    func workoutDone(on date: Date, calendar: Calendar = .habitFlow) -> Int {
        WorkoutPlan.clampedProgress(
            workoutProgress[calendar.startOfDay(for: date)] ?? 0,
            exercises: workoutSessionExercises(on: date, calendar: calendar)
        )
    }

    func setWorkoutDone(_ steps: Int, on date: Date, calendar: Calendar = .habitFlow) {
        var progress = workoutProgress
        let day = calendar.startOfDay(for: date)
        let clamped = WorkoutPlan.clampedProgress(
            steps,
            exercises: workoutSessionExercises(on: day, calendar: calendar)
        )
        if clamped == 0 {
            progress.removeValue(forKey: day)
        } else {
            progress[day] = clamped
        }
        workoutProgress = progress
    }

    var clampedRestSeconds: Int {
        min(max(workoutRestSeconds, 0), WorkoutPlan.maxRestSeconds)
    }

    var workoutLog: [WorkoutLogEntry] {
        get {
            guard let workoutLogData,
                let entries = try? JSONDecoder().decode([WorkoutLogEntry].self, from: workoutLogData)
            else { return [] }
            return entries
        }
        set {
            let pruned = WorkoutHistory.pruned(newValue, now: .now)
            workoutLogData = pruned.isEmpty ? nil : try? JSONEncoder().encode(pruned)
        }
    }

    /// L'augmentation de difficulté est-elle à proposer ?
    var isWorkoutIncreaseDue: Bool {
        workoutAutoProgress && workoutSessionsSinceIncrease >= WorkoutPlan.sessionsBeforeIncrease
    }

    // MARK: - Limite

    /// La limite du jour est-elle dépassée ?
    func isLimitExceeded(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        quantity(on: date, calendar: calendar) > effectiveQuantityGoal
    }

    /// « 1/2 cafés max » ou « Limite dépassée : 3/2 cafés ».
    func limitLabel(on date: Date, calendar: Calendar = .habitFlow) -> String {
        let amount = quantity(on: date, calendar: calendar)
        let unit = displayQuantityUnit
        let suffix = unit.isEmpty ? "" : " \(unit)"
        return amount > effectiveQuantityGoal
            ? "Limite dépassée : \(amount)/\(effectiveQuantityGoal)\(suffix)"
            : "\(amount)/\(effectiveQuantityGoal)\(suffix) max"
    }

    // MARK: - À arrêter

    /// Instants où l'utilisateur a indiqué avoir craqué.
    var quitRelapses: [Date] {
        get {
            guard let quitRelapsesData,
                let dates = try? JSONDecoder().decode([Date].self, from: quitRelapsesData)
            else { return [] }
            return dates.sorted()
        }
        set {
            let sorted = newValue.sorted().suffix(500)
            quitRelapsesData = sorted.isEmpty ? nil : try? JSONEncoder().encode(Array(sorted))
        }
    }

    func hasRelapse(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        quitRelapses.contains { calendar.isDate($0, inSameDayAs: date) }
    }

    /// Début de la série en cours : la dernière rechute ou la création.
    var quitStreakStart: Date {
        max(quitRelapses.last ?? createdAt, createdAt)
    }

    /// Temps passé sans craquer depuis la dernière rechute.
    func quitElapsed(now: Date = .now) -> TimeInterval {
        max(0, now.timeIntervalSince(quitStreakStart))
    }

    /// Nombre de jours entiers sans craquer.
    func quitDays(now: Date = .now) -> Int {
        Int(quitElapsed(now: now) / 86_400)
    }

    /// Plus longue période sans craquer, en jours entiers.
    func quitBestDays(now: Date = .now) -> Int {
        var marks = [createdAt] + quitRelapses.filter { $0 >= createdAt }
        marks.append(now)
        var best = 0.0
        for index in 1..<marks.count {
            best = max(best, marks[index].timeIntervalSince(marks[index - 1]))
        }
        return Int(best / 86_400)
    }

    // MARK: - Créneau horaire

    /// Créneau dans lequel la validation du jour est acceptée.
    var timeWindow: HabitTimeWindow? {
        get {
            guard let timeWindowData else { return nil }
            return try? JSONDecoder().decode(HabitTimeWindow.self, from: timeWindowData)
        }
        set {
            timeWindowData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }

    /// Les modes validés automatiquement n'ont pas de créneau.
    var activeTimeWindow: HabitTimeWindow? {
        completionMode.isAutoValidated ? nil : timeWindow
    }

    // MARK: - Objectif à échéance

    var deadlineGoal: DeadlineGoal? {
        get {
            guard let deadlineGoalData else { return nil }
            return try? JSONDecoder().decode(DeadlineGoal.self, from: deadlineGoalData)
        }
        set {
            deadlineGoalData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }

    func deadlineGoalProgress(now: Date = .now, calendar: Calendar = .habitFlow) -> DeadlineGoalProgress? {
        guard let goal = deadlineGoal else { return nil }
        let current: Int
        switch goal.kind {
        case .completions:
            current = DeadlineGoalCalculator.completionsCount(
                goal,
                completionDays: completions.map(\.day),
                calendar: calendar
            )
        case .exerciseBest:
            guard let exerciseID = goal.exerciseID else { return nil }
            current = WorkoutHistory.best(workoutLog, exerciseID: exerciseID, since: goal.start, calendar: calendar)
        }
        return DeadlineGoalCalculator.progress(for: goal, current: current, now: now, calendar: calendar)
    }

    // MARK: - Rappel adaptatif

    /// Heure de rappel effective : l'heure choisie, ou celle déduite des
    /// validations récentes si le rappel adaptatif est activé.
    var effectiveReminderTime: (hour: Int, minute: Int) {
        if reminderAdaptive,
            let suggested = ReminderTiming.suggestedTime(from: completions.map(\.createdAt))
        {
            return suggested
        }
        return (min(max(reminderHour, 0), 23), min(max(reminderMinute, 0), 59))
    }

    fileprivate static func encodeWorkout(_ exercises: [WorkoutExercise]) -> Data? {
        guard !exercises.isEmpty else { return nil }
        return try? JSONEncoder().encode(Array(exercises.prefix(WorkoutPlan.maxExercises)))
    }

    /// Jours couverts par un joker de série.
    var freezeDays: Set<Date> {
        get {
            guard let freezeDaysData,
                let dates = try? JSONDecoder().decode([Date].self, from: freezeDaysData)
            else { return [] }
            return Set(dates.map { Calendar.habitFlow.startOfDay(for: $0) })
        }
        set {
            freezeDaysData = Self.encodePausedDays(newValue)
        }
    }

    /// Nombre de notes écrites dans le journal de cette habitude.
    var journalEntryCount: Int {
        completions.filter(\.hasJournalEntry).count
    }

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

    /// Jours d'exception exclus des occasions prévues.
    var exceptionDays: Set<Date> {
        get {
            guard let exceptionDaysData,
                let dates = try? JSONDecoder().decode([Date].self, from: exceptionDaysData)
            else { return [] }
            return Set(dates.map { Calendar.habitFlow.startOfDay(for: $0) })
        }
        set {
            exceptionDaysData = Self.encodePausedDays(newValue)
        }
    }

    /// Périodes de vacances ou de suspension programmée.
    var vacations: [HabitVacation] {
        get {
            guard let vacationsData,
                let periods = try? JSONDecoder().decode([HabitVacation].self, from: vacationsData)
            else { return [] }
            return periods.sorted { $0.start < $1.start }
        }
        set {
            vacationsData = try? JSONEncoder().encode(newValue.sorted { $0.start < $1.start })
        }
    }

    /// Indique si un jour tombe dans une période de vacances.
    func isOnVacation(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        let day = calendar.startOfDay(for: date)
        return vacations.contains { $0.contains(day, calendar: calendar) }
    }

    /// Indique si un jour est volontairement exclu (exception ou vacance).
    func isExcluded(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        let day = calendar.startOfDay(for: date)
        if exceptionDays.contains(day) { return true }
        return vacations.contains { $0.contains(day, calendar: calendar) }
    }

    /// Début du cycle de plusieurs semaines contenant une date.
    func cycleStart(containing date: Date, calendar: Calendar = .habitFlow) -> Date {
        let anchor =
            calendar.dateInterval(of: .weekOfYear, for: createdAt)?.start
            ?? calendar.startOfDay(for: createdAt)
        let week =
            calendar.dateInterval(of: .weekOfYear, for: date)?.start
            ?? calendar.startOfDay(for: date)
        let weeks = calendar.dateComponents([.weekOfYear], from: anchor, to: week).weekOfYear ?? 0
        let index = weeks >= 0 ? weeks / clampedCycleWeeks : 0
        return calendar.date(
            byAdding: .weekOfYear,
            value: index * clampedCycleWeeks,
            to: anchor
        ) ?? week
    }

    /// Intervalle de la période (jour, semaine, cycle ou mois) contenant une date.
    func periodInterval(containing date: Date, calendar: Calendar = .habitFlow) -> DateInterval? {
        let day = calendar.startOfDay(for: date)
        switch frequency {
        case .daily, .specificDays:
            guard let end = calendar.date(byAdding: .day, value: 1, to: day) else {
                return nil
            }
            return DateInterval(start: day, end: end)
        case .weekly:
            return calendar.dateInterval(of: .weekOfYear, for: date)
        case .monthly:
            return calendar.dateInterval(of: .month, for: date)
        case .everyNWeeks:
            let start = cycleStart(containing: date, calendar: calendar)
            guard
                let end = calendar.date(
                    byAdding: .weekOfYear,
                    value: clampedCycleWeeks,
                    to: start
                )
            else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    /// Nombre de validations comprises dans la période contenant une date.
    func periodCompletionCount(
        containing date: Date,
        calendar: Calendar = .habitFlow
    ) -> Int {
        guard let interval = periodInterval(containing: date, calendar: calendar) else {
            return completionCount(on: date, calendar: calendar)
        }
        return completions.filter { interval.contains($0.day) }.count
    }

    /// Validations restantes pour la période de la date donnée.
    func remainingCompletions(on date: Date, calendar: Calendar = .habitFlow) -> Int {
        if frequency.usesPeriodTarget {
            return max(0, effectivePeriodTarget - periodCompletionCount(containing: date, calendar: calendar))
        }
        return max(0, clampedDailyTarget - completionCount(on: date, calendar: calendar))
    }

    /// Temps cumulé par jour, hors minuteur en cours.
    var timerProgress: [Date: Int] {
        get { Self.decodeDailyValues(timerProgressData) }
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

    private static func decodeDailyValues(_ data: Data?) -> [Date: Int] {
        guard let data,
            let entries = try? JSONDecoder().decode([TimerProgressEntry].self, from: data)
        else { return [:] }
        let calendar = Calendar.habitFlow
        var result: [Date: Int] = [:]
        for entry in entries where entry.seconds > 0 {
            result[calendar.startOfDay(for: entry.day)] = entry.seconds
        }
        return result
    }

    private static func encodePausedDays(_ days: Set<Date>) -> Data? {
        let calendar = Calendar.habitFlow
        let normalized = days.map { calendar.startOfDay(for: $0) }.sorted()
        return try? JSONEncoder().encode(normalized)
    }

    private static func encodeTimerProgress(_ progress: [Date: Int]) -> Data? {
        let calendar = Calendar.habitFlow
        let entries =
            progress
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
            return "\(min(max(timesPerWeek, 1), 7)) fois par semaine"
        case .everyNWeeks:
            return "\(effectivePeriodTarget) fois par cycle de \(clampedCycleWeeks) semaines"
        case .monthly:
            return "\(clampedTimesPerMonth) fois par mois"
        }
    }

    var reminderWeekdays: [Weekday] {
        switch frequency {
        case .daily, .weekly, .everyNWeeks, .monthly:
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
            cycleWeeks: clampedCycleWeeks,
            timesPerMonth: clampedTimesPerMonth,
            pausedAt: pausedAt,
            pausedDays: pausedDays,
            excludedDays: exceptionDays.union(freezeDays),
            vacations: vacations,
            completions: Set(counts.keys),
            completionCounts: counts,
            timerSeconds: timerProgress
        )
    }

    func completion(on date: Date, calendar: Calendar = .habitFlow) -> HabitCompletion? {
        completions.first { calendar.isDate($0.day, inSameDayAs: date) }
    }

    /// Une journée est terminée lorsque son objectif quotidien est atteint.
    /// Pour une fréquence à objectif de période, une validation suffit à
    /// marquer la journée, l'objectif restant évalué sur la période.
    func isCompleted(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        if frequency.usesPeriodTarget {
            return completionCount(on: date, calendar: calendar) > 0
        }
        return completionCount(on: date, calendar: calendar) >= clampedDailyTarget
    }

    /// Indique si l'objectif de la période est atteint (jour, semaine, cycle ou mois).
    func isTargetReached(on date: Date, calendar: Calendar = .habitFlow) -> Bool {
        if frequency.usesPeriodTarget {
            return periodCompletionCount(containing: date, calendar: calendar) >= effectivePeriodTarget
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
            calendar.isDate(timerRunningSince, inSameDayAs: day)
        {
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
