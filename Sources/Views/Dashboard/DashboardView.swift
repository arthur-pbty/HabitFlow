import SwiftUI
import SwiftData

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

    private var activeHabits: [Habit] {
        habits.filter { !$0.isPaused }
    }

    private var dueHabits: [Habit] {
        activeHabits.filter { $0.isDue(on: now, now: now) }
    }

    private var completedCount: Int {
        dueHabits.filter { $0.isCompleted(on: now) }.count
    }

    private var progress: Double {
        guard !dueHabits.isEmpty else { return 0 }
        return Double(completedCount) / Double(dueHabits.count)
    }

    private var aggregate: AggregateStatistics {
        StatisticsCalculator().aggregate(activeHabits.map(\.snapshot), now: now)
    }

    private var isDayComplete: Bool {
        !dueHabits.isEmpty && completedCount == dueHabits.count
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
    private var visibleDueHabits: [Habit] {
        guard let selectedCategory else { return dueHabits }
        return dueHabits.filter { $0.category == selectedCategory }
    }

    /// Groupes par moment de la journée, le moment en cours d'abord.
    private var momentGroups: [MomentGroup] {
        let hour = Calendar.habitFlow.component(.hour, from: now)
        return TimeOfDay.displayOrder(currentHour: hour).compactMap { moment in
            let habits = visibleDueHabits.filter { $0.timeOfDay == moment }
            return habits.isEmpty ? nil : MomentGroup(moment: moment, habits: habits)
        }
    }

    private var groupsByMoment: Bool {
        visibleDueHabits.contains { $0.timeOfDay != .anytime }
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
                    summaryBar
                    todaySection
                }
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Aujourd'hui")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Réglages")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingEditor = true
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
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

    /// Une seule ligne : date, avancement du jour et série.
    private var summaryBar: some View {
        HStack(spacing: 14) {
            ProgressRing(progress: progress, size: 40, lineWidth: 5)

            VStack(alignment: .leading, spacing: 1) {
                Text(
                    dueHabits.isEmpty
                        ? "Repos aujourd'hui"
                        : (isDayComplete ? "Tout est fait" : "\(completedCount) sur \(dueHabits.count)")
                )
                .font(.headline)
                .monospacedDigit()
                .contentTransition(.numericText())
                Text(AppFormatters.fullDate(now))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if aggregate.currentStreak > 0 {
                Label("\(aggregate.currentStreak)", systemImage: "flame.fill")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Série de \(aggregate.currentStreak) jours")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if dueHabits.isEmpty {
                EmptyStateView(
                    symbol: "moon.stars",
                    title: "Journée de repos",
                    message: "Rien de prévu aujourd'hui."
                )
            } else {
                if showsCategoryFilter {
                    categoryFilter
                }

                if visibleDueHabits.isEmpty {
                    Text("Aucune habitude de cette catégorie aujourd'hui.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardBackground()
                } else if groupsByMoment {
                    ForEach(momentGroups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Label(group.moment.title, systemImage: group.moment.symbolName)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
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
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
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
                    Divider()
                        .padding(.leading, 56)
                }
            }
        }
        .cardBackground(padding: 12)
    }

    @ViewBuilder
    private func rowMenu(for habit: Habit) -> some View {
        Button {
            AppRouter.shared.open(habit: habit)
        } label: {
            Label("Ouvrir", systemImage: "info.circle")
        }

        if habit.completionMode == .quantity || habit.completionMode == .workout,
           !habit.isTargetReached(on: now) {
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
            HStack(spacing: 8) {
                filterChip(title: "Toutes", symbol: "square.grid.2x2", isSelected: selectedCategory == nil) {
                    preferences.dashboardCategory = nil
                }
                ForEach(usedCategories) { category in
                    filterChip(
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
    }

    private func filterChip(
        title: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { action() }
            Haptics.selection()
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor : Color(uiColor: .tertiarySystemFill))
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Actions

    /// Relit Santé pour les habitudes liées, sans bloquer l'affichage.
    private func syncHealth() async {
        let reached = await HealthSync.syncToday(habits: habits, context: context)
        if !reached.isEmpty {
            Haptics.success()
        }
        withAnimation(.snappy(duration: 0.25)) {
            now = .now
        }
    }

    private func completeAll(_ habit: Habit) {
        do {
            try HabitService(context: context).setCompleted(true, for: habit, on: now)
            Haptics.success()
            withAnimation(.snappy(duration: 0.25)) {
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
            if habit.completionMode == .workout, !habit.isTargetReached(on: now) {
                AppRouter.shared.startWorkout(habit)
                return
            } else if habit.completionMode == .quantity, !habit.isTargetReached(on: now) {
                completed = try service.addQuantity(habit.effectiveQuantityStep, for: habit, on: now)
            } else {
                completed = try service.toggleCompletion(for: habit, on: now)
            }
            if completed {
                Haptics.success()
            } else {
                Haptics.impact(.light)
            }
            withAnimation(.snappy(duration: 0.25)) {
                now = .now
            }
            refreshNotifications(for: habit)
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            Haptics.warning()
        }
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
