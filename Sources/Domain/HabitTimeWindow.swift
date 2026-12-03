import Foundation

/// Créneau horaire dans lequel une habitude doit être faite, par exemple
/// « avant 8 h » pour se lever tôt.
///
/// Le créneau tient dans une seule journée : il commence à `startMinutes` et
/// se termine juste avant `endMinutes`, en minutes depuis minuit. Une
/// validation du jour n'est acceptée que pendant le créneau ; les journées
/// passées restent modifiables depuis le calendrier.
struct HabitTimeWindow: Codable, Hashable, Sendable {
    /// Durée minimale, pour qu'un créneau reste réalisable.
    static let minimumLength = 15
    static let minutesPerDay = 1_440

    /// Créneau proposé par défaut : avant 8 h.
    static let morning = HabitTimeWindow(startMinutes: 0, endMinutes: 8 * 60)

    let startMinutes: Int
    let endMinutes: Int

    init(startMinutes: Int, endMinutes: Int) {
        let start = min(max(startMinutes, 0), Self.minutesPerDay - Self.minimumLength)
        self.startMinutes = start
        self.endMinutes = min(max(endMinutes, start + Self.minimumLength), Self.minutesPerDay)
    }

    enum Phase: Equatable, Sendable {
        /// Le créneau n'a pas encore commencé.
        case upcoming
        case open
        /// Le créneau est terminé pour aujourd'hui.
        case closed
    }

    func phase(at date: Date, calendar: Calendar = .habitFlow) -> Phase {
        let minutes = Self.minutes(of: date, calendar: calendar)
        if minutes < startMinutes { return .upcoming }
        if minutes >= endMinutes { return .closed }
        return .open
    }

    func contains(_ date: Date, calendar: Calendar = .habitFlow) -> Bool {
        phase(at: date, calendar: calendar) == .open
    }

    /// « avant 8:00 », « après 18:00 » ou « 6:30 – 8:00 ».
    var label: String {
        if startMinutes == 0 { return "avant \(Self.format(endMinutes))" }
        if endMinutes == Self.minutesPerDay { return "après \(Self.format(startMinutes))" }
        return "\(Self.format(startMinutes)) – \(Self.format(endMinutes))"
    }

    /// Message affiché quand une validation est refusée.
    func refusalMessage(at date: Date, calendar: Calendar = .habitFlow) -> String {
        switch phase(at: date, calendar: calendar) {
        case .upcoming:
            "Le créneau commence à \(Self.format(startMinutes)). Cette habitude se valide \(label)."
        case .closed:
            "Le créneau est passé pour aujourd'hui. Cette habitude se valide \(label)."
        case .open:
            ""
        }
    }

    static func minutes(of date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    /// « 8:00 », « 23:59 » ; minuit en fin de créneau s'écrit « 24:00 ».
    static func format(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}
