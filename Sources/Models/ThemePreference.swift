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

    /// Accent ajusté à chaque mode : plus profond en clair, plus lumineux en
    /// sombre, pour garder un contraste d'au moins 4,5:1 avec le texte posé
    /// dessus (`Palette.onAccent`) et avec les surfaces.
    var color: Color {
        switch self {
        case .green: Color(light: 0x2E7D61, dark: 0x5CC59A)
        case .blue: Color(light: 0x2F67D8, dark: 0x7AA5FF)
        case .purple: Color(light: 0x7046D9, dark: 0xAE92FF)
        case .orange: Color(light: 0xB35517, dark: 0xFF9A55)
        case .pink: Color(light: 0xC23C76, dark: 0xFF85B5)
        }
    }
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
