import SwiftUI
import SwiftData

@main
struct HabitFlowApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var preferences = PreferencesStore()
    private let container = AppEnvironment.shared.container

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(preferences)
                .environment(\.locale, Locale(identifier: "fr_FR"))
                .preferredColorScheme(preferences.theme.colorScheme)
                .tint(preferences.accent.color)
                .accentColor(preferences.accent.color)
        }
        .modelContainer(container)
    }
}
