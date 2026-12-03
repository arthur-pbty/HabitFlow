import SwiftData
import SwiftUI

/// Bilan d'une semaine : réussite, évolution, journées parfaites et détail
/// par habitude.
struct WeeklyReportView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    /// 0 = semaine en cours, -1 = semaine précédente, etc.
    @State private var weekOffset = 0

    private var calendar: Calendar { .habitFlow }

    private var referenceDate: Date {
        calendar.date(byAdding: .weekOfYear, value: weekOffset, to: .now) ?? .now
    }

    private var report: WeeklyReport? {
        WeeklyReportBuilder().report(
            for: habits.filter { !$0.isPaused }.map(\.snapshot),
            weekContaining: referenceDate
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                    weekPicker

                    if let report, !report.isEmpty {
                        summaryCard(report)
                        highlights(report)
                        habitLines(report)
                    } else {
                        EmptyStateView(
                            symbol: "calendar.badge.clock",
                            title: "Rien à analyser",
                            message: "Aucune habitude n'était prévue cette semaine."
                        )
                    }
                }
                .padding(.horizontal, Design.horizontalPadding)
                .padding(.top, Spacing.xxs)
                .padding(.bottom, Spacing.xxl)
            }
            .background(Design.background.ignoresSafeArea())
            .navigationTitle("Bilan de la semaine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private var weekPicker: some View {
        HStack {
            Button {
                weekOffset -= 1
                Haptics.selection()
            } label: {
                ToolbarIcon(systemName: "chevron.left")
            }
            .accessibilityLabel("Semaine précédente")

            Spacer()

            VStack(spacing: 2) {
                Text(weekOffset == 0 ? "Cette semaine" : (weekOffset == -1 ? "Semaine dernière" : "Il y a \(-weekOffset) semaines"))
                    .font(.hfCardTitle)
                if let report {
                    Text("\(AppFormatters.shortDate(report.weekStart)) – \(AppFormatters.shortDate(report.weekEnd))")
                        .font(.hfCaption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {
                weekOffset += 1
                Haptics.selection()
            } label: {
                ToolbarIcon(systemName: "chevron.right")
            }
            .disabled(weekOffset >= 0)
            .accessibilityLabel("Semaine suivante")
        }
    }

    private func summaryCard(_ report: WeeklyReport) -> some View {
        HStack(spacing: Spacing.l) {
            ProgressRing(progress: report.current.fraction, caption: "réussite")

            VStack(alignment: .leading, spacing: Spacing.xs - 2) {
                Text("\(report.current.percentage) % de réussite")
                    .font(.hfMetricSmall)
                Text("\(report.current.completed) validations sur \(report.current.expected) prévues")
                    .font(.hfCaption)
                    .foregroundStyle(.secondary)

                if let trend = report.trendPoints {
                    Label(
                        trend == 0
                            ? "Stable par rapport à la semaine précédente"
                            : "\(trend > 0 ? "+" : "")\(trend) points vs semaine précédente",
                        systemImage: trend > 0
                            ? "arrow.up.right"
                            : (trend < 0 ? "arrow.down.right" : "equal")
                    )
                    .font(.hfCaption.weight(.semibold))
                    .foregroundStyle(trend > 0 ? Palette.success : (trend < 0 ? Palette.warning : Color.secondary))
                }
            }
            Spacer(minLength: 0)
        }
        .cardBackground()
    }

    private func highlights(_ report: WeeklyReport) -> some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: Spacing.s), GridItem(.flexible(), spacing: Spacing.s)],
            spacing: Spacing.s
        ) {
            StatCard(
                symbol: "sun.max.fill",
                title: "Journées parfaites",
                value: "\(report.perfectDays)",
                detail: "toutes habitudes faites",
                tint: Palette.gold
            )
            StatCard(
                symbol: "calendar",
                title: "Jours actifs",
                value: "\(report.activeDays)/7",
                detail: "avec une validation",
                tint: .accentColor
            )
            if let best = report.bestHabit {
                StatCard(
                    symbol: "star.fill",
                    title: "Point fort",
                    value: AppFormatters.percentage(best.rate),
                    detail: best.name,
                    tint: Palette.success
                )
            }
            if let weak = report.habitToImprove {
                StatCard(
                    symbol: "arrow.up.forward.circle",
                    title: "À renforcer",
                    value: AppFormatters.percentage(weak.rate),
                    detail: weak.name,
                    tint: Palette.warning
                )
            }
        }
    }

    private func habitLines(_ report: WeeklyReport) -> some View {
        VStack(alignment: .leading, spacing: Design.headerSpacing) {
            SectionHeader(title: "Par habitude")
            VStack(spacing: Spacing.s) {
                ForEach(report.habits.filter { $0.expected > 0 || $0.completed > 0 }) { line in
                    VStack(alignment: .leading, spacing: Spacing.xs - 2) {
                        HStack {
                            Text(line.name)
                                .font(.hfSupporting.weight(.medium))
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(line.completed)/\(line.expected)")
                                .font(.hfCaption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        ProgressBar(progress: line.rate, tint: color(for: line), height: 6)
                    }
                }
            }
            .cardBackground()
        }
    }

    private func color(for line: WeeklyReport.HabitLine) -> Color {
        guard let habit = habits.first(where: { $0.id == line.id }) else { return .accentColor }
        return Color(hex: habit.colorHex)
    }
}
