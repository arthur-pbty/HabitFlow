import SwiftUI

enum ThemePreference: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Système"
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Couleur d'accent choisie dans les réglages.
enum AccentTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case green
    case blue
    case purple
    case orange
    case pink

    var id: String { rawValue }

    var title: String {
        switch self {
        case .green: "Vert"
        case .blue: "Bleu"
        case .purple: "Violet"
        case .orange: "Orange"
        case .pink: "Rose"
        }
    }

    var hex: String {
        switch self {
        case .green: "#3E9C7A"
        case .blue: "#3F7CF2"
        case .purple: "#8A5CF6"
        case .orange: "#E8833A"
        case .pink: "#E0508A"
        }
    }

    var color: Color { Color(hex: hex) }
}

/// Icône alternative de l'application.
enum AppIconChoice: String, CaseIterable, Identifiable, Sendable {
    case standard
    case ocean
    case sunset
    case violet
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Classique"
        case .ocean: "Océan"
        case .sunset: "Couchant"
        case .violet: "Violet"
        case .night: "Nuit"
        }
    }

    /// Nom de l'icône pour `setAlternateIconName` (`nil` = icône principale).
    var iconName: String? {
        switch self {
        case .standard: nil
        case .ocean: "AppIconOcean"
        case .sunset: "AppIconSunset"
        case .violet: "AppIconViolet"
        case .night: "AppIconNight"
        }
    }

    var previewImageName: String {
        (iconName ?? "AppIcon") + "Preview"
    }

    init(iconName: String?) {
        self = Self.allCases.first { $0.iconName == iconName } ?? .standard
    }
}
