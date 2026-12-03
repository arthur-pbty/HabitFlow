import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PreferencesStore.self) private var preferences
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @Bindable private var router = AppRouter.shared
    @Bindable private var achievements = AchievementCenter.shared

    /// Stockage de secours : aucun effet de bord ne doit écraser les
    /// données réelles (widget, rappels, sauvegardes) par un état vide.
    private var isUsingFallbackStore: Bool {
        AppEnvironment.shared.isUsingFallbackStore
    }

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
        .safeAreaInset(edge: .top) {
            if isUsingFallbackStore {
                FallbackStoreBanner()
            }
        }
        .task {
            await refreshOnForeground()
        }
        .onChange(of: refreshToken) { _, _ in
            syncSharedState()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await refreshOnForeground() }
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
        .sheet(
            item: $achievements.celebrating,
            onDismiss: {
                achievements.dismissCurrent()
            }
        ) { achievement in
            AchievementUnlockedView(achievement: achievement)
        }
    }

    /// Au lancement et à chaque retour au premier plan : rejoue les actions
    /// du widget, valide les journées automatiques, puis aligne widget,
    /// rappels et sauvegarde sur les données.
    private func refreshOnForeground() async {
        guard !isUsingFallbackStore else { return }
        WidgetActionPerformer.drainPending()
        syncAutoValidatedHabits()
        syncSharedState()
        AutoBackupService.runIfDue(context: context, preferences: preferences)
        await reconcileNotifications()
    }

    /// Valide les journées sans rechute (« à arrêter ») et sous la limite
    /// (« limite »), qui comptent sans action de l'utilisateur.
    private func syncAutoValidatedHabits() {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        guard habits.contains(where: { $0.completionMode.isAutoValidated }) else { return }
        try? HabitService(context: context).syncAutoValidatedHabits(habits)
    }

    /// Aligne l'instantané du widget, les Live Activities, les badges et
    /// l'alerte « série en danger » sur les données.
    private func syncSharedState() {
        guard !isUsingFallbackStore else { return }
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

/// Avertit que la base n'a pas pu être ouverte : l'app affiche un stockage
/// vide et temporaire, rien n'est écrit ni synchronisé.
private struct FallbackStoreBanner: View {
    var body: some View {
        Label {
            Text(
                "Vos données n'ont pas pu être ouvertes. Rien de ce que vous faites maintenant ne sera conservé. Fermez complètement l'app puis rouvrez-la. Ne la supprimez pas : vos données d'origine sont toujours sur l'appareil."
            )
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial)
        .accessibilityElement(children: .combine)
    }
}
