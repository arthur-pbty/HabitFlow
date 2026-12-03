import SwiftUI

// MARK: - Surfaces

/// Carte : surface claire cernée d'un filet, sans ombre. La profondeur vient
/// du contraste entre le fond de l'écran et la surface.
struct CardBackground: ViewModifier {
    var padding: CGFloat = Design.cardPadding
    var radius: CGFloat = Design.cardCornerRadius

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .background(Palette.surface, in: shape)
            .overlay(shape.strokeBorder(Palette.hairline, lineWidth: 0.5))
    }
}

extension View {
    func cardBackground(padding: CGFloat = Design.cardPadding, radius: CGFloat = Design.cardCornerRadius) -> some View {
        modifier(CardBackground(padding: padding, radius: radius))
    }

    /// Surface flottante au-dessus du contenu (bandeau d'enchaînement,
    /// commandes du minuteur) : Liquid Glass à partir d'iOS 26, matériau
    /// translucide avant. Réservée aux éléments qui flottent réellement.
    @ViewBuilder
    func floatingSurface(cornerRadius: CGFloat = Design.cardCornerRadius) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Palette.hairline, lineWidth: 0.5))
        }
    }

    /// Fond des listes et formulaires natifs, accordé au reste de l'app.
    /// Les lignes reçoivent `Palette.surface` via `themedRow()`.
    func themedList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
    }

    /// Fond d'une ligne de liste ou de formulaire.
    func themedRow() -> some View {
        listRowBackground(Palette.surface)
    }
}

// MARK: - Boutons

/// Action principale : remplie de l'accent, ou de la couleur d'une habitude
/// (`fill`). Le texte prend automatiquement une couleur lisible sur le fond.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fill: Color? = nil
    var foreground: Color? = nil
    var fullWidth = true
    /// Version basse, pour un bandeau ou une ligne.
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? Radius.s : Radius.m, style: .continuous)
        configuration.label
            .font(compact ? .hfLabel : .headline)
            .foregroundStyle(foreground ?? Palette.onAccent)
            .padding(.horizontal, compact ? Spacing.m : Spacing.l)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: compact ? 38 : 50)
            .background(fill.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint), in: shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .motion(Motion.quick, value: configuration.isPressed)
            .contentShape(shape)
    }
}

extension PrimaryButtonStyle {
    /// Bouton rempli de la couleur d'une habitude.
    static func habit(_ hex: String, fullWidth: Bool = true, compact: Bool = false) -> PrimaryButtonStyle {
        PrimaryButtonStyle(fill: Color(hex: hex), foreground: .readable(onHex: hex), fullWidth: fullWidth, compact: compact)
    }
}

/// Action secondaire : teinte légère de l'accent ou d'une couleur donnée.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var tint: Color? = nil
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        let base = tint ?? Color.accentColor
        configuration.label
            .font(.hfLabel)
            .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
            .padding(.horizontal, Spacing.m)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: Design.minTapSize)
            .background(base.opacity(configuration.isPressed ? 0.2 : 0.12), in: shape)
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .motion(Motion.quick, value: configuration.isPressed)
            .contentShape(shape)
    }
}

/// Action neutre ou réversible (« J'ai craqué », « − 1 », « Annuler ») :
/// creux discret, texte principal.
struct NeutralButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        configuration.label
            .font(.headline)
            .foregroundStyle(.primary)
            .padding(.horizontal, Spacing.m)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 50)
            .background(Palette.sunken, in: shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .motion(Motion.quick, value: configuration.isPressed)
            .contentShape(shape)
    }
}

/// Carte ou ligne entière touchable : léger enfoncement à l'appui.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .motion(Motion.quick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}

extension ButtonStyle where Self == NeutralButtonStyle {
    static var neutral: NeutralButtonStyle { NeutralButtonStyle() }
}

/// Bouton d'icône de barre d'outils, avec une zone tactile de 44 points.
struct ToolbarIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.body.weight(.semibold))
            .frame(width: Design.minTapSize, height: Design.minTapSize)
            .contentShape(Rectangle())
    }
}

