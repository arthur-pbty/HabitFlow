import Foundation

/// Programmes de séance tout prêts et conseils d'exécution.
struct WorkoutProgram: Identifiable, Hashable, Sendable {
    enum Level: String, Sendable {
        case beginner = "Débutant"
        case intermediate = "Intermédiaire"
        case advanced = "Avancé"
    }

    let id: String
    let name: String
    let level: Level
    let symbolName: String
    let summary: String
    let exercises: [WorkoutExercise]

    /// Copie avec de nouveaux identifiants, pour l'ajouter à une habitude.
    func freshExercises() -> [WorkoutExercise] {
        exercises.map { exercise in
            var copy = exercise
            copy.id = UUID()
            return copy
        }
    }
}

enum WorkoutLibrary {
    static let programs: [WorkoutProgram] = [
        WorkoutProgram(
            id: "starter", name: "Remise en forme", level: .beginner,
            symbolName: "figure.walk",
            summary: "Tout le corps, sans matériel, pour reprendre en douceur.",
            exercises: [
                .reps(20, "Jumping jacks"),
                .reps(10, "Squats"),
                .reps(8, "Pompes sur les genoux"),
                .duration(20, "Gainage"),
                .reps(10, "Fentes")
            ]
        ),
        WorkoutProgram(
            id: "abs", name: "Abdos", level: .beginner,
            symbolName: "figure.core.training",
            summary: "Sangle abdominale et dos, 10 minutes.",
            exercises: [
                .reps(15, "Crunchs"),
                .duration(30, "Gainage"),
                .reps(20, "Mountain climbers"),
                .duration(20, "Gainage latéral", sets: 2),
                .reps(12, "Relevés de jambes")
            ]
        ),
        WorkoutProgram(
            id: "upper", name: "Haut du corps", level: .intermediate,
            symbolName: "figure.strengthtraining.traditional",
            summary: "Pectoraux, épaules, bras.",
            exercises: [
                .reps(15, "Pompes", sets: 3),
                .reps(12, "Dips sur chaise", sets: 3),
                .reps(10, "Pompes diamant", sets: 2),
                .duration(45, "Gainage")
            ]
        ),
        WorkoutProgram(
            id: "lower", name: "Bas du corps", level: .intermediate,
            symbolName: "figure.step.training",
            summary: "Cuisses, fessiers, mollets.",
            exercises: [
                .reps(20, "Squats", sets: 3),
                .reps(12, "Fentes", sets: 3),
                .reps(15, "Pont fessier", sets: 2),
                .duration(45, "Chaise"),
                .reps(20, "Mollets")
            ]
        ),
        WorkoutProgram(
            id: "hiit", name: "Cardio express", level: .advanced,
            symbolName: "bolt.heart.fill",
            summary: "Court et intense, idéal avec 15 s de repos.",
            exercises: [
                .duration(40, "Burpees", sets: 3),
                .duration(40, "Mountain climbers", sets: 3),
                .duration(40, "Jumping jacks", sets: 3),
                .duration(40, "Squats sautés", sets: 3)
            ]
        ),
        WorkoutProgram(
            id: "max", name: "Test de max", level: .advanced,
            symbolName: "trophy.fill",
            summary: "Une fois par mois : mesurez vos progrès.",
            exercises: [
                WorkoutExercise(name: "Pompes", kind: .reps, reps: 20, isMax: true),
                WorkoutExercise(name: "Squats", kind: .reps, reps: 30, isMax: true),
                WorkoutExercise(name: "Gainage", kind: .duration, seconds: 60, isMax: true)
            ]
        )
    ]

    private static let tips: [String: String] = [
        "pompes": "Mains sous les épaules, corps gainé de la tête aux talons. Descendez la poitrine près du sol, puis poussez.",
        "pompes sur les genoux": "Comme une pompe classique, genoux au sol. Gardez le dos droit, hanches alignées.",
        "pompes diamant": "Mains rapprochées sous la poitrine, pouces et index formant un losange. Coudes le long du corps.",
        "squats": "Pieds largeur d'épaules, poussez les fesses en arrière comme pour vous asseoir, genoux dans l'axe des pieds, dos droit.",
        "squats sautés": "Un squat, puis une poussée explosive vers le haut. Réception souple, genoux légèrement fléchis.",
        "fentes": "Un grand pas en avant, descendez jusqu'à ce que les deux genoux forment un angle droit. Alternez les jambes.",
        "gainage": "Sur les avant-bras, coudes sous les épaules, corps aligné. Serrez abdos et fessiers, respirez calmement.",
        "gainage latéral": "Sur un avant-bras, corps de profil et aligné. Hanches hautes. Changez de côté à chaque série.",
        "chaise": "Dos contre un mur, cuisses parallèles au sol, genoux à angle droit. Tenez sans poser les mains.",
        "jumping jacks": "Sautez en écartant bras et jambes, puis revenez. Rythme régulier, réception sur l'avant du pied.",
        "burpees": "Accroupi, mains au sol, jambes en arrière en planche, retour accroupi puis saut bras en l'air.",
        "mountain climbers": "En position de pompe, ramenez les genoux vers la poitrine l'un après l'autre, rapidement, bassin stable.",
        "crunchs": "Sur le dos, genoux fléchis. Enroulez le haut du dos en soufflant, sans tirer sur la nuque.",
        "relevés de jambes": "Sur le dos, jambes tendues. Montez-les à la verticale puis redescendez lentement sans toucher le sol.",
        "dips sur chaise": "Mains sur le bord d'une chaise stable, fesses dans le vide. Fléchissez les coudes vers l'arrière, puis poussez.",
        "pont fessier": "Sur le dos, genoux fléchis. Montez le bassin en serrant les fessiers, tenez une seconde, redescendez.",
        "mollets": "Debout, montez sur la pointe des pieds, tenez une seconde, redescendez lentement.",
        "tractions": "Prise un peu plus large que les épaules. Montez le menton au-dessus de la barre, redescendez bras tendus.",
        "montées de genoux": "Sur place, montez les genoux à hauteur de hanches en alternance, bras dynamiques.",
        "rotations des bras": "Bras tendus sur les côtés, faites de grands cercles vers l'avant puis vers l'arrière.",
        "étirement des quadriceps": "Debout, attrapez une cheville derrière vous, genoux serrés. Changez de jambe à mi-temps.",
        "étirement des ischios": "Jambe tendue sur un appui bas, penchez le buste en avant dos droit. Changez de jambe à mi-temps.",
        "étirement des épaules": "Ramenez un bras tendu contre la poitrine avec l'autre main. Changez de bras à mi-temps.",
        "planche": "Sur les avant-bras, coudes sous les épaules, corps aligné. Serrez abdos et fessiers.",
        "corde à sauter": "Petits sauts sur l'avant du pied, poignets qui tournent, coudes près du corps."
    ]

    /// Conseil d'exécution pour un exercice, s'il est connu.
    static func tip(for name: String) -> String? {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let tip = tips[key] { return tip }
        // « Pompes larges » → conseil des pompes.
        return
            tips
            .filter { key.hasPrefix($0.key) }
            .max { $0.key.count < $1.key.count }?
            .value
    }
}
