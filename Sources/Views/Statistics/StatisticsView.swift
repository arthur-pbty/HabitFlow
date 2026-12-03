import SwiftUI
import SwiftData
import Charts

struct StatisticsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @State private var model = StatisticsViewModel()

    private var calendar: Calendar { .habitFlow }

    private var refreshToken: String {
        habits
            .map { "\($0.id.uuidString):\($0.updatedAt.timeIntervalSince1970):\($0.isPaused)" }
            .joined(separator: "|")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                if habits.isEmpty {
                    EmptyStateView(
                        symbol: "chart.bar.xaxis",
                        title: "Pas encore de statistiques",
                        message: "Ajoutez une habitude et validez-la au quotidien. Vos progrès apparaîtront ici, calculés à partir de vos données réelles."
                    )
                    .padding(.top, 24)
                } else {
                    overviewSection
                    motivationSection
                    progressionSection
                    activitySection
                    weeklyChartSection
                    annualSection
                    weekdaySection
                    monthlySection
                    habitBreakdownSection
                }
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, 6)
            .padding(.bottom, 32)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Progrès")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: refreshToken, initial: true) { _, _ in
            model.refresh(habits: habits)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.refresh(habits: habits)
            }
        }
    }

    // MARK: - Motivation

    private var badgeSummary: (unlocked: Int, total: Int, next: AchievementProgress?) {
        let progress = AchievementCalculator().progress(
            habits: habits.map(\.snapshot),
            journalEntries: habits.reduce(0) { $0 + $1.journalEntryCount }
        )
        let next = progress
            .filter { !$0.isUnlocked }
            .max { $0.fraction < $1.fraction }
        return (progress.filter(\.isUnlocked).count, progress.count, next)
    }

    private var motivationSection: some View {
        let summary = badgeSummary
        return HStack(spacing: 12) {
            NavigationLink {
                AchievementsView()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Badges", systemImage: "rosette")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.yellow)
                    Text("\(summary.unlocked)/\(summary.total)")
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text(summary.next.map { "Prochain : \($0.achievement.title)" } ?? "Tous débloqués")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(padding: 14)
            }
            .buttonStyle(.plain)

            Button {
                AppRouter.shared.showWeeklyReport()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Bilan", systemImage: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("\(model.aggregate.weekly.percentage) %")
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("Semaine en cours")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(padding: 14)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Vue d'ensemble

    private var overviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Vue d'ensemble",
                detail: "\(model.aggregate.activeHabitCount) active\(model.aggregate.activeHabitCount > 1 ? "s" : "")"
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                StatCard(
                    symbol: "checkmark.circle",
                    title: "Validations",
                    value: "\(model.aggregate.totalCompletions)",
                    detail: "au total"
                )
                StatCard(
                    symbol: "percent",
                    title: "Réussite",
                    value: AppFormatters.percentage(model.aggregate.successRate),
                    detail: "toutes habitudes",
                    tint: .blue
                )
                StatCard(
                    symbol: "flame",
                    title: "Série actuelle",
                    value: "\(model.aggregate.currentStreak)",
                    detail: "jours consécutifs",
                    tint: .orange
                )
                StatCard(
                    symbol: "trophy",
                    title: "Meilleure série",
                    value: "\(model.aggregate.bestStreak)",
                    detail: "jours consécutifs",
                    tint: .yellow
                )
            }
        }
    }

    // MARK: - Progression

    private var progressionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Progression")

            VStack(spacing: 16) {
                progressRow(
                    title: "Cette semaine",
                    symbol: "calendar",
                    summary: model.aggregate.weekly
                )

                Divider()

                progressRow(
                    title: "Ce mois-ci",
                    symbol: "calendar.badge.clock",
                    summary: model.aggregate.monthly
                )
            }
            .cardBackground()
        }
    }

    private func progressRow(title: String, symbol: String, summary: ProgressSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(summary.completed)/\(summary.expected)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Text(AppFormatters.percentage(summary.fraction))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            ProgressBar(progress: summary.fraction)

            Text(summary.expected == 0 ? "Aucune occasion prévue sur la période." : "\(summary.completed) validation\(summary.completed > 1 ? "s" : "") sur \(summary.expected) occasion\(summary.expected > 1 ? "s" : "") prévue\(summary.expected > 1 ? "s" : "")")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Activité quotidienne

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Activité", detail: "Validées et prévues")

            VStack(alignment: .leading, spacing: 12) {
                Picker("Période", selection: chartDaysBinding) {
                    Text("7 jours").tag(7)
                    Text("30 jours").tag(30)
                    Text("90 jours").tag(90)
                }
                .pickerStyle(.segmented)

                Chart(model.dailyActivity) { point in
                    BarMark(
                        x: .value("Jour", point.date, unit: .day),
                        y: .value("Validées", point.completed)
                    )
                    .foregroundStyle(Color.accentColor.gradient)

                    LineMark(
                        x: .value("Jour", point.date, unit: .day),
                        y: .value("Prévues", point.expected)
                    )
                    .foregroundStyle(Color.secondary.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
                .frame(height: 165)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) {
                        AxisTick()
                        AxisValueLabel()
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) {
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .accessibilityLabel("Activité quotidienne sur \(model.chartDays) jours")

                HStack(spacing: 16) {
                    chartLegend(color: .accentColor, label: "Validées")
                    chartLegend(color: .secondary.opacity(0.45), label: "Prévues")
                    Spacer()
                }
                .font(.caption2)
            }
            .cardBackground()
        }
    }

    private var chartDaysBinding: Binding<Int> {
        Binding {
            model.chartDays
        } set: { newValue in
            model.chartDays = newValue
            model.refresh(habits: habits)
        }
    }

    // MARK: - Semaines

    private var weeklyChartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Huit dernières semaines", detail: "Validations")

            VStack(alignment: .leading, spacing: 12) {
                Chart(model.weeklyActivity) { week in
                    BarMark(
                        x: .value("Semaine", week.weekStart, unit: .weekOfYear),
                        y: .value("Validées", week.completed)
                    )
                    .foregroundStyle(Color.accentColor.gradient)
                }
                .frame(height: 150)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) {
                        AxisTick()
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) {
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .accessibilityLabel("Validations des huit dernières semaines")

                Text("Chaque barre représente le nombre de validations effectuées pendant la semaine.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .cardBackground()
        }
    }

    // MARK: - Année

    private var annualSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Année en un regard", detail: "12 derniers mois")

            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    annualMetric(
                        symbol: "percent",
                        title: "Réussite",
                        value: AppFormatters.percentage(model.annual.fraction),
                        tint: .blue
                    )
                    annualMetric(
                        symbol: "checkmark.circle",
                        title: "Validations",
                        value: "\(model.annual.completed)",
                        tint: .accentColor
                    )
                    annualMetric(
                        symbol: "star",
                        title: "Meilleur jour",
                        value: model.bestWeekday?.weekday.shortName ?? "—",
                        tint: .orange
                    )
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ],
                    spacing: 14
                ) {
                    ForEach(model.monthlyActivity) { month in
                        MonthHeatmapCard(
                            month: month,
                            days: model.annualActivity.filter {
                                calendar.isDate($0.date, equalTo: month.monthStart, toGranularity: .month)
                            },
                            calendar: calendar
                        )
                    }
                }

                HStack(spacing: 6) {
                    Text("Moins")
                    ForEach([0.05, 0.2, 0.45, 0.7, 1.0], id: \.self) { level in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(
                                level < 0.1
                                    ? Color.primary.opacity(0.06)
                                    : Color.accentColor.opacity(level)
                            )
                            .frame(width: 10, height: 10)
                    }
                    Text("Plus")
                    Spacer()
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .cardBackground()
        }
    }

    private func annualMetric(
        symbol: String,
        title: String,
        value: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Jours de la semaine

    private var weekdaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Réussite par jour", detail: "Sur \(model.chartDays) jours")

            VStack(alignment: .leading, spacing: 12) {
                Chart(model.weekdaySuccess) { day in
                    BarMark(
                        x: .value("Jour", day.weekday.shortName),
                        y: .value("Réussite", day.rate)
                    )
                    .foregroundStyle(Color.accentColor.gradient)
                    .cornerRadius(4)
                }
                .chartYScale(domain: 0...1)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 0.25, 0.5, 0.75, 1]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let rate = value.as(Double.self) {
                                Text("\(Int((rate * 100).rounded())) %")
                            }
                        }
                    }
                }
                .frame(height: 150)
                .accessibilityLabel("Taux de réussite par jour de la semaine")

                Text("Chaque barre indique la part des occasions validées ce jour-là. Les jours sans occasion prévue sont ignorés.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .cardBackground()
        }
    }

    // MARK: - Rapport mensuel

    private var monthlySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Tendance mensuelle", detail: "Douze derniers mois")

            VStack(alignment: .leading, spacing: 12) {
                Chart(model.monthlyActivity) { month in
                    BarMark(
                        x: .value("Mois", month.monthStart, unit: .month),
                        y: .value("Réussite", month.fraction)
                    )
                    .foregroundStyle(Color.accentColor.gradient)
                    .cornerRadius(4)
                }
                .chartYScale(domain: 0...1)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 6)) {
                        AxisTick()
                        AxisValueLabel(format: .dateTime.month(.abbreviated))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 0.25, 0.5, 0.75, 1]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let rate = value.as(Double.self) {
                                Text("\(Int((rate * 100).rounded())) %")
                            }
                        }
                    }
                }
                .frame(height: 150)
                .accessibilityLabel("Taux de réussite des douze derniers mois")

                VStack(spacing: 8) {
                    ForEach(model.monthlyActivity) { month in
                        HStack(spacing: 8) {
                            Text(AppFormatters.monthYear(month.monthStart))
                                .font(.caption)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(month.completed)/\(month.expected)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(AppFormatters.percentage(month.fraction))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
            }
            .cardBackground()
        }
    }

    // MARK: - Détail par habitude

    private var habitBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Par habitude")

            VStack(spacing: 0) {
                ForEach(Array(model.habitRows.enumerated()), id: \.element.id) { index, row in
                    performanceRow(row)

                    if index < model.habitRows.count - 1 {
                        Divider()
                            .padding(.leading, 46)
                    }
                }
            }
            .cardBackground(padding: 14)
        }
    }

    private func performanceRow(_ row: HabitStatRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                HabitIcon(
                    symbolName: row.symbolName,
                    letter: row.letterIcon,
                    color: Color(hex: row.tintColorHex),
                    size: 36
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Text(detailLine(for: row))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Text(AppFormatters.percentage(row.stats.successRate))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            ProgressBar(
                progress: row.stats.successRate,
                tint: Color(hex: row.tintColorHex),
                height: 6
            )
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func detailLine(for row: HabitStatRow) -> String {
        let unit = row.stats.streakUnit.short
        var parts = [
            "\(row.stats.totalCompletions) validation\(row.stats.totalCompletions > 1 ? "s" : "")",
            "série \(row.stats.currentStreak) \(unit)",
            "record \(row.stats.bestStreak) \(unit)"
        ]
        if row.isPaused { parts.append("en pause") }
        return parts.joined(separator: " · ")
    }

    private func chartLegend(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .foregroundStyle(.secondary)
        }
    }
}

