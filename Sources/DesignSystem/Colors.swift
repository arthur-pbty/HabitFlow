import SwiftUI
import UIKit

// MARK: - Palette

/// Couleurs de HabitFlow, pensées ensemble pour le mode clair et le mode
/// sombre.
///
/// Direction : « papier et sauge ». Un fond légèrement chaud, comme une page
/// de carnet, des surfaces blanches cernées d'un filet discret plutôt que
/// d'ombres, et une seule couleur d'accent, choisie par l'utilisateur. Les
/// textes utilisent les styles hiérarchiques du système (`.primary`,
/// `.secondary`, `.tertiary`), qui suivent « Augmenter le contraste ».
///
/// Contrastes vérifiés (WCAG) : chaque couleur sémantique atteint 4,5:1 sur
/// les surfaces dans les deux modes ; le texte sur l'accent aussi.
enum Palette {
    // Fonds et surfaces, du plus profond au plus proche.

    /// Fond des écrans.
    static let canvas = Color(light: 0xF5F4EF, dark: 0x0E100E)
    /// Cartes, lignes de liste, feuilles.
    static let surface = Color(light: 0xFFFFFF, dark: 0x1A1D1A)
    /// Creux dans une surface : pistes de progression, puces, champs.
    static let sunken = Color(light: 0xECEBE5, dark: 0x252925)
    /// Filet autour des surfaces et séparateurs.
    static let hairline = Color(light: 0xE2E0D8, dark: 0x2D322D)

    // Couleurs sémantiques.

    static let success = Color(light: 0x2E7D61, dark: 0x5CC59A)
    static let warning = Color(light: 0xA8620F, dark: 0xF2A848)
    static let danger = Color(light: 0xC23B33, dark: 0xFF7A70)
    static let info = Color(light: 0x2F67D8, dark: 0x7AA5FF)
    /// Séries : la flamme.
    static let ember = Color(light: 0xBE521C, dark: 0xFF8D52)
    /// Badges et récompenses (icônes, jamais du texte courant : 3:1).
    static let gold = Color(light: 0xB07D0A, dark: 0xF5C34B)

    /// Texte et icônes posés sur l'accent : blanc en clair, encre en sombre
    /// (les accents du mode sombre sont clairs).
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x0E100E)
}

extension Color {
    /// Couleur dynamique, résolue selon le mode clair ou sombre.
    init(light: UInt32, dark: UInt32) {
        self.init(
            uiColor: UIColor { traits in
                UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
            }
        )
    }

    /// Crée une couleur depuis une chaîne hexadécimale `RRGGBB` ou `AARRGGBB`.
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }

        var parsed: UInt64 = 0
        Scanner(string: value).scanHexInt64(&parsed)

        let red, green, blue, alpha: Double
        switch value.count {
        case 8:
            alpha = Double((parsed >> 24) & 0xFF) / 255
            red = Double((parsed >> 16) & 0xFF) / 255
            green = Double((parsed >> 8) & 0xFF) / 255
            blue = Double(parsed & 0xFF) / 255
        case 6:
            alpha = 1
            red = Double((parsed >> 16) & 0xFF) / 255
            green = Double((parsed >> 8) & 0xFF) / 255
            blue = Double(parsed & 0xFF) / 255
        default:
            alpha = 1
            red = 0.24
            green = 0.61
            blue = 0.48
        }

        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    /// Convertit la couleur en `#RRGGBB` lorsqu'elle peut être résolue.
    var hexString: String? {
        let uiColor = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return nil
        }
        return String(
            format: "#%02X%02X%02X",
            Int((red * 255).rounded()),
            Int((green * 255).rounded()),
            Int((blue * 255).rounded())
        )
    }
}

extension Color {
    /// Texte lisible sur un fond de couleur `hex` : blanc tant qu'il atteint
    /// 3:1 (seuil WCAG du texte large ; ces boutons sont en gras 17 pt),
    /// encre sinon. Parmi les couleurs proposées, seuls turquoise, orange
    /// et ambre passent à l'encre.
    static func readable(onHex hex: String) -> Color {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        var parsed: UInt64 = 0
        Scanner(string: value).scanHexInt64(&parsed)
        func channel(_ shift: UInt64) -> Double {
            let component = Double((parsed >> shift) & 0xFF) / 255
            return component <= 0.039_28 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        let contrastWithWhite = 1.05 / (luminance + 0.05)
        return contrastWithWhite >= 3 ? .white : Color(red: 0.07, green: 0.08, blue: 0.07)
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Couleurs des habitudes

/// Couleurs proposées pour une habitude. Elles servent d'identité à chaque
/// habitude (icône, coche, graphiques) et restent lisibles dans les deux modes.
struct HabitColor: Identifiable, Hashable, Sendable {
    let name: String
    let hex: String
    var id: String { hex }

    static let palette: [HabitColor] = [
        HabitColor(name: "Sauge", hex: "#3E9C7A"),
        HabitColor(name: "Turquoise", hex: "#2AA6A6"),
        HabitColor(name: "Bleu", hex: "#4F7CF7"),
        HabitColor(name: "Indigo", hex: "#5E5CE6"),
        HabitColor(name: "Violet", hex: "#9B5DE5"),
        HabitColor(name: "Rose", hex: "#E05D9E"),
        HabitColor(name: "Rouge", hex: "#E4574F"),
        HabitColor(name: "Orange", hex: "#F08A3C"),
        HabitColor(name: "Ambre", hex: "#D9A21B"),
        HabitColor(name: "Brun", hex: "#9C7A5B")
    ]

    static let `default` = palette[0]
}
