import SwiftData
import SwiftUI

/// Résumé d'un mois, prévisualisé puis partagé en image.
struct MonthlySummaryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    /// 0 = mois en cours, -1 = mois précédent…
    @State private var monthOffset = 0
    @State private var image: Image?

    private var calendar: Calendar { .habitFlow }

    private var referenceDate: Date {
        calendar.date(byAdding: .month, value: monthOffset, to: .now) ?? .now
    }

    private var report: WeeklyReport? {
        WeeklyReportBuilder().monthReport(
            for: habits.filter { !$0.isPaused }.map(\.snapshot),
            monthContaining: referenceDate
        )
    }

    private var streak: Int {
        StatisticsCalculator().globalStreaks(habits: habits.filter { !$0.isPaused }.map(\.snapshot)).current
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.l) {
                HStack {
                    Button {
                        monthOffset -= 1
                    } label: {
                        ToolbarIcon(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Mois précédent")
                    Spacer()
                    Text(AppFormatters.monthYear(referenceDate).capitalized)
                        .font(.hfCardTitle)
                    Spacer()
                    Button {
                        monthOffset += 1
                    } label: {
                        ToolbarIcon(systemName: "chevron.right")
                    }
                    .disabled(monthOffset >= 0)
                    .accessibilityLabel("Mois suivant")
                }

                card
                    .frame(maxWidth: 360)
                    .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
                    .accessibilityElement(children: .combine)

                Spacer(minLength: 0)

                if let image {
                    ShareLink(
                        item: image,
                        preview: SharePreview("Mon mois avec HabitFlow", image: image)
                    ) {
                        Label("Partager l'image", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.primary)
                }
            }
            .padding(Spacing.l)
            .background(Design.background.ignoresSafeArea())
            .navigationTitle("Résumé du mois")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .task(id: monthOffset) {
                render()
            }
        }
    }

    private var card: some View {
        MonthlySummaryCard(
            month: AppFormatters.monthYear(referenceDate).capitalized,
            report: report,
            streak: monthOffset == 0 ? streak : nil
        )
    }

    @MainActor
    private func render() {
        let renderer = ImageRenderer(content: card.frame(width: 360))
        renderer.scale = max(displayScale, 2)
        if let uiImage = renderer.uiImage {
            image = Image(uiImage: uiImage)
        }
    }
}

/// Carte partageable : rendue telle quelle dans l'image.
struct MonthlySummaryCard: View {
    let month: String
    let report: WeeklyReport?
    let streak: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mon mois")
                        .font(.hfLabel)
                        .foregroundStyle(.white.opacity(0.8))
                    Text(month)
                        .font(.title.weight(.bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(ShareCard.accent)
            }

            if let report, !report.isEmpty {
                Text("\(report.current.percentage) %")
                    .font(.hfHero)
                    .foregroundStyle(ShareCard.accent)
                    + Text(" de réussite")
                    .font(.hfSectionTitle)
                    .foregroundStyle(.white.opacity(0.85))

                HStack(spacing: 10) {
                    metric("\(report.current.completed)", "validations")
                    metric("\(report.perfectDays)", "jours parfaits")
                    if let streak, streak > 0 {
                        metric("\(streak)", "jours de série")
                    } else {
                        metric("\(report.activeDays)", "jours actifs")
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(report.habits.filter { $0.expected > 0 }.prefix(4)) { line in
                        HStack {
                            Text(line.name)
                                .lineLimit(1)
                            Spacer()
                            Text(AppFormatters.percentage(line.rate))
                                .monospacedDigit()
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                    }
                }
            } else {
                Text("Pas encore de données ce mois-ci.")
                    .foregroundStyle(.white.opacity(0.85))
            }

            Text("HabitFlow")
                .font(.hfCaption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6))
        }
        .shareCardBackground()
    }

    private func metric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.hfMetric)
                .monospacedDigit()
                .foregroundStyle(.white)
            Text(label)
                .font(.hfCaption)
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .shareCardTile()
    }
}
