import SwiftUI
import SwiftData

struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @State private var showingEditor = false
    @State private var now = Date.now
    @State private var errorMessage: String?
    @State private var showingError = false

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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                header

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
                    if !dueHabits.isEmpty {
                        progressCard
                    }

                    if aggregate.currentStreak > 0 {
                        streakCard
                    }

                    todaySection
                }
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Aujourd'hui")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                now = .now
            }
        }
        .alert("Une erreur est survenue", isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Réessayez dans un instant.")
        }
    }

    // MARK: - Sous-vues

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(AppFormatters.fullDate(now).uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.7)
                .foregroundStyle(.secondary)

            Text(AppFormatters.greeting(now: now))
                .font(.largeTitle.weight(.bold))

            Text(headerSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var headerSubtitle: String {
        if activeHabits.isEmpty {
            return "Un rythme simple, tenu dans le temps."
        }
        if dueHabits.isEmpty {
            let count = activeHabits.count
            return "\(count) habitude\(count > 1 ? "s" : "") active\(count > 1 ? "s" : "") · repos aujourd'hui"
        }
        let count = dueHabits.count
        return "\(count) habitude\(count > 1 ? "s" : "") prévue\(count > 1 ? "s" : "") aujourd'hui"
    }

    private var progressCard: some View {
        HStack(spacing: 18) {
            ProgressRing(progress: progress)

            VStack(alignment: .leading, spacing: 6) {
                Text(isDayComplete ? "Journée complète" : "Progression du jour")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(isDayComplete ? Color.accentColor : .secondary)

                Text("\(completedCount) sur \(dueHabits.count)")
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text(progressDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 5) {
                    Image(systemName: "circle.hexagongrid.fill")
                        .font(.caption2)
                    Text("\(activeHabits.count) active\(activeHabits.count > 1 ? "s" : "")")
                        .font(.caption2)
                }
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .cardBackground()
        .accessibilityElement(children: .combine)
    }

    private var progressDetail: String {
        if isDayComplete {
            return "Tout est fait. Belle régularité."
        }
        let remaining = dueHabits.count - completedCount
        return remaining == 1 ? "Encore une habitude aujourd'hui." : "Encore \(remaining) habitudes aujourd'hui."
    }

    private var streakCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.title3)
                .foregroundStyle(.orange)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text("Série en cours")
                    .font(.subheadline.weight(.semibold))
                Text("\(aggregate.currentStreak) jour\(aggregate.currentStreak > 1 ? "s" : "") consécutif\(aggregate.currentStreak > 1 ? "s" : "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text("Record")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\(aggregate.bestStreak) j")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .cardBackground(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Aujourd'hui",
                detail: dueHabits.isEmpty ? nil : "\(completedCount)/\(dueHabits.count)"
            )

            if dueHabits.isEmpty {
                EmptyStateView(
                    symbol: "moon.stars",
                    title: "Journée de repos",
                    message: "Aucune habitude n'est prévue aujourd'hui. Vous pouvez en ajouter une ou profiter de cette pause.",
                    actionTitle: "Nouvelle habitude"
                ) {
                    showingEditor = true
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(dueHabits.enumerated()), id: \.element.id) { index, habit in
                        HabitRow(
                            habit: habit,
                            isCompleted: habit.isCompleted(on: now),
                            now: now,
                            onToggle: { toggle(habit) }
                        )

                        if index < dueHabits.count - 1 {
                            Divider()
                                .padding(.leading, 56)
                        }
                    }
                }
                .cardBackground(padding: 12)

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

    // MARK: - Actions

    private func toggle(_ habit: Habit) {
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
