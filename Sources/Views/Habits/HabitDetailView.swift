import Charts
import SwiftData
import SwiftUI

struct HabitDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(PreferencesStore.self) private var preferences
    @AppStorage("habitflow.detail.heatmapDays") private var heatmapRange = 21

    let habit: Habit

    @State private var now = Date.now
    @State private var showingEditor = false
    @State private var showingTimerFocus = false
    @State private var showingWorkout = false
    @State private var performanceExerciseID: UUID?
    @State private var confirmingRelapse = false
    @State private var activeAlert: DetailAlert?
    @State private var isDeleted = false
    @State private var journalTarget: JournalTarget?
    @State private var isSyncingHealth = false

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

    private var isQuantityHabit: Bool {
        habit.completionMode == .quantity
    }

    private var todayQuantity: Int {
        habit.quantity(on: now, calendar: calendar)
    }

    private var freezePolicy: StreakFreezePolicy {
        preferences.freezePolicy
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
        return
            grouped
            .map { day, completions in
                let journal =
                    completions
                    .filter(\.hasJournalEntry)
                    .max { $0.createdAt < $1.createdAt }
                return DayHistory(
                    day: day,
                    count: completions.count,
                    durationSeconds: completions.reduce(0) { $0 + $1.durationSeconds },
                    quantity: habit.completionMode == .quantity
                        ? habit.quantity(on: day, calendar: calendar)
                        : 0,
                    note: journal?.trimmedNote ?? "",
                    mood: journal?.mood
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
                Menu {
                    Button {
                        showingEditor = true
                    } label: {
                        Label("Modifier", systemImage: "pencil")
                    }
                    Button {
                        togglePause()
                    } label: {
                        Label(
                            habit.isPaused ? "Réactiver" : "Mettre en pause",
                            systemImage: habit.isPaused ? "play.fill" : "pause.fill"
                        )
                    }
                    Divider()
                    Button(role: .destructive) {
                        activeAlert = .delete
                    } label: {
                        Label("Supprimer", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Options de l'habitude")
            }
        }
        .sheet(isPresented: $showingEditor) {
            HabitEditorView(habit: habit)
        }
        .fullScreenCover(isPresented: $showingTimerFocus) {
            TimerFocusView(habit: habit)
        }
        .fullScreenCover(
            isPresented: $showingWorkout,
            onDismiss: {
                now = .now
            }
        ) {
            WorkoutSessionView(habit: habit)
        }
        .sheet(item: $journalTarget) { target in
            JournalEditorView(habit: habit, day: target.day)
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
                goalSection
                statisticsSection
                performanceSection
                freezeSection
                heatmapSection
                historySection
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Design.background.ignoresSafeArea())
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            HabitIcon(
                symbolName: habit.symbolName,
                letter: habit.displayLetter,
                color: tint,
                size: 44
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.isPaused ? "En pause · \(habit.scheduleDescription)" : habit.scheduleDescription)
                    .font(.subheadline)
                    .foregroundStyle(habit.isPaused ? Color.orange : Color.secondary)
                if !habit.goal.isEmpty {
                    Text(habit.goal)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(tint)
                }
                if !habit.details.isEmpty {
                    Text(habit.details)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Action du jour

    @ViewBuilder
    private var todaySection: some View {
        if isDueToday, isTimerHabit {
            timerCard
        } else if isDueToday, isQuantityHabit {
            quantityCard
        } else if isDueToday, habit.completionMode == .workout {
            workoutCard
        } else if habit.completionMode == .quit {
            quitCard
        } else if habit.completionMode == .limit {
            limitCard
        } else {
            todayAction
        }
    }

    // MARK: - Limite

    private var limitCard: some View {
        let amount = habit.quantity(on: now, calendar: calendar)
        let limit = habit.effectiveQuantityGoal
        let exceeded = amount > limit
        let color: Color = exceeded ? .orange : tint
        return VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text("\(amount)")
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .contentTransition(.numericText())
                Text("sur \(limit) \(habit.displayQuantityUnit) maximum")
                    .font(.headline)
                Text(exceeded ? "Limite dépassée aujourd'hui" : (amount == limit ? "Limite atteinte, on s'arrête là" : "Encore \(limit - amount) possible(s)"))
                    .font(.subheadline)
                    .foregroundStyle(exceeded ? Color.orange : .secondary)
            }
            .frame(maxWidth: .infinity)

            ProgressView(value: QuantityMath.fraction(amount: amount, goal: limit))
                .tint(color)

            HStack(spacing: 10) {
                Button {
                    changeLimit(-habit.effectiveQuantityStep)
                } label: {
                    Image(systemName: "minus")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .frame(width: 56, height: 50)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(amount == 0)
                .accessibilityLabel("Retirer \(habit.effectiveQuantityStep)")

                Button {
                    changeLimit(habit.effectiveQuantityStep)
                } label: {
                    Label("+\(habit.effectiveQuantityStep) \(habit.displayQuantityUnit)", systemImage: "plus")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .cardBackground(padding: 18)
    }

    private func changeLimit(_ amount: Int) {
        do {
            let within = try HabitService(context: context).addLimitQuantity(amount, for: habit, on: now)
            if within { Haptics.selection() } else { Haptics.warning() }
            withAnimation(.snappy(duration: 0.2)) {
                now = .now
            }
        } catch {
            activeAlert = .error(error.localizedDescription)
        }
    }

    // MARK: - À arrêter

    private var quitCard: some View {
        let elapsed = Int(habit.quitElapsed(now: now))
        let days = elapsed / 86_400
        let hours = (elapsed % 86_400) / 3_600
        let best = habit.quitBestDays(now: now)
        return VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text("\(days)")
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                Text(days == 1 ? "jour sans craquer" : "jours sans craquer")
                    .font(.headline)
                Text(hours > 0 ? "et \(hours) h · record : \(best) j" : "Record : \(best) j")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)

            Button {
                confirmingRelapse = true
            } label: {
                Text("J'ai craqué")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .confirmationDialog("Remettre le compteur à zéro ?", isPresented: $confirmingRelapse, titleVisibility: .visible) {
                Button("Oui, j'ai craqué", role: .destructive) { recordRelapse() }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Ce n'est pas un échec : votre record reste enregistré et chaque jour compte à nouveau dès maintenant.")
            }
        }
        .cardBackground(padding: 18)
    }

    private func recordRelapse() {
        do {
            try HabitService(context: context).recordRelapse(for: habit)
            Haptics.warning()
            withAnimation(.snappy(duration: 0.25)) {
                now = .now
            }
        } catch {
            activeAlert = .error(error.localizedDescription)
        }
    }

    // MARK: - Séance

    private var workoutCard: some View {
        let done = habit.workoutDone(on: now, calendar: calendar)
        let steps = habit.workoutSteps(on: now, calendar: calendar)
        let finished = isTargetReachedToday
        let routine = habit.workoutRoutine(on: now, calendar: calendar)
        return VStack(alignment: .leading, spacing: 12) {
            if habit.workoutRoutines.count > 1, let routine {
                Label("Aujourd'hui : \(routine.displayName)", systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
            }
            VStack(spacing: 0) {
                ForEach(routine?.exercises ?? []) { exercise in
                    let exerciseSteps = steps.filter { $0.exercise.id == exercise.id }
                    let exerciseDone = finished || exerciseSteps.allSatisfy { $0.index < done }
                    HStack(spacing: 10) {
                        Image(systemName: exerciseDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(exerciseDone ? tint : Color.secondary.opacity(0.5))
                        Text(exercise.displayName)
                            .strikethrough(exerciseDone, color: .secondary)
                            .foregroundStyle(exerciseDone ? .secondary : .primary)
                        Spacer(minLength: 8)
                        Text(exercise.compactLabel)
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 7)
                }
            }

            if finished {
                Button {
                    toggleToday()
                } label: {
                    Label("Séance faite · annuler", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                .tint(Color.secondary)
            } else {
                Button {
                    showingWorkout = true
                } label: {
                    Label(done > 0 ? "Reprendre la séance" : "Commencer la séance", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                .tint(tint)
            }
        }
        .cardBackground()
    }

    // MARK: - Objectif à échéance

    @ViewBuilder
    private var goalSection: some View {
        if let goal = habit.deadlineGoal, let progress = habit.deadlineGoalProgress(now: now, calendar: calendar) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Label(goalTitle(goal), systemImage: progress.isReached ? "flag.checkered" : "flag")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(progress.isReached ? tint : Color.primary)
                    Spacer(minLength: 8)
                    Text("\(progress.current)/\(progress.target)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                }
                ProgressView(value: progress.fraction)
                    .tint(progress.isExpired ? Color.orange : tint)
                Text(goalDetail(goal, progress))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .cardBackground(padding: 14)
        }
    }

    private func goalTitle(_ goal: DeadlineGoal) -> String {
        switch goal.kind {
        case .completions:
            return "\(goal.clampedTarget) validations"
        case .exerciseBest:
            return "\(goal.exerciseName ?? "Exercice") : \(goal.clampedTarget) d'affilée"
        }
    }

    private func goalDetail(_ goal: DeadlineGoal, _ progress: DeadlineGoalProgress) -> String {
        if progress.isReached { return "Objectif atteint, bravo !" }
        if progress.isExpired { return "Échéance du \(AppFormatters.shortDate(goal.deadline)) dépassée." }
        let days = progress.daysLeft == 0 ? "aujourd'hui" : "dans \(progress.daysLeft) j"
        if goal.kind == .completions, let pace = progress.weeklyPaceNeeded {
            let rounded = (pace * 10).rounded() / 10
            return "Échéance \(days) · environ \(rounded.formatted(.number.locale(AppFormatters.frenchLocale))) par semaine"
        }
        return "Échéance \(days) · encore \(progress.remaining) à gagner"
    }

    // MARK: - Performances

    private var performanceExercises: [WorkoutLoggedExercise] {
        WorkoutHistory.exercises(in: habit.workoutLog)
    }

    @ViewBuilder
    private var performanceSection: some View {
        let exercises = performanceExercises
        if habit.completionMode == .workout, !exercises.isEmpty {
            let selected = exercises.first { $0.id == performanceExerciseID } ?? exercises[0]
            let totals = Array(WorkoutHistory.dailyTotals(habit.workoutLog, exerciseID: selected.id, calendar: calendar).suffix(30))
            let record = WorkoutHistory.best(habit.workoutLog, exerciseID: selected.id, calendar: calendar)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Performances")
                        .font(.title3.weight(.semibold))
                    Spacer(minLength: 8)
                    Menu {
                        ForEach(exercises) { exercise in
                            Button(exercise.name) { performanceExerciseID = exercise.id }
                        }
                    } label: {
                        Label(selected.name, systemImage: "chevron.up.chevron.down")
                            .font(.subheadline.weight(.medium))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Chart(totals) { point in
                        LineMark(
                            x: .value("Jour", point.day, unit: .day),
                            y: .value("Total", point.total)
                        )
                        .foregroundStyle(tint)
                        .interpolationMethod(.monotone)
                        PointMark(
                            x: .value("Jour", point.day, unit: .day),
                            y: .value("Total", point.total)
                        )
                        .foregroundStyle(tint)
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading)
                    }
                    .frame(height: 150)

                    Text(
                        selected.kind == .reps
                            ? "Total par séance (toutes séries). Record d'affilée : \(record) rép."
                            : "Temps total par séance. Record : \(WorkoutExercise.durationLabel(record))"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .cardBackground(padding: 14)
            }
        }
    }

    // MARK: - Quantité

    private var quantityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label("Quantité", systemImage: "plus.forwardslash.minus")
                    .font(.headline)
                Spacer(minLength: 8)
                Text(
                    QuantityMath.label(
                        amount: todayQuantity,
                        goal: habit.dailyQuantityGoal,
                        unit: habit.displayQuantityUnit
                    )
                )
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isTargetReachedToday ? tint : Color.primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }

            ProgressView(
                value: QuantityMath.fraction(amount: todayQuantity, goal: habit.dailyQuantityGoal)
            )
            .tint(tint)
            .scaleEffect(x: 1, y: 1.6, anchor: .center)

            if isTargetReachedToday {
                Label("Objectif atteint", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
            }

            HStack(spacing: 10) {
                Button {
                    addQuantity(-habit.effectiveQuantityStep)
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                .tint(tint)
                .disabled(todayQuantity == 0)
                .accessibilityLabel("Retirer \(habit.effectiveQuantityStep) \(habit.displayQuantityUnit)")

                Button {
                    addQuantity(habit.effectiveQuantityStep)
                } label: {
                    Label("+\(habit.effectiveQuantityStep) \(habit.displayQuantityUnit)", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                .tint(tint)

                Menu {
                    ForEach([2, 5, 10], id: \.self) { factor in
                        Button("+\(factor * habit.effectiveQuantityStep) \(habit.displayQuantityUnit)") {
                            addQuantity(factor * habit.effectiveQuantityStep)
                        }
                    }
                    Divider()
                    if !isTargetReachedToday {
                        Button("Atteindre l'objectif") {
                            addQuantity(max(0, habit.dailyQuantityGoal - todayQuantity))
                        }
                    }
                    Button("Remettre à zéro", role: .destructive) {
                        addQuantity(-todayQuantity)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
                .tint(tint)
                .accessibilityLabel("Plus d'options")
            }

            if habit.healthMetric != .none {
                Button {
                    Task { await syncHealth() }
                } label: {
                    HStack(spacing: 6) {
                        if isSyncingHealth {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "heart.text.square")
                        }
                        Text("Relire « \(habit.healthMetric.title) » dans Santé")
                    }
                    .font(.footnote.weight(.medium))
                }
                .disabled(isSyncingHealth)
            }
        }
        .cardBackground()
    }

    private func addQuantity(_ amount: Int) {
        guard amount != 0 else { return }
        do {
            let reached = try HabitService(context: context).addQuantity(amount, for: habit, on: now)
            if reached {
                Haptics.success()
            } else {
                Haptics.selection()
            }
            withAnimation(.snappy(duration: 0.2)) {
                now = .now
            }
            refreshNotifications()
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    private func syncHealth() async {
        isSyncingHealth = true
        defer { isSyncingHealth = false }
        do {
            try await HealthService.requestAuthorization(for: [habit.healthMetric])
        } catch {
            activeAlert = .error(error.localizedDescription)
            return
        }
        let reached = await HealthSync.syncToday(habits: [habit], context: context)
        if !reached.isEmpty { Haptics.success() }
        withAnimation(.snappy(duration: 0.2)) {
            now = .now
        }
    }

    // MARK: - Jokers

    private var freezableDays: [Date] {
        freezePolicy.freezableDays(
            habit: habit.snapshot,
            frozenDays: habit.freezeDays,
            now: now
        )
    }

    /// Une seule ligne, seulement quand un joker est utile.
    @ViewBuilder
    private var freezeSection: some View {
        if !habit.isPaused,
            !habit.frequency.usesPeriodTarget,
            freezePolicy.perMonth > 0,
            let day = freezableDays.first
        {
            HStack(spacing: 10) {
                Image(systemName: "snowflake")
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Oubli \(AppFormatters.relativeDay(day, calendar: calendar, now: now).lowercased()) ?")
                        .font(.subheadline.weight(.medium))
                    Text("\(freezePolicy.remaining(in: habit.freezeDays, monthContaining: day)) joker(s) ce mois-ci")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button("Utiliser") {
                    freeze(day)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.cyan)
            }
            .cardBackground(padding: 14)
        }
    }

    private func freeze(_ day: Date) {
        do {
            let applied = try HabitService(context: context)
                .freeze(habit, on: day, policy: freezePolicy, now: now)
            if applied {
                Haptics.success()
            } else {
                Haptics.warning()
            }
            withAnimation(.snappy(duration: 0.2)) {
                now = .now
            }
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    private func unfreeze(_ day: Date) {
        do {
            try HabitService(context: context).unfreeze(habit, on: day)
            Haptics.impact(.light)
            withAnimation(.snappy(duration: 0.2)) {
                now = .now
            }
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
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
                .tint(Color.secondary)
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
        // Un seul calcul par rendu : chaque accès à `stats` reconstruit
        // l'instantané et parcourt tout l'historique.
        let stats = self.stats
        return HStack(spacing: 0) {
            statColumn(value: "\(stats.currentStreak)", label: "Série", tint: .orange)
            Divider().frame(height: 34)
            statColumn(value: "\(stats.bestStreak)", label: "Record", tint: .primary)
            Divider().frame(height: 34)
            statColumn(value: AppFormatters.percentage(stats.successRate), label: "Réussite", tint: .primary)
            Divider().frame(height: 34)
            statColumn(value: "\(stats.totalCompletions)", label: "Total", tint: .primary)
        }
        .cardBackground(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private func statColumn(value: String, label: String, tint: Color) -> some View {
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
        // Instantané et jokers lus une seule fois pour toute la grille (jusqu'à
        // 90 cases) : chacun parcourt l'historique ou décode du JSON.
        let snapshot = habit.snapshot
        let freezeDays = habit.freezeDays
        return VStack(alignment: .leading, spacing: 12) {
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
                        heatmapCell(for: day, snapshot: snapshot, freezeDays: freezeDays)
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
                    if !freezeDays.isEmpty {
                        legend(color: Color.cyan.opacity(0.25), label: "Joker")
                    }
                }
            }
            .cardBackground()
        }
    }

    private func heatmapCell(for day: Date, snapshot: HabitSnapshot, freezeDays: Set<Date>) -> some View {
        let count = snapshot.completionCount(on: day, calendar: calendar)
        let target = habit.frequency.usesPeriodTarget ? 1 : habit.clampedDailyTarget
        let completed = count >= target
        let partial = count > 0 && !completed
        let due = SchedulingEngine(calendar: calendar).isDue(snapshot, on: day, now: now)
        let isToday = calendar.isDateInToday(day)
        let frozen = freezeDays.contains(calendar.startOfDay(for: day))

        return RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(
                completed
                    ? tint
                    : (partial
                        ? tint.opacity(0.45)
                        : (frozen
                            ? Color.cyan.opacity(0.25)
                            : (due ? tint.opacity(0.14) : Color.primary.opacity(0.06))))
            )
            .frame(height: 28)
            .overlay {
                if frozen {
                    Image(systemName: "snowflake")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.cyan)
                }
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
                        : (frozen ? "Joker" : (due ? "Prévue, non validée" : "Hors fréquence")))
            )
            .contextMenu {
                if frozen {
                    Button("Retirer le joker", systemImage: "xmark.circle") {
                        unfreeze(day)
                    }
                }
            }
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
        // Regroupement des validations calculé une seule fois par rendu.
        let days = Array(historyDays.prefix(5))
        return VStack(alignment: .leading, spacing: 12) {
            if !days.isEmpty {
                SectionHeader(title: "Historique")

                VStack(spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.element.id) { index, entry in
                        Button {
                            journalTarget = JournalTarget(day: entry.day)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 10) {
                                    if let mood = entry.mood {
                                        Text(mood.emoji)
                                    } else {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(tint)
                                    }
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
                                    if entry.quantity > 0 {
                                        Text("\(entry.quantity) \(habit.displayQuantityUnit)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                            .lineLimit(1)
                                    }
                                    Text(AppFormatters.shortDate(entry.day))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if !entry.note.isEmpty {
                                    Text(entry.note)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                        .padding(.leading, 30)
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Ouvre la note de cette journée")

                        if index < days.count - 1 {
                            Divider()
                        }
                    }
                }
                .cardBackground(padding: 14)
            }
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
    let quantity: Int
    let note: String
    let mood: JournalMood?

    var id: Date { day }
}

private struct JournalTarget: Identifiable {
    let day: Date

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
