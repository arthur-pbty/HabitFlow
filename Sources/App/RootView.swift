import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PreferencesStore.self) private var preferences
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @Bindable private var router = AppRouter.shared
    @Bindable private var achievements = AchievementCenter.shared

    /// Déclenche le rafraîchissement du widget et des Live Activities à chaque
    /// modification pertinente, y compris depuis une action de notification.
    private var refreshToken: String {
        habits
            .map {
                "\($0.id.uuidString):\($0.updatedAt.timeIntervalSince1970):"
                    + "\($0.timerRunningSince?.timeIntervalSince1970 ?? 0):\($0.isPaused)"
            }
            .joined(separator: "|")
    }

    var body: some View {
        TabView(selection: $router.selectedTab) {
            NavigationStack {
                DashboardView()
            }
            .tabItem {
                Label("Aujourd'hui", systemImage: "checkmark.circle")
            }
            .tag(AppTab.today)

            NavigationStack {
                HabitsView()
            }
            .tabItem {
                Label("Habitudes", systemImage: "list.bullet")
            }
            .tag(AppTab.habits)

            NavigationStack {
                StatisticsView()
            }
            .tabItem {
                Label("Progrès", systemImage: "chart.bar.fill")
            }
            .tag(AppTab.statistics)

        }
        .tint(preferences.accent.color)
        .task {
            WidgetActionPerformer.drainPending()
            syncQuitHabits()
            syncSharedState()
            AutoBackupService.runIfDue(context: context, preferences: preferences)
            await reconcileNotifications()
        }
        .onChange(of: refreshToken) { _, _ in
            syncSharedState()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            WidgetActionPerformer.drainPending()
            syncQuitHabits()
            syncSharedState()
            AutoBackupService.runIfDue(context: context, preferences: preferences)
            Task { await reconcileNotifications() }
        }
        .onOpenURL { url in
            router.handle(url: url)
        }
        .sheet(item: $router.pendingHabit) { habit in
            NavigationStack {
                HabitDetailView(habit: habit)
            }
        }
        .fullScreenCover(item: $router.pendingTimerHabit) { habit in
            TimerFocusView(habit: habit)
        }
        .fullScreenCover(item: $router.pendingWorkoutHabit) { habit in
            WorkoutSessionView(habit: habit)
        }
        .sheet(isPresented: $router.isShowingWeeklyReport) {
            WeeklyReportView()
        }
        .sheet(item: $achievements.celebrating, onDismiss: {
            achievements.dismissCurrent()
        }) { achievement in
            AchievementUnlockedView(achievement: achievement)
        }
    }

    /// Aligne l'instantané du widget et les Live Activities sur les données.
    @MainActor
    /// Valide les journées sans rechute des habitudes « à arrêter ».
    private func syncQuitHabits() {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        guard habits.contains(where: { $0.completionMode == .quit || $0.completionMode == .limit }) else { return }
        try? HabitService(context: context).syncQuitHabits(habits)
    }

    private func syncSharedState() {
        WidgetUpdater.refresh(habits: habits)
        LiveActivityManager.shared.syncAll(habits: habits)
        AchievementCenter.shared.evaluate(habits: habits)
        let current = habits
        let streakAlert = preferences.streakAlertEnabled
        Task {
            await NotificationService.shared.scheduleStreakRisk(habits: current, enabled: streakAlert)
        }
    }

    /// Synchronise les rappels avec les habitudes, sans jamais demander
    /// d'autorisation depuis cet appel.
    @MainActor
    private func reconcileNotifications() async {
        do {
            let habits = try context.fetch(FetchDescriptor<Habit>())
            await NotificationService.shared.reconcile(habits: habits)
            await NotificationService.shared.scheduleWeeklyReport(
                enabled: preferences.weeklyReportEnabled
            )
        } catch {
            // Le tableau de bord reste utilisable même si les rappels ne
            // peuvent pas être synchronisés.
        }
    }
}
