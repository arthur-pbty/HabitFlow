import SwiftUI
import SwiftData

struct HabitDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("habitflow.detail.heatmapDays") private var heatmapRange = 21

    let habit: Habit

    @State private var now = Date.now
    @State private var showingEditor = false
    @State private var showingTimerFocus = false
    @State private var activeAlert: DetailAlert?
    @State private var isDeleted = false

    private var calendar: Calendar { .habitFlow }
    private var tint: Color { Color(hex: habit.colorHex) }

    private var stats: HabitStatistics {
        StatisticsCalculator().statistics(for: habit.snapshot, now: now)
    }

    private var isDueToday: Bool {
        !habit.isPaused && habit.isDue(on: now, now: now)
    }

    private var isTimerHabit: Bool {
        habit.completionMode == .timer
    }

    private var todayCount: Int {
        habit.completionCount(on: now, calendar: calendar)
    }

    private var weekCount: Int {
        habit.completionCountThisWeek(now: now, calendar: calendar)
    }

    private var isTargetReachedToday: Bool {
        habit.isTargetReached(on: now, calendar: calendar)
    }

    /// Temps cumulé aujourd'hui, minuteur en cours inclus.
    private var todayTimerSeconds: Int {
        habit.timerSeconds(on: now, now: now, calendar: calendar)
    }

    /// Temps total à fournir aujourd'hui pour atteindre l'objectif.
    ///
    /// Pour une habitude hebdomadaire, le minuteur ne compte que les
    /// validations encore disponibles sur la semaine.
    private var todayTimerGoalSeconds: Int {
        let goal = habit.effectiveTimerGoalSeconds
        if habit.frequency.usesPeriodTarget {
            let periodCount = habit.periodCompletionCount(containing: now, calendar: calendar)
            let otherDays = max(0, periodCount - todayCount)
            let remaining = max(0, habit.effectivePeriodTarget - otherDays)
            return remaining * goal
        }
        return habit.clampedDailyTarget * goal
    }

    private var periodCompletionCount: Int {
        habit.periodCompletionCount(containing: now, calendar: calendar)
    }

    private var timerProgress: Double {
        guard todayTimerGoalSeconds > 0 else { return isTargetReachedToday ? 1 : 0 }
        return min(1, Double(todayTimerSeconds) / Double(todayTimerGoalSeconds))
    }

    private var isTimerRunning: Bool {
        habit.timerRunningSince != nil
    }

    private var recentCompletions: [HabitCompletion] {
        habit.completions
            .filter { $0.day <= now }
            .sorted { lhs, rhs in
                if lhs.day == rhs.day {
                    return lhs.createdAt > rhs.createdAt
                }
                return lhs.day > rhs.day
            }
    }

    private var historyDays: [DayHistory] {
        let grouped = Dictionary(grouping: recentCompletions) {
            calendar.startOfDay(for: $0.day)
        }
        return grouped
            .map { day, completions in
                DayHistory(
                    day: day,
                    count: completions.count,
                    durationSeconds: completions.reduce(0) { $0 + $1.durationSeconds }
                )
            }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        Group {
            if isDeleted {
                Color.clear
            } else {
                content
            }
        }
        .navigationTitle(habit.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingEditor = true
                } label: {
                    Image(systemName: "pencil")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Modifier l'habitude")
            }
        }
        .sheet(isPresented: $showingEditor) {
            HabitEditorView(habit: habit)
        }
        .fullScreenCover(isPresented: $showingTimerFocus) {
            TimerFocusView(habit: habit)
        }
        .alert(item: $activeAlert) { alert in
            switch alert {
            case .delete:
                Alert(
                    title: Text("Supprimer cette habitude ?"),
                    message: Text("Son historique de validations sera définitivement supprimé. Cette action est irréversible."),
                    primaryButton: .destructive(Text("Supprimer")) {
                        deleteHabit()
                    },
                    secondaryButton: .cancel(Text("Annuler"))
                )
            case .error(let message):
                Alert(
                    title: Text("Une erreur est survenue"),
                    message: Text(message),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
        .onChange(of: isDeleted) { _, deleted in
            if deleted { dismiss() }
        }
        .task(id: habit.timerRunningSince) {
            await runTimerLoop()
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                header
                todaySection
                statisticsSection
                heatmapSection
                historySection
                managementSection
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Design.background.ignoresSafeArea())
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                HabitIcon(
                    symbolName: habit.symbolName,
                    letter: habit.displayLetter,
                    color: tint,
                    size: 64
                )

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(habit.name)
                            .font(.title2.weight(.bold))
                            .lineLimit(2)
                        if habit.isPaused {
                            Text("En pause")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.orange.opacity(0.12), in: Capsule())
                        }
                    }

                    Text(habit.scheduleDescription)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if !habit.goal.isEmpty {
                        Label(habit.goal, systemImage: "target")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(tint)
                    }
                }

                Spacer(minLength: 0)
            }

            if !habit.details.isEmpty {
                Text(habit.details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let pausedAt = habit.pausedAt {
                Text("En pause depuis le \(AppFormatters.shortDate(pausedAt))")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .cardBackground()
        .accessibilityElement(children: .combine)
    }

    // MARK: - Action du jour

    @ViewBuilder
    private var todaySection: some View {
        if isDueToday, isTimerHabit {
            timerCard
        } else {
            todayAction
        }
    }

    @ViewBuilder
    private var todayAction: some View {
        if isDueToday {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    toggleToday()
                } label: {
                    Label(
                        todayActionTitle,
                        systemImage: isTargetReachedToday
                            ? "arrow.uturn.backward.circle"
                            : "checkmark.circle.fill"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 46)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                .tint(isTargetReachedToday ? Color.secondary : Color.accentColor)

                if habit.frequency.usesPeriodTarget {
                    progressRow(
                        value: min(1, Double(periodCompletionCount) / Double(max(habit.effectivePeriodTarget, 1))),
                        label: "\(periodCompletionCount)/\(habit.effectivePeriodTarget) validations \(periodLabel)"
                    )
                } else if habit.clampedDailyTarget > 1 {
                    progressRow(
                        value: min(1, Double(todayCount) / Double(habit.clampedDailyTarget)),
                        label: "\(todayCount)/\(habit.clampedDailyTarget) validations aujourd'hui"
                    )
                }
            }
            .cardBackground()
        } else if habit.isPaused {
            Label("Habitude en pause. Réactivez-la pour la suivre à nouveau.", systemImage: "pause.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(padding: 14)
        } else {
            Label("Cette habitude n'est pas prévue aujourd'hui.", systemImage: "moon.zzz")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(padding: 14)
        }
    }

    private var todayActionTitle: String {
        if isTargetReachedToday {
            return habit.frequency.usesPeriodTarget
                ? "Annuler la dernière validation"
                : "Annuler la validation du jour"
        }
        if habit.frequency.usesPeriodTarget {
            return "Valider (\(periodCompletionCount)/\(habit.effectivePeriodTarget))"
        }
        if habit.clampedDailyTarget > 1 {
            return "Ajouter une validation (\(todayCount)/\(habit.clampedDailyTarget))"
        }
        return "Marquer comme terminée"
    }

    private func progressRow(value: Double, label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ProgressView(value: value)
                .tint(tint)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    // MARK: - Minuteur

    private var timerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label("Minuteur", systemImage: "stopwatch")
                    .font(.headline)

                Spacer(minLength: 8)

                Text(AppFormatters.clockDuration(seconds: todayTimerSeconds))
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isTargetReachedToday ? tint : Color.primary)
                    .contentTransition(.numericText())

                Button {
                    showingTimerFocus = true
                    Haptics.selection()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 34, height: 34)
                        .background(tint.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Ouvrir le minuteur en plein écran")
            }

            ProgressView(value: timerProgress)
                .tint(tint)
                .scaleEffect(x: 1, y: 1.6, anchor: .center)

            HStack(alignment: .firstTextBaseline) {
                Text(timerStatusLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text("\(AppFormatters.compactDuration(seconds: habit.effectiveTimerGoalSeconds)) / validation")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if isTargetReachedToday {
                Label("Objectif atteint", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)

                Button(action: toggleToday) {
                    Label(
                        habit.frequency.usesPeriodTarget
                            ? "Annuler la dernière validation"
                            : "Annuler la validation du jour",
                        systemImage: "arrow.uturn.backward.circle"
                    )
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 42)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                .tint(.secondary)
            } else {
                HStack(spacing: 10) {
                    Button(action: toggleTimer) {
                        Label(
                            isTimerRunning
                                ? "Pause"
                                : (todayTimerSeconds > 0 ? "Reprendre" : "Démarrer"),
                            systemImage: isTimerRunning ? "pause.fill" : "play.fill"
                        )
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                    .tint(tint)

                    Menu {
                        Button("Ajouter 1 min") { adjustTimer(by: 60) }
                        Button("Ajouter 5 min") { adjustTimer(by: 300) }
                        Button("Ajouter 10 min") { adjustTimer(by: 600) }
                        Divider()
                        Button("Retirer 1 min") { adjustTimer(by: -60) }
                        Button("Retirer 5 min") { adjustTimer(by: -300) }
                        Button("Retirer 10 min") { adjustTimer(by: -600) }
                    } label: {
                        Label("Ajuster", systemImage: "slider.horizontal.3")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                    .tint(tint)
                }

                Text("Le minuteur s'arrête automatiquement lorsque l'objectif est atteint. Ajustez le temps si vous avez oublié de le démarrer.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .cardBackground()
    }

    private var timerStatusLabel: String {
        if isTargetReachedToday {
            return "Objectif atteint"
        }
        if isTimerRunning {
            return "En cours"
        }
        if todayTimerSeconds > 0 {
            return "En pause"
        }
        return "Prêt à démarrer"
    }

    // MARK: - Statistiques

    private var statisticsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Statistiques")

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
                    value: "\(stats.totalCompletions)",
                    detail: "depuis la création",
                    tint: tint
                )
                StatCard(
                    symbol: "flame",
                    title: "Série actuelle",
                    value: "\(stats.currentStreak)",
                    detail: pluralized(stats.currentStreak, unit: stats.streakUnit),
                    tint: .orange
                )
                StatCard(
                    symbol: "trophy",
                    title: "Meilleure série",
                    value: "\(stats.bestStreak)",
                    detail: pluralized(stats.bestStreak, unit: stats.streakUnit),
                    tint: .yellow
                )
                StatCard(
                    symbol: "percent",
                    title: "Réussite",
                    value: AppFormatters.percentage(stats.successRate),
                    detail: "\(stats.successes)/\(stats.opportunities) occasions",
                    tint: tint
                )
            }
        }
    }

    private func pluralized(_ value: Int, unit: StreakUnit) -> String {
        switch unit {
        case .days:
            return value > 1 ? "jours consécutifs" : "jour consécutif"
        case .weeks:
            return value > 1 ? "semaines consécutives" : "semaine consécutive"
        case .months:
            return value > 1 ? "mois consécutifs" : "mois consécutif"
        case .cycles:
            return value > 1 ? "cycles consécutifs" : "cycle consécutif"
        }
    }

    private var periodLabel: String {
        switch habit.frequency {
        case .weekly:
            return "cette semaine"
        case .everyNWeeks:
            return "sur ce cycle"
        case .monthly:
            return "ce mois-ci"
        case .daily, .specificDays:
            return "aujourd'hui"
        }
    }

    // MARK: - Historique visuel

    private var heatmapSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Dernières semaines")
                    .font(.title3.weight(.semibold))

                Spacer(minLength: 8)

                Menu {
                    ForEach(heatmapOptions, id: \.self) { option in
                        Button {
                            heatmapRange = option
                        } label: {
                            if option == heatmapRange {
                                Label("\(option) jours", systemImage: "checkmark")
                            } else {
                                Text("\(option) jours")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("\(heatmapRange) jours")
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Nombre de jours affichés")
            }

            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7),
                    spacing: 6
                ) {
                    ForEach(heatmapDays, id: \.self) { day in
                        heatmapCell(for: day)
                    }
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), alignment: .leading),
                        GridItem(.flexible(), alignment: .leading)
                    ],
                    spacing: 6
                ) {
                    legend(color: tint, label: "Validée")
                    legend(color: tint.opacity(0.45), label: "En cours")
                    legend(color: tint.opacity(0.14), label: "Prévue")
                    legend(color: Color.primary.opacity(0.06), label: "Hors fréquence")
                }
            }
            .cardBackground()
        }
    }

    private func heatmapCell(for day: Date) -> some View {
        let count = habit.completionCount(on: day, calendar: calendar)
        let target = habit.frequency.usesPeriodTarget ? 1 : habit.clampedDailyTarget
        let completed = count >= target
        let partial = count > 0 && !completed
        let due = habit.isDue(on: day, now: now)
        let isToday = calendar.isDateInToday(day)

        return RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(
                completed
                    ? tint
                    : (partial
                        ? tint.opacity(0.45)
                        : (due ? tint.opacity(0.14) : Color.primary.opacity(0.06)))
            )
            .frame(height: 28)
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(tint.opacity(0.8), lineWidth: 1.5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(AppFormatters.shortDate(day))
            .accessibilityValue(
                completed
                    ? "Validée"
                    : (partial
                        ? "\(count) validation\(count > 1 ? "s" : "") sur \(target)"
                        : (due ? "Prévue, non validée" : "Hors fréquence"))
            )
    }

    private func legend(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 9, height: 9)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var heatmapOptions: [Int] {
        [7, 14, 21, 30, 60, 90]
    }

    private var heatmapDays: [Date] {
        let today = calendar.startOfDay(for: now)
        let clampedRange = max(7, min(heatmapRange, 365))
        return (0..<clampedRange).reversed().compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }
    }

    // MARK: - Historique

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Historique",
                detail: historyDays.isEmpty ? nil : "\(historyDays.count) jour\(historyDays.count > 1 ? "s" : "")"
            )

            if historyDays.isEmpty {
                Text("Aucune validation enregistrée pour le moment.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardBackground()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(historyDays.prefix(10).enumerated()), id: \.element.id) { index, entry in
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(tint)
                            Text(AppFormatters.relativeDay(entry.day, calendar: calendar, now: now))
                                .font(.subheadline)
                            Spacer(minLength: 8)
                            if entry.count > 1 {
                                Text("×\(entry.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(tint)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(tint.opacity(0.12), in: Capsule())
                            }
                            if entry.durationSeconds > 0 {
                                Text(AppFormatters.compactDuration(seconds: entry.durationSeconds))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Text(AppFormatters.shortDate(entry.day))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 10)

                        if index < min(historyDays.count, 10) - 1 {
                            Divider()
                        }
                    }
                }
                .cardBackground(padding: 14)
            }
        }
    }

    // MARK: - Gestion

    private var managementSection: some View {
        VStack(spacing: 10) {
            Button {
                togglePause()
            } label: {
                Label(
                    habit.isPaused ? "Réactiver l'habitude" : "Mettre en pause",
                    systemImage: habit.isPaused ? "play.fill" : "pause.fill"
                )
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))

            Button(role: .destructive) {
                activeAlert = .delete
            } label: {
                Label("Supprimer l'habitude", systemImage: "trash")
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
            .tint(.red)
        }
    }

    // MARK: - Minuteur, suite

    @MainActor
    private func runTimerLoop() async {
        guard habit.timerRunningSince != nil else { return }

        while !Task.isCancelled, habit.timerRunningSince != nil {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { break }

            now = .now
            do {
                let reached = try HabitService(context: context)
                    .advanceTimerIfNeeded(for: habit, now: now)
                if reached {
                    Haptics.success()
                }
                if habit.timerRunningSince == nil {
                    LiveActivityManager.shared.sync(for: habit)
                    refreshNotifications()
                }
            } catch {
                // Une erreur passagère de sauvegarde sera retentée à la
                // seconde suivante ; le minuteur reste affiché.
            }
        }
    }

    private func toggleTimer() {
        do {
            let service = HabitService(context: context)
            if isTimerRunning {
                try service.pauseTimer(for: habit, now: .now)
                Haptics.impact(.light)
            } else {
                try service.startTimer(for: habit, now: .now)
                Haptics.impact(.medium)
            }
            withAnimation(.snappy(duration: 0.2)) {
                now = .now
            }
            LiveActivityManager.shared.sync(for: habit)
            refreshNotifications()
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    private func adjustTimer(by seconds: Int) {
        do {
            try HabitService(context: context)
                .adjustTimer(for: habit, by: seconds, on: now, now: .now)
            withAnimation(.snappy(duration: 0.2)) {
                now = .now
            }
            Haptics.selection()
            refreshNotifications()
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    // MARK: - Actions

    private func toggleToday() {
        do {
            let completed = try HabitService(context: context).toggleCompletion(for: habit, on: now)
            if completed {
                Haptics.success()
            } else {
                Haptics.impact(.light)
            }
            withAnimation(.snappy(duration: 0.25)) {
                now = .now
            }
            refreshNotifications()
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    private func refreshNotifications() {
        guard habit.reminderEnabled, !habit.isPaused else { return }
        Task { await NotificationService.shared.schedule(for: habit) }
    }

    private func togglePause() {
        do {
            let service = HabitService(context: context)
            if habit.isPaused {
                try service.resume(habit)
                Haptics.success()
                if habit.reminderEnabled {
                    Task { await NotificationService.shared.schedule(for: habit) }
                }
            } else {
                try service.pause(habit)
                NotificationService.shared.cancel(for: habit.id)
                Haptics.impact(.medium)
            }
            withAnimation(.snappy) {
                now = .now
            }
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    private func deleteHabit() {
        NotificationService.shared.cancel(for: habit.id)
        LiveActivityManager.shared.end(for: habit)
        do {
            isDeleted = true
            try HabitService(context: context).delete(habit)
            Haptics.success()
        } catch {
            isDeleted = false
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }
}

private struct DayHistory: Identifiable {
    let day: Date
    let count: Int
    let durationSeconds: Int

    var id: Date { day }
}

private enum DetailAlert: Identifiable {
    case delete
    case error(String)

    var id: String {
        switch self {
        case .delete: "delete"
        case .error: "error"
        }
    }
}