// MARK: - Libellés

/// Libellé de réglage, à la manière de l'app Réglages : icône blanche (ou
/// encre en mode sombre) dans un carré arrondi de couleur.
struct SettingsLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.s) {
            configuration.icon
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.onAccent)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            configuration.title
        }
    }
}

extension LabelStyle where Self == SettingsLabelStyle {
    static func settings(_ tint: Color) -> SettingsLabelStyle { SettingsLabelStyle(tint: tint) }
}

// MARK: - Puces et pastilles

/// Puce de filtre, sélectionnable.
struct FilterChip: View {
    let title: String
    var symbol: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            Motion.animate(Motion.quick, action)
        } label: {
            HStack(spacing: Spacing.xxs + 2) {
                if let symbol {
                    Image(systemName: symbol)
                        .imageScale(.small)
                }
                Text(title)
            }
            .font(.hfLabel)
            .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
            .padding(.horizontal, Spacing.s + 2)
            .frame(minHeight: 36)
            .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.sunken), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Pastille d'information courte : « 12 j », « nouveau », « en pause ».
struct Pill: View {
    let text: String
    var symbol: String? = nil
    var tint: Color? = nil

    var body: some View {
        HStack(spacing: 3) {
            if let symbol {
                Image(systemName: symbol)
                    .imageScale(.small)
            }
            Text(text)
                .monospacedDigit()
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
        .padding(.horizontal, Spacing.xs)
        .padding(.vertical, 3)
        .background(tint.map { AnyShapeStyle($0.opacity(0.13)) } ?? AnyShapeStyle(Palette.sunken), in: Capsule())
    }
}

/// Série en cours : flamme et nombre.
struct StreakPill: View {
    let count: Int
    var unit: String = "j"

    var body: some View {
        Pill(text: "\(count) \(unit)", symbol: "flame.fill", tint: Palette.ember)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Série de \(count) \(unit == "j" ? (count > 1 ? "jours" : "jour") : unit)")
    }
}

// MARK: - Messages

/// Message dans le flux de l'écran : information, réussite, avertissement ou
/// erreur. Toujours une icône en plus de la couleur, pour ne pas reposer sur
/// la couleur seule.
struct InlineMessage: View {
    enum Kind {
        case info, success, warning, error

        var tint: Color {
            switch self {
            case .info: Palette.info
            case .success: Palette.success
            case .warning: Palette.warning
            case .error: Palette.danger
            }
        }

        var symbol: String {
            switch self {
            case .info: "info.circle.fill"
            case .success: "checkmark.circle.fill"
            case .warning: "exclamationmark.triangle.fill"
            case .error: "xmark.octagon.fill"
            }
        }
    }

    let kind: Kind
    var title: String? = nil
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: kind.symbol)
                .foregroundStyle(kind.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.hfLabel)
                }
                Text(message)
                    .font(.hfSupporting)
                    .foregroundStyle(title == nil ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.m - 2)
        .background(kind.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Progression

struct ProgressRing: View {
    let progress: Double
    var size: CGFloat = 92
    var lineWidth: CGFloat = 9
    var tint: Color? = nil
    /// Texte sous le pourcentage, affiché pour les grands anneaux.
    var caption: String? = "du jour"

    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.sunken, lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .motion(Motion.progress, value: clamped)

            if size >= 70 {
                VStack(spacing: 0) {
                    Text("\(Int((clamped * 100).rounded())) %")
                        .font(.hfMetricSmall)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if let caption {
                        Text(caption)
                            .font(.hfFootnote)
                            .foregroundStyle(.secondary)
                    }
                }
            } else if clamped >= 1 {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.32, weight: .bold))
                    .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progression")
        .accessibilityValue("\(Int((clamped * 100).rounded())) pour cent")
    }
}

struct ProgressBar: View {
    let progress: Double
    var tint: Color? = nil
    var height: CGFloat = 8

    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.sunken)
                Capsule()
                    .fill(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
                    .frame(width: clamped > 0 ? max(height, proxy.size.width * clamped) : 0)
                    .motion(Motion.progress, value: clamped)
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progression")
        .accessibilityValue("\(Int((clamped * 100).rounded())) pour cent")
    }
}

