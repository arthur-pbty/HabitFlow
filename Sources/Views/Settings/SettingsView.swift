import SwiftUI
import SwiftData
import UserNotifications
import UIKit

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.scenePhase) private var scenePhase

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var activeAlert: SettingsAlert?
    @State private var pendingDataAction: DataAction?

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        Form {
            appearanceSection
            notificationsSection
            dataSection
            aboutSection
        }
        .scrollContentBackground(.hidden)
        .background(Design.background)
        .navigationTitle("Réglages")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await refreshNotificationStatus()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await refreshNotificationStatus() }
            }
        }
        .confirmationDialog(
            pendingDataAction?.title ?? "Confirmer",
            isPresented: Binding {
                pendingDataAction != nil
            } set: { isPresented in
                if !isPresented { pendingDataAction = nil }
            },
            titleVisibility: .visible,
            presenting: pendingDataAction
        ) { action in
            switch action {
            case .reset:
                Button("Réinitialiser", role: .destructive) {
                    pendingDataAction = nil
                    resetHabits()
                }
            case .deleteAll:
                Button("Tout supprimer", role: .destructive) {
                    pendingDataAction = nil
                    deleteEverything()
                }
            }
            Button("Annuler", role: .cancel) {
                pendingDataAction = nil
            }
        } message: { action in
            Text(action.message)
        }
        .alert(item: $activeAlert) { alert in
            switch alert {
            case .notificationPrimer:
                Alert(
                    title: Text("Activer les notifications ?"),
                    message: Text("HabitFlow utilise des rappels locaux pour vous aider à tenir vos habitudes. Aucune donnée n'est envoyée sur Internet. Vous pouvez choisir l'heure de chaque rappel dans la fiche d'une habitude."),
                    primaryButton: .default(Text("Continuer")) {
                        requestNotifications()
                    },
                    secondaryButton: .cancel(Text("Pas maintenant"))
                )
            case .notificationsDenied:
                Alert(
                    title: Text("Notifications bloquées"),
                    message: Text("Autorisez les notifications pour HabitFlow dans les réglages de l'iPhone, puis revenez dans l'application."),
                    primaryButton: .default(Text("Ouvrir les réglages")) {
                        openSystemSettings()
                    },
                    secondaryButton: .cancel(Text("Plus tard"))
                )
            case .resetDone:
                Alert(
                    title: Text("Habitudes réinitialisées"),
                    message: Text("Toutes les habitudes et leur historique ont été supprimés."),
                    dismissButton: .default(Text("OK"))
                )
            case .deleteAllDone:
                Alert(
                    title: Text("Données supprimées"),
                    message: Text("Toutes les données de HabitFlow ont été effacées de cet iPhone."),
                    dismissButton: .default(Text("OK"))
                )
            case .error(let message):
                Alert(
                    title: Text("Action impossible"),
                    message: Text(message),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
    }

    // MARK: - Apparence

    private var appearanceSection: some View {
        Section {
            Picker("Thème", selection: themeBinding) {
                ForEach(ThemePreference.allCases) { theme in
                    Text(theme.title).tag(theme)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Apparence")
        } footer: {
            Text("Le mode Système suit automatiquement le réglage clair ou sombre de l'iPhone.")
        }
    }

    private var themeBinding: Binding<ThemePreference> {
        Binding {
            preferences.theme
        } set: { newValue in
            preferences.theme = newValue
            Haptics.selection()
        }
    }

    // MARK: - Notifications

    private var notificationsSection: some View {
        Section {
            HStack {
                Label("Notifications", systemImage: "bell")
                Spacer()
                Text(statusTitle)
                    .font(.subheadline)
                    .foregroundStyle(statusColor)
            }

            switch notificationStatus {
            case .notDetermined:
                Button("Activer les notifications") {
                    activeAlert = .notificationPrimer
                }
            case .denied:
                Button("Ouvrir les réglages iOS") {
                    openSystemSettings()
                }
            default:
                EmptyView()
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("Les rappels se configurent habitude par habitude, avec un choix de l'heure. Aucune autorisation n'est demandée au premier lancement.")
        }
    }

    private var statusTitle: String {
        switch notificationStatus {
        case .authorized: "Autorisées"
        case .denied: "Désactivées"
        case .provisional: "Provisoires"
        case .ephemeral: "Temporaires"
        case .notDetermined: "Non demandées"
        @unknown default: "Inconnues"
        }
    }

    private var statusColor: Color {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: .green
        case .denied: .red
        case .notDetermined: .secondary
        @unknown default: .secondary
        }
    }

    @MainActor
    private func refreshNotificationStatus() async {
        notificationStatus = await NotificationService.shared.authorizationStatus()
    }

    private func requestNotifications() {
        Task {
            let granted = await NotificationService.shared.requestAuthorization()
            preferences.notificationsExplained = true
            await refreshNotificationStatus()
            if granted {
                Haptics.success()
            } else {
                activeAlert = .notificationsDenied
            }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Données

    private var dataSection: some View {
        Section {
            Button("Réinitialiser les habitudes", role: .destructive) {
                pendingDataAction = .reset
            }

            Button("Supprimer toutes les données", role: .destructive) {
                pendingDataAction = .deleteAll
            }
        } header: {
            Text("Données")
        } footer: {
            Text("La réinitialisation efface les habitudes et l'historique. La suppression totale efface également vos préférences et vos rappels.")
        }
    }

    private func resetHabits() {
        Task {
            await NotificationService.shared.cancelAll()
            do {
                try HabitService(context: context).deleteAllHabits()
                Haptics.success()
                activeAlert = .resetDone
            } catch {
                Haptics.warning()
                activeAlert = .error(error.localizedDescription)
            }
        }
    }

    private func deleteEverything() {
        Task {
            await NotificationService.shared.cancelAll()
            do {
                try HabitService(context: context).deleteAllHabits()
                preferences.resetToDefaults()
                Haptics.success()
                activeAlert = .deleteAllDone
            } catch {
                Haptics.warning()
                activeAlert = .error(error.localizedDescription)
            }
        }
    }

    // MARK: - À propos

    private var aboutSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 38, height: 38)
                    .background(
                        Color.accentColor.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("HabitFlow")
                        .font(.headline)
                    Text("Suivi d'habitudes, hors ligne")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)

            LabeledContent("Version", value: appVersion)
            LabeledContent("Langue", value: "Français")
            LabeledContent("Confidentialité", value: "Locale")
        } header: {
            Text("À propos")
        } footer: {
            Text("Toutes vos données restent sur cet iPhone. HabitFlow ne crée aucun compte, n'utilise aucun serveur et ne nécessite aucune connexion Internet.")
        }
    }
}

private enum DataAction: Identifiable {
    case reset
    case deleteAll

    var id: String {
        switch self {
        case .reset: "reset"
        case .deleteAll: "deleteAll"
        }
    }

    var title: String {
        switch self {
        case .reset: "Réinitialiser les habitudes ?"
        case .deleteAll: "Supprimer toutes les données ?"
        }
    }

    var message: String {
        switch self {
        case .reset:
            "Toutes les habitudes et leur historique seront supprimés. Le thème et les préférences sont conservés. Cette action est irréversible."
        case .deleteAll:
            "Habitudes, historique, rappels et préférences seront définitivement supprimés de cet iPhone. Cette action est irréversible."
        }
    }
}

private enum SettingsAlert: Identifiable {
    case notificationPrimer
    case notificationsDenied
    case resetDone
    case deleteAllDone
    case error(String)

    var id: String {
        switch self {
        case .notificationPrimer: "notificationPrimer"
        case .notificationsDenied: "notificationsDenied"
        case .resetDone: "resetDone"
        case .deleteAllDone: "deleteAllDone"
        case .error: "error"
        }
    }
}
