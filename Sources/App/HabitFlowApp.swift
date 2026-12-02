import SwiftUI
import SwiftData

@main
struct HabitFlowApp: App {
    @State private var preferences = PreferencesStore()
    private let container = ModelContainerFactory.makeWithFallback()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(preferences)
                .environment(\.locale, Locale(identifier: "fr_FR"))
                .preferredColorScheme(preferences.theme.colorScheme)
                .tint(.accentColor)
        }
        .modelContainer(container)
    }
}
