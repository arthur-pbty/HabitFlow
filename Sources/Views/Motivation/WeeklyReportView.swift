import SwiftUI
import SwiftData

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
                .padding(.top, 6)
                .padding(.bottom, 32)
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
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Semaine précédente")

            Spacer()

            VStack(spacing: 2) {
                Text(weekOffset == 0 ? "Cette semaine" : (weekOffset == -1 ? "Semaine dernière" : "Il y a \(-weekOffset) semaines"))
                    .font(.headline)
                if let report {
                    Text("\(AppFormatters.shortDate(report.weekStart)) – \(AppFormatters.shortDate(report.weekEnd))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {
                weekOffset += 1
                Haptics.selection()
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 44)
            }
            .disabled(weekOffset >= 0)
            .accessibilityLabel("Semaine suivante")
        }
    }

    private func summaryCard(_ report: WeeklyReport) -> some View {
        HStack(spacing: 18) {
            ProgressRing(progress: report.current.fraction)

            VStack(alignment: .leading, spacing: 6) {
                Text("\(report.current.percentage) % de réussite")
                    .font(.title3.weight(.bold))
                Text("\(report.current.completed) validations sur \(report.current.expected) prévues")
                    .font(.caption)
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
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(trend > 0 ? Color.green : (trend < 0 ? Color.orange : Color.secondary))
                }
            }
            Spacer(minLength: 0)
        }
        .cardBackground()
    }

    private func highlights(_ report: WeeklyReport) -> some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            StatCard(
                symbol: "sun.max.fill",
                title: "Journées parfaites",
                value: "\(report.perfectDays)",
                detail: "toutes habitudes faites",
                tint: .yellow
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
                    tint: .green
                )
            }
            if let weak = report.habitToImprove {
                StatCard(
                    symbol: "arrow.up.forward.circle",
                    title: "À renforcer",
                    value: AppFormatters.percentage(weak.rate),
                    detail: weak.name,
                    tint: .orange
                )
            }
        }
    }

    private func habitLines(_ report: WeeklyReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Par habitude")
            VStack(spacing: 12) {
                ForEach(report.habits.filter { $0.expected > 0 || $0.completed > 0 }) { line in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(line.name)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(line.completed)/\(line.expected)")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: line.rate)
                            .tint(color(for: line))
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
