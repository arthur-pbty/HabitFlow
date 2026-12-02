import Foundation

/// Représentation stable des jours de la semaine.
///
/// La valeur brute correspond à `Calendar.component(.weekday, from:)` :
/// 1 = dimanche, 2 = lundi, …, 7 = samedi.
enum Weekday: Int, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case sunday = 1
    case monday
    case tuesday
    case wednesday
    case thursday
    case friday
    case saturday

    var id: Int { rawValue }

    /// Ordre d'affichage français, semaine commençant le lundi.
    static let mondayFirst: [Weekday] = [
        .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
    ]

    var shortName: String {
        switch self {
        case .sunday: "Dim"
        case .monday: "Lun"
        case .tuesday: "Mar"
        case .wednesday: "Mer"
        case .thursday: "Jeu"
        case .friday: "Ven"
        case .saturday: "Sam"
        }
    }

    var letter: String {
        switch self {
        case .sunday: "D"
        case .monday: "L"
        case .tuesday: "M"
        case .wednesday: "M"
        case .thursday: "J"
        case .friday: "V"
        case .saturday: "S"
        }
    }

    var name: String {
        switch self {
        case .sunday: "Dimanche"
        case .monday: "Lundi"
        case .tuesday: "Mardi"
        case .wednesday: "Mercredi"
        case .thursday: "Jeudi"
        case .friday: "Vendredi"
        case .saturday: "Samedi"
        }
    }

    /// Libellé compact d'un ensemble de jours, dans l'ordre français.
    static func compactDescription(of days: Set<Weekday>) -> String {
        let ordered = mondayFirst.filter { days.contains($0) }
        if ordered.count == 7 { return "Tous les jours" }
        if ordered == [.monday, .tuesday, .wednesday, .thursday, .friday] {
            return "En semaine"
        }
        if ordered == [.saturday, .sunday] { return "Le week-end" }
        return ordered.map(\.shortName).joined(separator: ", ")
    }
}
