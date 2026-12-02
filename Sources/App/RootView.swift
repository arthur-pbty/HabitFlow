import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case today
    case habits
    case statistics
    case calendar
    case settings
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .today

    var body: some View {
        TabView(selection: $selectedTab) {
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

            NavigationStack {
                CalendarView()
            }
            .tabItem {
                Label("Calendrier", systemImage: "calendar")
            }
            .tag(AppTab.calendar)

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Réglages", systemImage: "gearshape")
            }
            .tag(AppTab.settings)
        }
        .tint(.accentColor)
        .task {
            await reconcileNotifications()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await reconcileNotifications() }
        }
    }

    /// Synchronise les rappels avec les habitudes, sans jamais demander
    /// d'autorisation depuis cet appel.
    @MainActor
    private func reconcileNotifications() async {
        do {
            let habits = try context.fetch(FetchDescriptor<Habit>())
            await NotificationService.shared.reconcile(habits: habits)
        } catch {
            // Le tableau de bord reste utilisable même si les rappels ne
            // peuvent pas être synchronisés.
        }
    }
}
