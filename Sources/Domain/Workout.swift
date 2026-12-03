import Foundation

/// Un exercice d'une séance : un nombre de répétitions (« 20 pompes ») ou une
/// durée (« 1 min de gainage »), éventuellement répété en plusieurs séries.
struct WorkoutExercise: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case reps
        case duration

        var id: String { rawValue }

        var title: String {
            switch self {
            case .reps: "Répétitions"
            case .duration: "Durée"
            }
        }
    }

    static let maxReps = 999
    static let minSeconds = 5
    static let maxSeconds = 3_600
    static let maxSets = 20

    var id: UUID
    var name: String
    var kind: Kind
    var reps: Int
    var seconds: Int
    var sets: Int
    /// « Au maximum » : pompes jusqu'à l'échec, gainage le plus long
    /// possible. Optionnel pour relire les anciennes données.
    var isMax: Bool?

    init(
        id: UUID = UUID(),
        name: String,
        kind: Kind = .reps,
        reps: Int = 10,
        seconds: Int = 60,
        sets: Int = 1,
        isMax: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.reps = reps
        self.seconds = seconds
        self.sets = sets
        self.isMax = isMax
    }

    var isMaxEffort: Bool { isMax == true }

    static func reps(_ count: Int, _ name: String, sets: Int = 1) -> WorkoutExercise {
        WorkoutExercise(name: name, kind: .reps, reps: count, sets: sets)
    }

    static func duration(_ seconds: Int, _ name: String, sets: Int = 1) -> WorkoutExercise {
        WorkoutExercise(name: name, kind: .duration, seconds: seconds, sets: sets)
    }

    /// Valeurs bornées, utilisées partout ailleurs.
    var clampedReps: Int { min(max(reps, 1), Self.maxReps) }
    var clampedSeconds: Int { min(max(seconds, Self.minSeconds), Self.maxSeconds) }
    var clampedSets: Int { min(max(sets, 1), Self.maxSets) }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Exercice" : trimmed
    }

    /// « 20 », « 1 min », « 45 s ».
    var amountLabel: String {
        if isMaxEffort { return "max" }
        switch kind {
        case .reps:
            return "\(clampedReps)"
        case .duration:
            return Self.durationLabel(clampedSeconds)
        }
    }

    /// « ×20 », « 3 × 20 », « 1 min », « 3 × 45 s ».
    var compactLabel: String {
        if isMaxEffort {
            return clampedSets > 1 ? "\(clampedSets) × max" : "max"
        }
        let amount = kind == .reps ? "×\(clampedReps)" : amountLabel
        guard clampedSets > 1 else { return amount }
        return kind == .reps ? "\(clampedSets) × \(clampedReps)" : "\(clampedSets) × \(amountLabel)"
    }

    static func durationLabel(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let rest = seconds % 60
        if minutes == 0 { return "\(rest) s" }
        if rest == 0 { return "\(minutes) min" }
        return "\(minutes) min \(rest) s"
    }
}

/// Une étape de la séance : un exercice et un numéro de série.
struct WorkoutStep: Hashable, Identifiable, Sendable {
    let index: Int
    let exercise: WorkoutExercise
    /// Série courante, à partir de 1.
    let set: Int

    var id: Int { index }

    var setLabel: String? {
        exercise.clampedSets > 1 ? "Série \(set)/\(exercise.clampedSets)" : nil
    }
}

/// Règles d'une séance : les exercices sont enchaînés dans l'ordre, et la
/// progression du jour est le nombre d'étapes faites.
enum WorkoutPlan {
    static let maxExercises = 30

    /// Séance d'exemple proposée à la création.
    static let example: [WorkoutExercise] = [
        .reps(20, "Pompes"),
        .reps(20, "Squats"),
        .duration(60, "Gainage")
    ]

    static func steps(for exercises: [WorkoutExercise]) -> [WorkoutStep] {
        var steps: [WorkoutStep] = []
        for exercise in exercises.prefix(maxExercises) {
            for set in 1...exercise.clampedSets {
                steps.append(WorkoutStep(index: steps.count, exercise: exercise, set: set))
            }
        }
        return steps
    }

    static func stepCount(for exercises: [WorkoutExercise]) -> Int {
        exercises.prefix(maxExercises).reduce(0) { $0 + $1.clampedSets }
    }

    static func clampedProgress(_ done: Int, exercises: [WorkoutExercise]) -> Int {
        min(max(done, 0), stepCount(for: exercises))
    }

    static func fraction(done: Int, exercises: [WorkoutExercise]) -> Double {
        let total = stepCount(for: exercises)
        guard total > 0 else { return 0 }
        return Double(clampedProgress(done, exercises: exercises)) / Double(total)
    }

