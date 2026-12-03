import Foundation

/// Modèle d'habitude prêt à l'emploi, proposé lors de la création.
struct HabitTemplate: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let details: String
    let goal: String
    let symbolName: String
    let colorHex: String
    let category: HabitCategory
    let timeOfDay: TimeOfDay
    let frequency: HabitFrequency
    var weekdays: Set<Weekday> = Set(Weekday.allCases)
    var timesPerWeek: Int = 3
    var dailyTarget: Int = 1
    let completionMode: HabitCompletionMode
    var timerMinutes: Int = 10
    var quantityGoal: Int = 1
    var quantityUnit: String = ""
    var quantityStep: Int = 1
    var healthMetric: HealthMetric = .none
    var workoutExercises: [WorkoutExercise] = []
}

enum HabitTemplateLibrary {
    static let all: [HabitTemplate] = [
        HabitTemplate(
            id: "water", name: "Boire de l'eau", details: "Rester hydraté tout au long de la journée.",
            goal: "8 verres", symbolName: "drop.fill", colorHex: "#4A90D9",
            category: .health, timeOfDay: .anytime, frequency: .daily,
            completionMode: .quantity, quantityGoal: 8, quantityUnit: "verres", quantityStep: 1
        ),
        HabitTemplate(
            id: "steps", name: "Marcher 8 000 pas", details: "Synchronisé avec l'app Santé si autorisé.",
            goal: "8 000 pas", symbolName: "figure.walk", colorHex: "#3E9C7A",
            category: .sport, timeOfDay: .anytime, frequency: .daily,
            completionMode: .quantity, quantityGoal: 8_000, quantityUnit: "pas", quantityStep: 500,
            healthMetric: .steps
        ),
        HabitTemplate(
            id: "meditate", name: "Méditer", details: "Quelques minutes de calme et de respiration.",
            goal: "10 minutes", symbolName: "leaf.fill", colorHex: "#7B68C9",
            category: .mind, timeOfDay: .morning, frequency: .daily,
            completionMode: .timer, timerMinutes: 10
        ),
        HabitTemplate(
            id: "read", name: "Lire", details: "Un moment de lecture, livre ou liseuse.",
            goal: "20 pages", symbolName: "book.fill", colorHex: "#C9733E",
            category: .learning, timeOfDay: .evening, frequency: .daily,
            completionMode: .quantity, quantityGoal: 20, quantityUnit: "pages", quantityStep: 5
        ),
        HabitTemplate(
            id: "workout", name: "Séance de sport", details: "Renforcement, course, vélo ou natation.",
            goal: "3 séances", symbolName: "dumbbell.fill", colorHex: "#D94A4A",
            category: .sport, timeOfDay: .anytime, frequency: .weekly,
            timesPerWeek: 3, completionMode: .simple
        ),
        HabitTemplate(
            id: "homeworkout", name: "Renforcement maison", details: "Pompes, squats et gainage, sans matériel.",
            goal: "", symbolName: "figure.strengthtraining.functional", colorHex: "#D94A4A",
            category: .sport, timeOfDay: .anytime, frequency: .daily,
            completionMode: .workout,
            workoutExercises: WorkoutPlan.example
        ),
        HabitTemplate(
            id: "wakeup", name: "Réveil musculaire", details: "Cinq minutes pour bien démarrer la journée.",
            goal: "", symbolName: "sunrise.fill", colorHex: "#E0A33C",
            category: .sport, timeOfDay: .morning, frequency: .daily,
            completionMode: .workout,
            workoutExercises: [
                .reps(30, "Jumping jacks"),
                .reps(15, "Squats"),
                .reps(10, "Fentes"),
                .duration(30, "Gainage")
            ]
        ),
        HabitTemplate(
            id: "coffee", name: "Café", details: "Pas plus de deux tasses par jour.",
            goal: "", symbolName: "cup.and.saucer.fill", colorHex: "#9C6B3E",
            category: .health, timeOfDay: .anytime, frequency: .daily,
            completionMode: .limit, quantityGoal: 2, quantityUnit: "tasses", quantityStep: 1
        ),
        HabitTemplate(
            id: "nosmoke", name: "Arrêter de fumer", details: "Chaque jour sans cigarette compte tout seul.",
            goal: "", symbolName: "nosign", colorHex: "#5B7CD6",
            category: .health, timeOfDay: .anytime, frequency: .daily,
            completionMode: .quit
        ),
        HabitTemplate(
            id: "nosugar", name: "Moins de sucre", details: "Pas de sucreries ni de sodas.",
            goal: "", symbolName: "birthday.cake", colorHex: "#E0508A",
            category: .health, timeOfDay: .anytime, frequency: .daily,
            completionMode: .quit
        ),
        HabitTemplate(
            id: "exercise", name: "Bouger 30 minutes", details: "Minutes d'exercice suivies par l'iPhone ou l'Apple Watch.",
            goal: "30 min", symbolName: "figure.run", colorHex: "#E08D3C",
            category: .sport, timeOfDay: .anytime, frequency: .daily,
            completionMode: .quantity, quantityGoal: 30, quantityUnit: "min", quantityStep: 5,
            healthMetric: .exerciseMinutes
        ),
        HabitTemplate(
            id: "stretch", name: "S'étirer", details: "Quelques étirements au réveil.",
            goal: "5 minutes", symbolName: "figure.flexibility", colorHex: "#3EA7A0",
            category: .health, timeOfDay: .morning, frequency: .daily,
            completionMode: .timer, timerMinutes: 5
        ),
        HabitTemplate(
            id: "vitamins", name: "Prendre ses vitamines", details: "Avec le petit-déjeuner.",
            goal: "", symbolName: "pills.fill", colorHex: "#E0B83C",
            category: .health, timeOfDay: .morning, frequency: .daily,
            completionMode: .simple
        ),
        HabitTemplate(
            id: "journal", name: "Écrire son journal", details: "Trois lignes sur la journée.",
            goal: "3 lignes", symbolName: "pencil.and.scribble", colorHex: "#8A6BD1",
            category: .mind, timeOfDay: .evening, frequency: .daily,
            completionMode: .simple
        ),
        HabitTemplate(
            id: "noscreen", name: "Pas d'écran avant de dormir", details: "Poser le téléphone 30 minutes avant le coucher.",
            goal: "", symbolName: "iphone.slash", colorHex: "#5B7CD6",
            category: .health, timeOfDay: .evening, frequency: .daily,
            completionMode: .simple
        ),
        HabitTemplate(
            id: "language", name: "Apprendre une langue", details: "Vocabulaire, application ou podcast.",
            goal: "15 minutes", symbolName: "character.bubble.fill", colorHex: "#3E86C9",
            category: .learning, timeOfDay: .anytime, frequency: .specificDays,
            weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday],
            completionMode: .timer, timerMinutes: 15
        ),
        HabitTemplate(
            id: "tidy", name: "Ranger 10 minutes", details: "Un coin de la maison à la fois.",
            goal: "", symbolName: "sparkles", colorHex: "#6BAF5B",
            category: .home, timeOfDay: .evening, frequency: .daily,
            completionMode: .timer, timerMinutes: 10
        ),
        HabitTemplate(
            id: "call", name: "Appeler un proche", details: "Prendre des nouvelles de quelqu'un.",
            goal: "", symbolName: "phone.fill", colorHex: "#D96BA0",
            category: .social, timeOfDay: .anytime, frequency: .weekly,
            timesPerWeek: 1, completionMode: .simple
        ),
        HabitTemplate(
            id: "budget", name: "Noter ses dépenses", details: "Garder un œil sur son budget.",
            goal: "", symbolName: "eurosign.circle.fill", colorHex: "#4C9C6B",
            category: .finance, timeOfDay: .evening, frequency: .daily,
            completionMode: .simple
        ),
        HabitTemplate(
            id: "deepwork", name: "Travail concentré", details: "Une session sans notifications.",
            goal: "50 minutes", symbolName: "brain", colorHex: "#5B6BD6",
            category: .work, timeOfDay: .morning, frequency: .specificDays,
            weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday],
            completionMode: .timer, timerMinutes: 50
        )
    ]

    /// Modèles regroupés par catégorie, dans l'ordre des catégories.
    static var grouped: [HabitTemplateGroup] {
        HabitCategory.allCases.compactMap { category in
            let templates = all.filter { $0.category == category }
            return templates.isEmpty ? nil : HabitTemplateGroup(category: category, templates: templates)
        }
    }
}

struct HabitTemplateGroup: Identifiable, Sendable {
    let category: HabitCategory
    let templates: [HabitTemplate]

    var id: String { category.rawValue }
}
