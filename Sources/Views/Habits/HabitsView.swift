import SwiftData
import SwiftUI

struct HabitsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @State private var activeSheet: HabitSheet?
    @State private var pendingDeletion: Habit?
    @State private var showingDeleteConfirmation = false
    @State private var errorMessage: String?
    @State private var showingError = false

    private var activeHabits: [Habit] { habits.filter { !$0.isPaused } }
    private var pausedHabits: [Habit] { habits.filter(\.isPaused) }

    var body: some View {
        List {
            if habits.isEmpty {
                Section {
                    EmptyStateView(
                        symbol: "list.bullet.rectangle",
                        title: "Aucune habitude",
                        message: "Créez une habitude quotidienne, des jours précis ou un objectif hebdomadaire.",
                        actionTitle: "Créer une habitude"
                    ) {
                        activeSheet = .create
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            } else {
                if !activeHabits.isEmpty {
                    Section {
                        ForEach(activeHabits) { habit in
                            habitLink(habit)
                        }
                        .onMove(perform: moveActive)
                    } header: {
                        Text("Actives · \(activeHabits.count)")
                    }
                }

                if !pausedHabits.isEmpty {
                    Section("En pause · \(pausedHabits.count)") {
                        ForEach(pausedHabits) { habit in
                            habitLink(habit)
                        }
                    }
                }

                Section {
                    Button {
                        activeSheet = .create
                    } label: {
                        Label("Nouvelle habitude", systemImage: "plus.circle.fill")
                            .font(.hfRowTitle)
                    }
                    .themedRow()
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedList()
        .navigationTitle("Habitudes")
        .toolbar {
            if activeHabits.count > 1 {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    activeSheet = .create
                } label: {
                    ToolbarIcon(systemName: "plus")
                }
                .accessibilityLabel("Nouvelle habitude")
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .create:
                HabitEditorView()
            case .edit(let habit):
                HabitEditorView(habit: habit)
            }
        }
        .confirmationDialog(
            "Supprimer cette habitude ?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { habit in
            Button("Supprimer « \(habit.name) »", role: .destructive) {
                delete(habit)
            }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("Son historique de validations sera définitivement supprimé. Cette action est irréversible.")
        }
        .alert("Une erreur est survenue", isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Réessayez dans un instant.")
        }
    }

    private func habitLink(_ habit: Habit) -> some View {
        NavigationLink {
            HabitDetailView(habit: habit)
        } label: {
            HabitListRow(habit: habit, now: .now)
        }
        .themedRow()
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                togglePause(habit)
            } label: {
                Label(habit.isPaused ? "Réactiver" : "Pause", systemImage: habit.isPaused ? "play.fill" : "pause.fill")
            }
            .tint(habit.isPaused ? Palette.success : Palette.warning)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                pendingDeletion = habit
                showingDeleteConfirmation = true
            } label: {
                Label("Supprimer", systemImage: "trash")
            }
        }
        .contextMenu {
            Button {
                activeSheet = .edit(habit)
            } label: {
                Label("Modifier", systemImage: "pencil")
            }
            Button {
                togglePause(habit)
            } label: {
                Label(habit.isPaused ? "Réactiver" : "Mettre en pause", systemImage: habit.isPaused ? "play.fill" : "pause.fill")
            }
            Divider()
            Button(role: .destructive) {
                pendingDeletion = habit
                showingDeleteConfirmation = true
            } label: {
                Label("Supprimer", systemImage: "trash")
            }
        }
    }

    // MARK: - Actions

    private func togglePause(_ habit: Habit) {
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
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            Haptics.warning()
        }
    }

    /// Réordonne les habitudes actives ; celles en pause gardent leur rang
    /// relatif, placées après.
    private func moveActive(from source: IndexSet, to destination: Int) {
        var reordered = activeHabits
        reordered.move(fromOffsets: source, toOffset: destination)
        do {
            try HabitService(context: context).reorder(reordered + pausedHabits)
            Haptics.selection()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            Haptics.warning()
        }
    }

    private func delete(_ habit: Habit) {
        do {
            NotificationService.shared.cancel(for: habit.id)
            try HabitService(context: context).delete(habit)
            pendingDeletion = nil
            Haptics.success()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            Haptics.warning()
        }
    }
}

private struct HabitListRow: View {
    let habit: Habit
    let now: Date

    private var tint: Color { Color(hex: habit.colorHex) }

    var body: some View {
        HStack(spacing: Spacing.s) {
            HabitIcon(
                symbolName: habit.symbolName,
                letter: habit.displayLetter,
                color: tint,
                size: 40
            )
            .saturation(habit.isPaused ? 0 : 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.hfRowTitle)
                    .foregroundStyle(habit.isPaused ? .secondary : .primary)
                    .lineLimit(2)

                HStack(spacing: Spacing.xxs) {
                    Text(habit.scheduleDescription)
                    if let window = habit.activeTimeWindow {
                        Text("·")
                        Text(window.label)
                    }
                    if habit.completionMode == .timer {
                        Text("·")
                        Image(systemName: "stopwatch")
                            .font(.hfFootnote)
                        Text(AppFormatters.compactDuration(seconds: habit.effectiveTimerGoalSeconds))
                    }
                    if habit.completionMode == .quantity {
                        Text("·")
                        Text("\(habit.dailyQuantityGoal) \(habit.displayQuantityUnit)")
                            .lineLimit(1)
                        if habit.healthMetric != .none {
                            Image(systemName: "heart.fill")
                                .font(.hfFootnote)
                                .foregroundStyle(Palette.danger)
                                .accessibilityLabel("Lié à Santé")
                        }
                    }
                    if habit.completionMode == .workout {
                        Text("·")
                        if habit.workoutRoutines.count > 1 {
                            Text("\(habit.workoutRoutines.count) séances en rotation")
                        } else {
                            Text("\(habit.allWorkoutExercises.count) exercice\(habit.allWorkoutExercises.count > 1 ? "s" : "")")
                        }
                    }
                }
                .font(.hfCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: Spacing.xs)

            if habit.isPaused {
                Pill(text: "En pause", symbol: "pause.fill", tint: Palette.warning)
            } else if habit.frequency.usesPeriodTarget {
                Pill(text: "\(habit.periodCompletionCount(containing: now))/\(habit.effectivePeriodTarget)")
            } else if habit.clampedDailyTarget > 1 {
                Pill(text: "\(habit.completionCount(on: now))/\(habit.clampedDailyTarget)")
            }
        }
        .padding(.vertical, Spacing.xxs)
    }
}

private enum HabitSheet: Identifiable {
    case create
    case edit(Habit)

    var id: String {
        switch self {
        case .create: "create"
        case .edit(let habit): habit.id.uuidString
        }
    }
}
