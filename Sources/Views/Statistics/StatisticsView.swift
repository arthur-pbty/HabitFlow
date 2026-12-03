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

    @State private var showingMonthlySummary = false
    @State private var showingYearReview = false

    /// En décembre et début janvier, le récap annuel est mis en avant.
    private var isYearReviewSeason: Bool {
        let components = calendar.dateComponents([.month, .day], from: .now)
        return components.month == 12 || (components.month == 1 && (components.day ?? 1) <= 15)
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
                    if isYearReviewSeason {
                        yearReviewBanner
                    }
                    overviewSection
                    motivationSection
                    insightsSection
                    weeklyChartSection
                    annualSection
                    habitBreakdownSection
                }
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, 6)
            .padding(.bottom, 32)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Progrès")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showingMonthlySummary) {
            MonthlySummaryView()
        }
        .sheet(isPresented: $showingYearReview) {
            YearReviewView()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showingMonthlySummary = true
                    } label: {
                        Label("Résumé du mois", systemImage: "calendar")
                    }
                    Button {
                        showingYearReview = true
                    } label: {
                        Label("Ton année \(String(YearReviewView.defaultYear()))", systemImage: "sparkles")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Partager un récapitulatif")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    CalendarView()
                } label: {
                    Image(systemName: "calendar")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Calendrier")
            }
        }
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

    // MARK: - Ton année

    private var yearReviewBanner: some View {
        Button {
            showingYearReview = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ton année \(String(YearReviewView.defaultYear())) est prête")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Tes chiffres clés, à partager")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [Color(hex: "#1F3A5F"), Color(hex: "#3E9C7A")],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Constats

    private var insights: [Insight] {
        let active = habits.filter { !$0.isPaused }
        let completions = active.flatMap(\.completions)
        var moodSums: [Date: (total: Int, count: Int)] = [:]
        for completion in completions {
            guard let mood = completion.mood else { continue }
            let day = calendar.startOfDay(for: completion.day)
            let current = moodSums[day] ?? (0, 0)
            moodSums[day] = (current.total + mood.rawValue, current.count + 1)
        }
        let moods = moodSums.mapValues { Double($0.total) / Double(max($0.count, 1)) }
        return InsightsEngine(calendar: calendar).insights(
            habits: active.map(\.snapshot),
            completionTimes: completions.map(\.createdAt),
            dayMoods: moods
        )
    }

    @ViewBuilder
    private var insightsSection: some View {
        let items = insights
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Constats")
                    .font(.title3.weight(.semibold))
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(items) { insight in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: insight.symbolName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 22)
                            Text(insight.text)
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(padding: 14)
            }
        }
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

    /// Les quatre chiffres clés sur une seule carte.
    private var overviewSection: some View {
        HStack(spacing: 0) {
            overviewColumn("\(model.aggregate.currentStreak)", "Série", tint: .orange)
            Divider().frame(height: 34)
            overviewColumn("\(model.aggregate.bestStreak)", "Record")
            Divider().frame(height: 34)
            overviewColumn(AppFormatters.percentage(model.aggregate.successRate), "Réussite")
            Divider().frame(height: 34)
            overviewColumn("\(model.aggregate.totalCompletions)", "Total")
        }
        .cardBackground(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private func overviewColumn(_ value: String, _ label: String, tint: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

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
