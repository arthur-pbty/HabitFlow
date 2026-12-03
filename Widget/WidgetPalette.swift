import SwiftUI
import UIKit

/// Couleurs des widgets et Live Activities, reprises de `Palette` dans
/// l'application (l'extension ne compile pas le design system de l'app).
/// Les widgets ne connaissent pas l'accent choisi dans les réglages : ils
/// utilisent la sauge, couleur d'identité de HabitFlow.
enum WidgetPalette {
    static let accent = dynamic(light: 0x2E7D61, dark: 0x5CC59A)
    static let ember = dynamic(light: 0xBE521C, dark: 0xFF8D52)
    /// Fond des widgets de l'écran d'accueil.
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x1A1D1A)
    /// Pistes de progression, jours vides.
    static let sunken = dynamic(light: 0xECEBE5, dark: 0x252925)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(
            uiColor: UIColor { traits in
                let rgb = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat((rgb >> 16) & 0xFF) / 255,
                    green: CGFloat((rgb >> 8) & 0xFF) / 255,
                    blue: CGFloat(rgb & 0xFF) / 255,
                    alpha: 1
                )
            }
        )
    }
}
