import SwiftData
import SwiftUI

struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PreferencesStore.self) private var preferences
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @State private var showingEditor = false
    @State private var now = Date.now
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var journalHabit: Habit?
    @State private var relapseHabit: Habit?
    @State private var chainSuggestion: Habit?

    private var activeHabits: [Habit] {
        habits.filter { !$0.isPaused }
    }

    /// Habitudes prévues aujourd'hui. Chaque `isDue` reconstruit l'instantané
    /// de l'habitude : le corps de la vue l'appelle une seule fois par rendu
    /// et transmet le résultat aux sous-vues.
    private var dueHabits: [Habit] {
        activeHabits.filter { $0.isDue(on: now, now: now) }
    }

    /// Série globale en cours. Seule la série est affichée : inutile de
    /// calculer toutes les statistiques agrégées.
    private var currentStreak: Int {
        StatisticsCalculator().globalStreaks(habits: activeHabits.map(\.snapshot), now: now).current
    }

    /// Catégories réellement utilisées, pour les filtres.
    private var usedCategories: [HabitCategory] {
        let used = Set(activeHabits.map(\.category))
        return HabitCategory.allCases.filter { used.contains($0) }
    }

    private var showsCategoryFilter: Bool {
        usedCategories.count > 1 || usedCategories.first.map { $0 != .none } == true
    }

    private var selectedCategory: HabitCategory? {
        guard let category = preferences.dashboardCategory,
            usedCategories.contains(category)
        else { return nil }
        return category
    }

    /// Habitudes du jour après filtre de catégorie.
    private func visibleHabits(among due: [Habit]) -> [Habit] {
        guard let selectedCategory else { return due }
        return due.filter { $0.category == selectedCategory }
    }

    /// Groupes par moment de la journée, le moment en cours d'abord.
    private func momentGroups(of visible: [Habit]) -> [MomentGroup] {
        let hour = Calendar.habitFlow.component(.hour, from: now)
        return TimeOfDay.displayOrder(currentHour: hour).compactMap { moment in
            let habits = visible.filter { $0.timeOfDay == moment }
            return habits.isEmpty ? nil : MomentGroup(moment: moment, habits: habits)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                if activeHabits.isEmpty {
                    EmptyStateView(
                        symbol: "sparkles",
                        title: "Commencez votre première habitude",
                        message: "Choisissez une action simple, puis revenez chaque jour pour construire votre régularité.",
                        actionTitle: "Créer une habitude"
                    ) {
                        showingEditor = true
                    }
                } else {
                    let due = dueHabits
                    summaryCard(due: due)
                    todaySection(due: due)
                }
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, Spacing.xxs)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Aujourd'hui")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    SettingsView()
                } label: {
                    ToolbarIcon(systemName: "gearshape")
                }
                .accessibilityLabel("Réglages")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingEditor = true
                } label: {
                    ToolbarIcon(systemName: "plus")
                }
                .accessibilityLabel("Nouvelle habitude")
            }
        }
        .sheet(isPresented: $showingEditor) {
            HabitEditorView()
        }
        .sheet(item: $journalHabit) { habit in
            JournalEditorView(habit: habit, day: now)
        }
        .confirmationDialog(
            "Vous avez craqué ?",
            isPresented: Binding(
                get: { relapseHabit != nil },
                set: { if !$0 { relapseHabit = nil } }
            ),
            titleVisibility: .visible,
            presenting: relapseHabit
        ) { habit in
            Button("Oui, remettre le compteur à zéro", role: .destructive) {
                recordRelapse(habit)
            }
            Button("Non, fausse alerte", role: .cancel) {}
        } message: { habit in
            Text("Ce n'est pas grave : votre record de \(habit.quitBestDays(now: now)) j reste enregistré.")
        }
        .safeAreaInset(edge: .bottom) {
            if let next = chainSuggestion {
                chainBanner(next)
                    .padding(.horizontal, Design.horizontalPadding)
                    .padding(.bottom, Spacing.xs)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task {
            await syncHealth()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                now = .now
                Task { await syncHealth() }
            }
        }
        .alert("Une erreur est survenue", isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Réessayez dans un instant.")
        }
    }

    // MARK: - Sous-vues

    /// Carte d'en-tête : où en est la journée. C'est l'information la plus
    /// importante de l'écran, d'où le grand chiffre en police arrondie.
    private func summaryCard(due dueHabits: [Habit]) -> some View {
        let completedCount = dueHabits.filter { $0.isCompleted(on: now) }.count
        let remaining = dueHabits.count - completedCount
        let progress = dueHabits.isEmpty ? 0 : Double(completedCount) / Double(dueHabits.count)
        let isDayComplete = !dueHabits.isEmpty && remaining == 0
        let streak = currentStreak
        let status =
            dueHabits.isEmpty
            ? "Rien de prévu aujourd'hui"
            : isDayComplete
                ? "Journée accomplie"
                : "Encore \(remaining) habitude\(remaining > 1 ? "s" : "") à faire"

        return HStack(alignment: .center, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(AppFormatters.fullDate(now))
                    .font(.hfOverline)
                    .foregroundStyle(.secondary)

                if dueHabits.isEmpty {
                    Text("Repos")
                        .font(.hfDisplay)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
                        Text("\(completedCount)")
                            .font(.hfDisplay)
                            .contentTransition(.numericText())
                        Text("sur \(dueHabits.count)")
                            .font(.hfMetricSmall)
                            .foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                }

                HStack(spacing: Spacing.xs) {
                    if isDayComplete {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }
                    Text(status)
                        .font(.hfSupporting)
                        .foregroundStyle(.secondary)
                }

                if streak > 0 {
                    StreakPill(count: streak)
                        .padding(.top, Spacing.xxs)
                }
            }

            Spacer(minLength: 0)

            if !dueHabits.isEmpty {
                ProgressRing(progress: progress, size: 84, lineWidth: 9, caption: nil)
            }
        }
        .cardBackground(padding: Spacing.l)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            dueHabits.isEmpty
                ? "\(AppFormatters.fullDate(now)). \(status)."
                : "\(AppFormatters.fullDate(now)). \(completedCount) sur \(dueHabits.count) habitudes faites. \(status)."
                    + (streak > 0 ? " Série de \(streak) jours." : "")
        )
    }

    private func todaySection(due dueHabits: [Habit]) -> some View {
        let visibleDueHabits = visibleHabits(among: dueHabits)
        let groupsByMoment = visibleDueHabits.contains { $0.timeOfDay != .anytime }

        return VStack(alignment: .leading, spacing: Spacing.m) {
            if dueHabits.isEmpty {
                EmptyStateView(
                    symbol: "moon.stars",
                    title: "Journée de repos",
                    message: "Aucune habitude n'est prévue aujourd'hui. Profitez-en pour souffler."
                )
            } else {
                if showsCategoryFilter {
                    categoryFilter
                }

                if visibleDueHabits.isEmpty {
                    Text("Aucune habitude de cette catégorie aujourd'hui.")
                        .font(.hfSupporting)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardBackground()
                } else if groupsByMoment {
                    ForEach(momentGroups(of: visibleDueHabits)) { group in
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            GroupLabel(title: group.moment.title, symbol: group.moment.symbolName)
                            habitList(group.habits)
                        }
                    }
                } else {
                    habitList(visibleDueHabits)
                }

                Button {
                    showingEditor = true
                } label: {
                    Label("Nouvelle habitude", systemImage: "plus")
                }
                .buttonStyle(.secondary)
                .padding(.top, Spacing.xxs)
            }
        }
    }

    private func habitList(_ list: [Habit]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, habit in
                HabitRow(
                    habit: habit,
                    isCompleted: habit.isCompleted(on: now),
                    now: now,
                    onToggle: { toggle(habit) }
                )
                .contextMenu {
                    rowMenu(for: habit)
                }

                if index < list.count - 1 {
                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(height: 0.5)
                        .padding(.leading, 56)
                }
            }
        }
        .cardBackground(padding: Spacing.s)
    }

    @ViewBuilder
    private func rowMenu(for habit: Habit) -> some View {
        Button {
            AppRouter.shared.open(habit: habit)
        } label: {
            Label("Ouvrir", systemImage: "info.circle")
        }

        if habit.completionMode == .quantity || habit.completionMode == .workout,
            !habit.isTargetReached(on: now)
        {
            Button {
                completeAll(habit)
            } label: {
                Label(
                    habit.completionMode == .workout ? "Marquer comme faite" : "Atteindre l'objectif",
                    systemImage: "checkmark.circle"
                )
            }
        }

        if habit.completionCount(on: now) > 0 {
            Button {
                journalHabit = habit
            } label: {
                Label("Note du jour", systemImage: "square.and.pencil")
            }
        }
    }

    private var categoryFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                FilterChip(title: "Toutes", isSelected: selectedCategory == nil) {
                    preferences.dashboardCategory = nil
                }
                ForEach(usedCategories) { category in
                    FilterChip(
                        title: category.title,
                        symbol: category.symbolName,
                        isSelected: selectedCategory == category
                    ) {
                        preferences.dashboardCategory = selectedCategory == category ? nil : category
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    // MARK: - Actions

    /// Relit Santé pour les habitudes liées, sans bloquer l'affichage.
    private func syncHealth() async {
        let reached = await HealthSync.syncToday(habits: habits, context: context)
        if !reached.isEmpty {
            Haptics.success()
        }
        Motion.animate(Motion.quick) {
            now = .now
        }
    }

    private func completeAll(_ habit: Habit) {
        do {
            try HabitService(context: context).setCompleted(true, for: habit, on: now)
            Haptics.success()
            Motion.animate(Motion.quick) {
                now = .now
            }
            refreshNotifications(for: habit)
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            Haptics.warning()
        }
    }

    private func toggle(_ habit: Habit) {
        do {
            let service = HabitService(context: context)
            let completed: Bool
            if habit.completionMode == .quit, habit.isTargetReached(on: now) {
                relapseHabit = habit
                return
            } else if habit.completionMode == .limit {
                let within = try service.addLimitQuantity(habit.effectiveQuantityStep, for: habit, on: now)
                if within { Haptics.impact(.light) } else { Haptics.warning() }
                Motion.animate(Motion.quick) { now = .now }
                return
            } else if habit.completionMode == .workout, !habit.isTargetReached(on: now) {
                AppRouter.shared.startWorkout(habit)
                return
            } else if habit.completionMode == .quantity, !habit.isTargetReached(on: now) {
                completed = try service.addQuantity(habit.effectiveQuantityStep, for: habit, on: now)
            } else {
                completed = try service.toggleCompletion(for: habit, on: now)
            }
            if completed {
                Haptics.success()
                suggestNext(after: habit)
            } else {
                Haptics.impact(.light)
            }
            Motion.animate(Motion.quick) {
                now = .now
            }
            refreshNotifications(for: habit)
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            Haptics.warning()
        }
    }

    private func recordRelapse(_ habit: Habit) {
        do {
            try HabitService(context: context).recordRelapse(for: habit)
            Haptics.warning()
            Motion.animate(Motion.quick) {
                now = .now
            }
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }

    // MARK: - Enchaînements

    /// Propose l'habitude suivante de l'enchaînement si elle reste à faire.
    private func suggestNext(after habit: Habit) {
        guard let nextID = habit.nextHabitID,
            let next = dueHabits.first(where: { $0.id == nextID }),
            !next.isTargetReached(on: now)
        else { return }
        Motion.animate {
            chainSuggestion = next
        }
        Task {
            try? await Task.sleep(for: .seconds(8))
            if chainSuggestion?.id == next.id {
                Motion.animate { chainSuggestion = nil }
            }
        }
    }

    /// Bandeau flottant : l'habitude suivante de l'enchaînement.
    private func chainBanner(_ next: Habit) -> some View {
        HStack(spacing: Spacing.s) {
            HabitIcon(symbolName: next.symbolName, letter: next.displayLetter, color: Color(hex: next.colorHex), size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Ensuite")
                    .font(.hfOverline)
                    .foregroundStyle(.secondary)
                Text(next.name)
                    .font(.hfCardTitle)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.xs)
            Button(next.completionMode == .workout ? "Commencer" : "Valider") {
                Motion.animate { chainSuggestion = nil }
                toggle(next)
            }
            .buttonStyle(PrimaryButtonStyle.habit(next.colorHex, fullWidth: false, compact: true))
            Button {
                Motion.animate { chainSuggestion = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.hfLabel)
                    .foregroundStyle(.secondary)
                    .frame(width: Design.minTapSize, height: Design.minTapSize)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Ignorer")
        }
        .padding(.leading, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .floatingSurface()
    }

    private func refreshNotifications(for habit: Habit) {
        guard habit.reminderEnabled, !habit.isPaused else { return }
        Task { await NotificationService.shared.schedule(for: habit) }
    }
}

private struct MomentGroup: Identifiable {
    let moment: TimeOfDay
    let habits: [Habit]

    var id: String { moment.rawValue }
}
