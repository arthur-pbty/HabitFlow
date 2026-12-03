import SwiftUI
import UIKit

// MARK: - Typographie

/// Échelle typographique. Tout passe par les styles de texte du système, donc
/// tout suit Dynamic Type.
///
/// - SF Pro pour la lecture (titres, lignes, textes) ;
/// - SF Pro Rounded réservé aux valeurs chiffrées (séries, pourcentages,
///   compteurs) : c'est la signature de l'app, et ce qui fait ressortir les
///   chiffres sans couleur supplémentaire.
extension Font {
    /// Grande valeur d'un écran : le « 3/5 » du jour, une série.
    static let hfDisplay = Font.system(.largeTitle, design: .rounded, weight: .bold)
    /// Chiffre-héros d'une carte d'action (jours sans craquer, quantité).
    /// Taille fixe, réduite si nécessaire par `minimumScaleFactor`.
    static let hfHero = Font.system(size: 64, weight: .bold, design: .rounded)
    /// Valeur d'une carte de statistiques.
    static let hfMetric = Font.system(.title2, design: .rounded, weight: .bold)
    /// Valeur secondaire, dans une ligne ou une petite carte.
    static let hfMetricSmall = Font.system(.headline, design: .rounded, weight: .semibold)
    /// Titre de section dans un écran défilant.
    static let hfSectionTitle = Font.title3.weight(.semibold)
    /// Titre d'une carte ou d'un bloc.
    static let hfCardTitle = Font.headline
    /// Nom d'une habitude dans une ligne.
    static let hfRowTitle = Font.body.weight(.medium)
    /// Libellés d'action et de puces.
    static let hfLabel = Font.subheadline.weight(.semibold)
    /// Texte d'accompagnement.
    static let hfSupporting = Font.subheadline
    /// Légendes, détails d'une ligne.
    static let hfCaption = Font.caption
    /// Petit titre au-dessus d'un groupe (« Matin », « Cette semaine »).
    static let hfOverline = Font.footnote.weight(.semibold)
    /// Mentions annexes : explications sous un graphique.
    static let hfFootnote = Font.caption2
}

// MARK: - Espacements, rayons, dimensions

/// Espacements sur une grille de 4 points.
enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Rayons, toujours en courbe continue (`style: .continuous`).
enum Radius {
    /// Puces de calendrier, petites vignettes.
    static let xs: CGFloat = 6
    /// Champs, petites surfaces.
    static let s: CGFloat = 10
    /// Boutons rectangulaires, vignettes moyennes.
    static let m: CGFloat = 14
    /// Cartes.
    static let l: CGFloat = 22
}

/// Valeurs de mise en page partagées par les écrans.
enum Design {
    /// Zone tactile minimale (Human Interface Guidelines).
    static let minTapSize: CGFloat = 44
    static let cardCornerRadius = Radius.l
    static let controlCornerRadius = Radius.m
    /// Marge latérale des écrans, alignée sur les grands titres.
    static let horizontalPadding = Spacing.m
    /// Écart entre deux sections d'un écran.
    static let sectionSpacing = Spacing.xxl - Spacing.xxs
    /// Écart entre un titre de section et son contenu.
    static let headerSpacing = Spacing.s
    static let rowSpacing = Spacing.s
    /// Marge intérieure d'une carte.
    static let cardPadding = Spacing.m

    static let background = Palette.canvas
    static let cardBackground = Palette.surface
    static let subtleBackground = Palette.sunken
    static let divider = Palette.hairline
}

// MARK: - Mouvement

/// Animations de l'app : rapides, sans rebond appuyé. Avec « Réduire les
/// animations », les déplacements sont remplacés par un fondu bref.
enum Motion {
    /// Retour immédiat d'un appui, d'une coche.
    static let quick = Animation.snappy(duration: 0.22)
    /// Changement d'état d'une section, apparition d'un élément.
    static let standard = Animation.snappy(duration: 0.32)
    /// Progression d'un anneau ou d'une barre.
    static let progress = Animation.smooth(duration: 0.45)

    @MainActor
    static func adaptive(_ animation: Animation) -> Animation {
        UIAccessibility.isReduceMotionEnabled ? .easeInOut(duration: 0.15) : animation
    }

    /// `withAnimation` qui respecte « Réduire les animations ».
    @MainActor
    static func animate<Result>(_ animation: Animation = standard, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(adaptive(animation), body)
    }
}

extension View {
    /// `.animation(_:value:)` qui respecte « Réduire les animations ».
    func motion<V: Equatable>(_ animation: Animation = Motion.standard, value: V) -> some View {
        modifier(AdaptiveAnimation(animation: animation, value: value))
    }
}

private struct AdaptiveAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? .easeInOut(duration: 0.15) : animation, value: value)
    }
}
