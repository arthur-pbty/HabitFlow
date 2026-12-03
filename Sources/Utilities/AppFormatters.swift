import Foundation

enum AppFormatters {
    static let frenchLocale = Locale(identifier: "fr_FR")

    static func fullDate(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .weekday(.wide)
                .day()
                .month(.wide)
                .locale(frenchLocale)
        ).capitalizedFirst
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .day()
                .month(.abbreviated)
                .locale(frenchLocale)
        )
    }

    static func monthYear(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .month(.wide)
                .year()
                .locale(frenchLocale)
        ).capitalizedFirst
    }

    static func weekdayLong(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).locale(frenchLocale)).capitalizedFirst
    }

    static func time(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", min(max(hour, 0), 23), min(max(minute, 0), 59))
    }

    /// Durée compacte, par exemple « 10 min » ou « 1 h 30 ».
    static func compactDuration(seconds: Int) -> String {
        let totalMinutes = max(0, seconds) / 60
        if totalMinutes < 60 {
            return "\(max(1, totalMinutes)) min"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if minutes == 0 { return "\(hours) h" }
        return String(format: "%d h %02d", hours, minutes)
    }

    /// Chronomètre, par exemple « 09:45 » ou « 1:09:45 ».
    static func clockDuration(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let remaining = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remaining)
        }
        return String(format: "%02d:%02d", minutes, remaining)
    }

    static func relativeDay(_ date: Date, calendar: Calendar = .habitFlow, now: Date = .now) -> String {
        if calendar.isDateInToday(date) { return "Aujourd'hui" }
        if calendar.isDateInYesterday(date) { return "Hier" }
        if calendar.isDateInTomorrow(date) { return "Demain" }
        return fullDate(date)
    }

    static func greeting(now: Date = .now, calendar: Calendar = .habitFlow) -> String {
        let hour = calendar.component(.hour, from: now)
        switch hour {
        case 5..<12: return "Bonjour"
        case 12..<18: return "Bon après-midi"
        default: return "Bonsoir"
        }
    }

    static func percentage(_ value: Double) -> String {
        "\(Int((min(max(value, 0), 1) * 100).rounded())) %"
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