// MARK: - Valeurs

/// Carte d'une valeur chiffrée : libellé, valeur, détail.
struct StatCard: View {
    let symbol: String
    let title: String
    let value: String
    var detail: String? = nil
    var tint: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label {
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
            }
            .font(.hfCaption.weight(.medium))
            .foregroundStyle(.secondary)

            Text(value)
                .font(.hfMetric)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())

            if let detail {
                Text(detail)
                    .font(.hfFootnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(padding: Spacing.m - 2)
        .accessibilityElement(children: .combine)
    }
}

/// Une valeur et son libellé, en colonne, pour les bandeaux de chiffres.
struct MetricColumn: View {
    let value: String
    let label: String
    var tint: Color? = nil

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.hfMetricSmall)
                .monospacedDigit()
                .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(label)
                .font(.hfCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Séparateur vertical entre deux `MetricColumn`.
struct MetricDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(width: 0.5, height: 32)
            .accessibilityHidden(true)
    }
}

// MARK: - États

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.tint)
                .frame(width: 64, height: 64)
                .background(Color.accentColor.opacity(0.1), in: Circle())
                .accessibilityHidden(true)

            VStack(spacing: Spacing.xs - 2) {
                Text(title)
                    .font(.hfCardTitle)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.hfSupporting)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                    .padding(.top, Spacing.xxs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxl)
        .padding(.horizontal, Spacing.l)
        .cardBackground(padding: 0)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Titres

/// Titre de section d'un écran défilant, avec un détail ou une action à droite.
struct SectionHeader: View {
    let title: String
    var detail: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(title)
                .font(.hfSectionTitle)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.xs)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.hfLabel)
            } else if let detail {
                Text(detail)
                    .font(.hfSupporting)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }
}

/// Petit titre au-dessus d'un groupe de lignes (« Matin »).
struct GroupLabel: View {
    let title: String
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: Spacing.xxs + 2) {
            if let symbol {
                Image(systemName: symbol)
                    .imageScale(.small)
            }
            Text(title)
        }
        .font(.hfOverline)
        .foregroundStyle(.secondary)
        .padding(.leading, Spacing.xxs)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Cartes partageables

/// Identité des images partagées (résumé du mois, « Ton année ») : encre
/// sombre et chiffres sauge, identiques quel que soit le thème choisi, pour
/// que l'image soit reconnaissable une fois sortie de l'app.
enum ShareCard {
    static let ink = Color(red: 0.075, green: 0.133, blue: 0.110)
    static let accent = Color(red: 0.361, green: 0.773, blue: 0.604)
    static let tileFill = Color.white.opacity(0.08)
    static let radius: CGFloat = 26
}

extension View {
    func shareCardBackground() -> some View {
        self
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ShareCard.ink, in: RoundedRectangle(cornerRadius: ShareCard.radius, style: .continuous))
            .environment(\.colorScheme, .dark)
    }

    /// Tuile chiffrée d'une carte partageable.
    func shareCardTile() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(ShareCard.tileFill, in: RoundedRectangle(cornerRadius: Radius.s + 2, style: .continuous))
    }
}

// MARK: - Icône d'habitude

struct HabitIcon: View {
    let symbolName: String
    var letter: String? = nil
    let color: Color
    var size: CGFloat = 44

    private var trimmedLetter: String? {
        guard let letter else { return nil }
        let trimmed = letter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(2)).uppercased()
    }

    var body: some View {
        Group {
            if let trimmedLetter {
                Text(trimmedLetter)
                    .font(
                        .system(
                            size: size * (trimmedLetter.count > 1 ? 0.34 : 0.44),
                            weight: .bold,
                            design: .rounded
                        )
                    )
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            } else {
                Image(systemName: symbolName)
                    .font(.system(size: size * 0.42, weight: .semibold))
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
        .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
        .accessibilityHidden(true)
    }
}