    /// Durée estimée en secondes : 3 s par répétition, plus les durées.
    static func estimatedSeconds(for exercises: [WorkoutExercise]) -> Int {
        exercises.prefix(maxExercises).reduce(0) { total, exercise in
            let perSet = exercise.kind == .reps ? exercise.clampedReps * 3 : exercise.clampedSeconds
            return total + perSet * exercise.clampedSets
        }
    }

    /// « 3 exercices · ~3 min ».
    static func summary(for exercises: [WorkoutExercise]) -> String {
        let count = min(exercises.count, maxExercises)
        guard count > 0 else { return "Aucun exercice" }
        let minutes = max(1, Int((Double(estimatedSeconds(for: exercises)) / 60).rounded()))
        return "\(count) exercice\(count > 1 ? "s" : "") · ~\(minutes) min"
    }
}

// MARK: - Saisie rapide

/// Transforme une saisie libre en exercices :
/// « 20 pompes, 3x15 squats, 1 min de gainage, 45 s planche ».
enum WorkoutParser {
    static func parseList(_ text: String) -> [WorkoutExercise] {
        chunks(of: text).compactMap(parse)
    }

    static func parse(_ raw: String) -> WorkoutExercise? {
        let text =
            raw
            .replacingOccurrences(of: "×", with: "x")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !text.isEmpty else { return nil }

        // « max pompes », « pompes max », « gainage max », « 3x max pompes »
        if let m = match(#"^(?:(\d+)\s*x\s*)?max(?:imum)?\s+(?:de\s+|d')?(.+)$"#, text)
            ?? match(#"^()(.+?)\s+(?:au\s+)?max(?:imum)?$"#, text)
        {
            let exerciseName = name(m[1])
            let sets = Int(m[0]) ?? 1
            let holds = ["gainage", "planche", "chaise", "suspension", "pont"]
                .contains { exerciseName.lowercased().contains($0) }
            var exercise =
                holds
                ? WorkoutExercise.duration(60, exerciseName, sets: sets)
                : WorkoutExercise.reps(20, exerciseName, sets: sets)
            exercise.isMax = true
            return exercise.clamped
        }

        // 3x20 pompes
        if let m = match(#"^(\d+)\s*x\s*(\d+)\s+(.+)$"#, text) {
            return .reps(Int(m[1]) ?? 10, name(m[2]), sets: Int(m[0]) ?? 1).clamped
        }
        // 1 min de gainage / 1,5 min gainage / 2 minutes planche
        if let m = match(#"^(\d+(?:[.,]\d+)?)\s*(?:minutes?|mins?|mn|m)\s+(.+)$"#, text) {
            return .duration(minutesToSeconds(m[0]), name(m[1])).clamped
        }
        // 45 s planche / 30 sec de gainage
        if let m = match(#"^(\d+)\s*(?:secondes?|secs?|s)\s+(.+)$"#, text) {
            return .duration(Int(m[0]) ?? 30, name(m[1])).clamped
        }
        // 20 pompes
        if let m = match(#"^(\d+)\s+(.+)$"#, text) {
            return .reps(Int(m[0]) ?? 10, name(m[1])).clamped
        }
        // gainage 1 min / planche 45 s
        if let m = match(#"^(.+?)\s*:?\s+(\d+(?:[.,]\d+)?)\s*(?:minutes?|mins?|mn|m)$"#, text) {
            return .duration(minutesToSeconds(m[1]), name(m[0])).clamped
        }
        if let m = match(#"^(.+?)\s*:?\s+(\d+)\s*(?:secondes?|secs?|s)$"#, text) {
            return .duration(Int(m[1]) ?? 30, name(m[0])).clamped
        }
        // pompes x20 / squats 3x15 / tractions 8
        if let m = match(#"^(.+?)\s*:?\s+(\d+)\s*x\s*(\d+)$"#, text) {
            return .reps(Int(m[2]) ?? 10, name(m[0]), sets: Int(m[1]) ?? 1).clamped
        }
        if let m = match(#"^(.+?)\s*:?\s*x?\s*(\d+)$"#, text) {
            return .reps(Int(m[1]) ?? 10, name(m[0])).clamped
        }
        return .reps(10, name(text))
    }

    /// Découpe sur les virgules, retours à la ligne, « puis », « et », et
    /// avant chaque nombre qui commence un nouvel exercice
    /// (« 20 pompes 20 squats » → deux exercices).
    static func chunks(of text: String) -> [String] {
        var normalized =
            text
            .replacingOccurrences(of: "×", with: "x")
            // « 1,5 min » : la virgule décimale n'est pas un séparateur.
            .replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        for separator in [" puis ", " et ", " + ", "+"] {
            normalized = normalized.replacingOccurrences(of: separator, with: ",", options: .caseInsensitive)
        }
        let coarse =
            normalized
            .components(separatedBy: CharacterSet(charactersIn: ",;\n•"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var result: [String] = []
        for part in coarse {
            var current: [String] = []
            var sawWordAfterNumber = false
            var sawNumber = false
            for token in part.split(separator: " ").map(String.init) {
                let isMaxToken = token.lowercased() == "max"
                let startsWithDigit = token.first?.isNumber == true || isMaxToken
                let previous = current.last?.lowercased() ?? ""
                let afterTrailingMax = previous == "max" && current.count > 1 && token.first?.isNumber == true
                if startsWithDigit, sawWordAfterNumber || afterTrailingMax, previous != "x" {
                    result.append(current.joined(separator: " "))
                    current = []
                    sawWordAfterNumber = false
                    sawNumber = false
                }
                current.append(token)
                if startsWithDigit {
                    sawNumber = true
                } else if sawNumber, !isUnit(token) {
                    sawWordAfterNumber = true
                }
            }
            if !current.isEmpty {
                result.append(current.joined(separator: " "))
            }
        }
        return result
    }

    private static func isUnit(_ token: String) -> Bool {
        ["x", "min", "mins", "minute", "minutes", "mn", "m", "s", "sec", "secs", "seconde", "secondes", "de", "d'"]
            .contains(token.lowercased())
    }

    private static func minutesToSeconds(_ text: String) -> Int {
        let value = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 1
        return Int((value * 60).rounded())
    }

    private static func name(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["de ", "d'", "d’"] where text.lowercased().hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = text.first else { return "Exercice" }
        return first.uppercased() + text.dropFirst()
    }

    /// Groupes capturés, sans le match complet.
    private static func match(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        guard let result = regex.firstMatch(in: text, range: range) else { return nil }
        return (1..<result.numberOfRanges).map { index in
            guard let swiftRange = Range(result.range(at: index), in: text) else { return "" }
            return String(text[swiftRange])
        }
    }
}

extension WorkoutExercise {
    /// Copie aux valeurs bornées.
    var clamped: WorkoutExercise {
        var copy = self
        copy.reps = clampedReps
        copy.seconds = clampedSeconds
        copy.sets = clampedSets
        return copy
    }
}

// MARK: - Programmes en rotation

/// Un programme de séance. Une habitude peut en avoir plusieurs, enchaînés
/// en rotation (« Haut du corps », puis « Bas du corps »…).
struct WorkoutRoutine: Codable, Hashable, Identifiable, Sendable {
    static let maxRoutines = 7

    var id: UUID
    var name: String
    var exercises: [WorkoutExercise]

    init(id: UUID = UUID(), name: String, exercises: [WorkoutExercise] = []) {
        self.id = id
        self.name = name
        self.exercises = exercises
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Séance" : trimmed
    }

    static func defaultName(at index: Int) -> String {
        let letters = Array("ABCDEFG")
        return "Séance \(letters[min(max(index, 0), letters.count - 1)])"
    }
}

extension WorkoutPlan {
    /// Échauffement proposé avant la séance (identifiants fixes).
    static let warmup: [WorkoutExercise] = [
        WorkoutExercise(id: UUID(uuidString: "6F1C0000-0000-4000-8000-000000000001")!, name: "Montées de genoux", kind: .duration, seconds: 30),
        WorkoutExercise(id: UUID(uuidString: "6F1C0000-0000-4000-8000-000000000002")!, name: "Rotations des bras", kind: .duration, seconds: 30),
        WorkoutExercise(id: UUID(uuidString: "6F1C0000-0000-4000-8000-000000000003")!, name: "Jumping jacks", kind: .duration, seconds: 30)
    ]

    /// Étirements proposés après la séance (identifiants fixes).
    static let cooldown: [WorkoutExercise] = [
        WorkoutExercise(id: UUID(uuidString: "6F1C0000-0000-4000-8000-000000000011")!, name: "Étirement des quadriceps", kind: .duration, seconds: 30),
        WorkoutExercise(id: UUID(uuidString: "6F1C0000-0000-4000-8000-000000000012")!, name: "Étirement des ischios", kind: .duration, seconds: 30),
        WorkoutExercise(id: UUID(uuidString: "6F1C0000-0000-4000-8000-000000000013")!, name: "Étirement des épaules", kind: .duration, seconds: 30)
    ]

    static let routineExtrasIDs: Set<UUID> = Set((warmup + cooldown).map(\.id))

    /// Exercices réellement enchaînés : échauffement, programme, étirements.
    static func sessionExercises(
        _ routine: [WorkoutExercise],
        warmup includeWarmup: Bool,
        cooldown includeCooldown: Bool
    ) -> [WorkoutExercise] {
        guard !routine.isEmpty else { return [] }
        return (includeWarmup ? warmup : []) + routine + (includeCooldown ? cooldown : [])
    }

    /// Séances terminées avant de proposer une augmentation.
    static let sessionsBeforeIncrease = 3
    /// Repos par défaut entre deux étapes, en secondes.
    static let defaultRestSeconds = 30
    static let maxRestSeconds = 300

    /// Programme du jour : la rotation avance d'un cran à chaque journée de
    /// séance validée, et reste stable pendant la journée.
    static func routineIndex(completedSessionsBefore count: Int, routineCount: Int) -> Int {
        guard routineCount > 1 else { return 0 }
        return max(count, 0) % routineCount
    }

    /// Version un peu plus difficile d'un programme : +10 % de répétitions
    /// (au moins +1), +5 s sous la minute puis +10 s pour les durées.
    static func progressed(_ exercises: [WorkoutExercise]) -> [WorkoutExercise] {
        exercises.map { exercise in
            var copy = exercise.clamped
            guard !copy.isMaxEffort else { return copy }
            switch copy.kind {
            case .reps:
                let increase = max(1, Int((Double(copy.reps) * 0.1).rounded()))
                copy.reps = min(copy.reps + increase, WorkoutExercise.maxReps)
            case .duration:
                let increase = copy.seconds < 60 ? 5 : 10
                copy.seconds = min(copy.seconds + increase, WorkoutExercise.maxSeconds)
            }
            return copy
        }
    }
}

// MARK: - Performances

/// Ce qui a vraiment été fait sur une étape de séance.
struct WorkoutLogEntry: Codable, Hashable, Sendable {
    var day: Date
    var exerciseID: UUID
    var exerciseName: String
    var kind: WorkoutExercise.Kind
    /// Répétitions faites, ou secondes tenues.
    var value: Int
    /// Index de l'étape dans la séance du jour.
    var step: Int
}

struct WorkoutLoggedExercise: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let kind: WorkoutExercise.Kind
}

struct WorkoutDayTotal: Identifiable, Hashable, Sendable {
    let day: Date
    /// Somme sur toutes les séries du jour.
    let total: Int
    /// Meilleure série du jour.
    let best: Int

    var id: Date { day }
}

enum WorkoutHistory {
    /// Journal conservé sur un peu plus d'un an.
    static let retentionDays = 400

    static func dailyTotals(
        _ entries: [WorkoutLogEntry],
        exerciseID: UUID,
        calendar: Calendar = .habitFlow
    ) -> [WorkoutDayTotal] {
        let grouped = Dictionary(grouping: entries.filter { $0.exerciseID == exerciseID }) {
            calendar.startOfDay(for: $0.day)
        }
        return
            grouped
            .map { day, items in
                WorkoutDayTotal(
                    day: day,
                    total: items.reduce(0) { $0 + max(0, $1.value) },
                    best: items.map(\.value).max() ?? 0
                )
            }
            .sorted { $0.day < $1.day }
    }

    /// Meilleure série d'un exercice depuis une date.
    static func best(
        _ entries: [WorkoutLogEntry],
        exerciseID: UUID,
        since start: Date? = nil,
        calendar: Calendar = .habitFlow
    ) -> Int {
        let from = start.map { calendar.startOfDay(for: $0) }
        return
            entries
            .filter { $0.exerciseID == exerciseID && (from == nil || $0.day >= from!) }
            .map(\.value)
            .max() ?? 0
    }

    /// Exercices présents dans le journal, le plus récent d'abord.
    static func exercises(in entries: [WorkoutLogEntry]) -> [WorkoutLoggedExercise] {
        var seen: Set<UUID> = []
        var result: [WorkoutLoggedExercise] = []
        for entry in entries.sorted(by: { $0.day > $1.day }) where !seen.contains(entry.exerciseID) {
            seen.insert(entry.exerciseID)
            result.append(WorkoutLoggedExercise(id: entry.exerciseID, name: entry.exerciseName, kind: entry.kind))
        }
        return result
    }

    static func pruned(_ entries: [WorkoutLogEntry], now: Date, calendar: Calendar = .habitFlow) -> [WorkoutLogEntry] {
        guard let limit = calendar.date(byAdding: .day, value: -retentionDays, to: calendar.startOfDay(for: now)) else {
            return entries
        }
        return entries.filter { $0.day >= limit }
    }
}
