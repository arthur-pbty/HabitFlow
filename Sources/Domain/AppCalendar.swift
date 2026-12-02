import Foundation

extension Calendar {
    /// Calendrier de référence de l'application.
    ///
    /// Le fuseau horaire reste celui de l'appareil ; la locale et le premier
    /// jour de la semaine sont fixés pour garantir une lecture française
    /// cohérente (semaine du lundi au dimanche).
    static var habitFlow: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "fr_FR")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }
}
