import SwiftUI

/// « Ce mois-ci contre le mois dernier » : taux de réussite global puis par
/// habitude, la plus forte progression d'abord.
struct MonthComparisonSection: View {
    let comparison: MonthComparison

    @State private var showsAll = false

    private static let collapsedCount = 5

    private var visibleRows: [MonthComparison.Row] {
        showsAll ? comparison.rows : Array(comparison.rows.prefix(Self.collapsedCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Mois par mois", detail: "\(monthName(comparison.currentMonth)) / \(monthName(comparison.previousMonth))")

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    column(title: monthName(comparison.currentMonth), summary: comparison.current, emphasized: true)
                    column(title: monthName(comparison.previousMonth), summary: comparison.previous, emphasized: false)
                    Spacer(minLength: 0)
                    if let delta = comparison.delta {
                        DeltaBadge(delta: delta)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(globalAccessibilityLabel)

                if !comparison.rows.isEmpty {
                    Divider()
                    VStack(spacing: 10) {
                        ForEach(visibleRows) { row in
                            rowView(row)
                        }
                    }
                    if comparison.rows.count > Self.collapsedCount {
                        Button(showsAll ? "Afficher moins" : "Tout afficher (\(comparison.rows.count))") {
                            Motion.animate(Motion.quick) { showsAll.toggle() }
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }

                Text("Taux de réussite : validations sur occasions prévues. Le mois en cours est compté jusqu'à aujourd'hui.")
                    .font(.hfFootnote)
                    .foregroundStyle(.secondary)
            }
            .cardBackground()
        }
    }

    private func column(title: String, summary: ProgressSummary, emphasized: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary.expected > 0 ? "\(summary.percentage) %" : "–")
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(emphasized ? Color.primary : Color.secondary)
            Text(title.capitalized)
                .font(.hfCaption)
                .foregroundStyle(.secondary)
        }
    }

    private func rowView(_ row: MonthComparison.Row) -> some View {
        HStack(spacing: 8) {
            Text(row.name)
                .font(.hfSupporting)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(rate(row.previous))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            Image(systemName: "arrow.right")
                .font(.hfFootnote)
                .foregroundStyle(.tertiary)
            Text(rate(row.current))
                .font(.subheadline.weight(.semibold).monospacedDigit())
            Group {
                if let delta = row.delta {
                    DeltaBadge(delta: delta, compact: true)
                } else {
                    Text("nouveau")
                        .font(.hfFootnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 52, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowAccessibilityLabel(row))
    }

    private func rate(_ summary: ProgressSummary) -> String {
        summary.expected > 0 ? "\(summary.percentage) %" : "–"
    }

    private func monthName(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).locale(AppFormatters.frenchLocale))
    }

    private var globalAccessibilityLabel: String {
        var text = "\(monthName(comparison.currentMonth)) : \(rate(comparison.current)), \(monthName(comparison.previousMonth)) : \(rate(comparison.previous))"
        if let delta = comparison.delta { text += ", \(DeltaBadge.spoken(delta))" }
        return text
    }

    private func rowAccessibilityLabel(_ row: MonthComparison.Row) -> String {
        var text = "\(row.name), de \(rate(row.previous)) à \(rate(row.current))"
        if let delta = row.delta { text += ", \(DeltaBadge.spoken(delta))" }
        return text
    }
}

/// Écart en points, vert en hausse, orange en baisse.
struct DeltaBadge: View {
    let delta: Int
    var compact = false

    private var tint: Color {
        if delta > 0 { return Palette.success }
        if delta < 0 { return Palette.warning }
        return .secondary
    }

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: delta > 0 ? "arrow.up" : delta < 0 ? "arrow.down" : "equal")
            Text(delta == 0 ? "0" : "\(abs(delta)) pt\(abs(delta) > 1 ? "s" : "")")
                .monospacedDigit()
        }
        .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 2 : 4)
        .background(tint.opacity(0.12), in: Capsule())
    }

    static func spoken(_ delta: Int) -> String {
        if delta == 0 { return "stable" }
        return delta > 0 ? "en hausse de \(delta) points" : "en baisse de \(-delta) points"
    }
}