/// Mini-calendrier d'un mois pour la carte annuelle.
private struct MonthHeatmapCard: View {
    let month: MonthActivity
    let days: [DayActivity]
    let calendar: Calendar

    private var leadingBlanks: Int {
        let weekday = calendar.component(.weekday, from: month.monthStart)
        return (weekday + 5) % 7
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(
                    month.monthStart.formatted(
                        .dateTime.month(.abbreviated).locale(AppFormatters.frenchLocale)
                    )
                )
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)

                Spacer(minLength: 4)

                Text(AppFormatters.percentage(month.fraction))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7),
                spacing: 2
            ) {
                ForEach(0..<leadingBlanks, id: \.self) { _ in
                    Color.clear.frame(height: 9)
                }
                ForEach(days) { day in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color(for: day))
                        .frame(height: 9)
                        .accessibilityElement()
                        .accessibilityLabel(AppFormatters.shortDate(day.date))
                        .accessibilityValue(accessibilityValue(for: day))
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func color(for day: DayActivity) -> Color {
        if day.completed == 0 {
            return day.expected > 0
                ? Color.accentColor.opacity(0.14)
                : Color.primary.opacity(0.06)
        }
        let fraction = day.expected > 0
            ? min(1, Double(day.completed) / Double(day.expected))
            : 1
        return Color.accentColor.opacity(0.35 + 0.65 * fraction)
    }

    private func accessibilityValue(for day: DayActivity) -> String {
        if day.expected == 0 {
            return day.completed > 0 ? "\(day.completed) validation" : "Aucune occasion"
        }
        return "\(day.completed) sur \(day.expected)"
    }
}
