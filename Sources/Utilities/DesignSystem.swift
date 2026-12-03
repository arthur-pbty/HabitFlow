import SwiftUI
import UIKit

extension Color {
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

enum Design {
    static let cardCornerRadius: CGFloat = 20
    static let controlCornerRadius: CGFloat = 12
    static let horizontalPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 22
    static let rowSpacing: CGFloat = 12

    static let background = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let subtleBackground = Color(uiColor: .tertiarySystemGroupedBackground)
    static let divider = Color(uiColor: .separator).opacity(0.5)
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                Design.cardBackground,
                in: RoundedRectangle(cornerRadius: Design.cardCornerRadius, style: .continuous)
            )
    }
}

extension View {
    func cardBackground(padding: CGFloat = 16) -> some View {
        modifier(CardBackground(padding: padding))
    }
}
