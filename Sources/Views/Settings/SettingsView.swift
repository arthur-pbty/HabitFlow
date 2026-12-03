import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UserNotifications
import UIKit

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.scenePhase) private var scenePhase

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var activeAlert: SettingsAlert?
    @State private var pendingDataAction: DataAction?
    @State private var exportDocument: BackupDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var pendingImport: HabitFlowBackup?
    @State private var showingRestoreConfirmation = false

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.4.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "5"
        return "\(version) (\(build))"
    }

    var body: some View {
        Form {
            appearanceSection
            notificationsSection
            motivationSection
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
        .fileExporter(
            isPresented: $isExporting,
            document: exportDocument,
            contentType: .json,
            defaultFilename: BackupService.suggestedFilename()
        ) { result in
            switch result {
            case .success:
                Haptics.success()
            case .failure(let error):
                activeAlert = .error(error.localizedDescription)
            }
        }
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [.json]
        ) { result in
            handleImport(result)
        }
        .confirmationDialog(
            "Restaurer cette sauvegarde ?",
            isPresented: $showingRestoreConfirmation,
            titleVisibility: .visible,
            presenting: pendingImport
        ) { backup in
            Button("Restaurer", role: .destructive) {
                restore(backup)
            }
            Button("Annuler", role: .cancel) {
                pendingImport = nil
            }
        } message: { backup in
            Text(
                "La sauvegarde du \(AppFormatters.fullDate(backup.exportedAt)) contient "
                    + "\(backup.habits.count) habitude\(backup.habits.count > 1 ? "s" : "") "
                    + "et leur historique. Les données actuelles seront remplacées."
            )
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
            case .restoreDone(let count):
                Alert(
                    title: Text("Sauvegarde restaurée"),
                    message: Text(
                        "\(count) habitude\(count > 1 ? "s" : "") et leur historique ont été restaurés. Les rappels et le widget ont été resynchronisés."
                    ),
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

    // MARK: - Motivation

    private var motivationSection: some View {
        Section {
            Stepper(value: freezesBinding, in: 0...StreakFreezePolicy.maxPerMonth) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Jokers de série", systemImage: "snowflake")
                    Text(
                        preferences.freezesPerMonth == 0
                            ? "Désactivés"
                            : "\(preferences.freezesPerMonth) par mois et par habitude"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            Toggle(isOn: weeklyReportBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Bilan hebdomadaire", systemImage: "doc.text.magnifyingglass")
                    Text("Chaque dimanche à 19 h")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                AppRouter.shared.showWeeklyReport()
            } label: {
                Label("Voir le bilan de la semaine", systemImage: "chart.bar.doc.horizontal")
            }

            NavigationLink {
                AchievementsView()
            } label: {
                Label("Badges", systemImage: "rosette")
            }
        } header: {
            Text("Motivation")
        } footer: {
            Text("Un joker couvre un jour manqué d'une habitude quotidienne ou à jours précis, depuis sa fiche. Le jour ne compte alors ni comme réussite ni comme échec.")
        }
    }

    private var freezesBinding: Binding<Int> {
        Binding {
            preferences.freezesPerMonth
        } set: { newValue in
            preferences.freezesPerMonth = min(max(newValue, 0), StreakFreezePolicy.maxPerMonth)
            Haptics.selection()
        }
    }

    private var weeklyReportBinding: Binding<Bool> {
        Binding {
            preferences.weeklyReportEnabled
        } set: { enabled in
            Task { await setWeeklyReport(enabled) }
        }
    }

    @MainActor
    private func setWeeklyReport(_ enabled: Bool) async {
        guard enabled else {
            preferences.weeklyReportEnabled = false
            await NotificationService.shared.scheduleWeeklyReport(enabled: false)
            Haptics.selection()
            return
        }

        var status = await NotificationService.shared.authorizationStatus()
        if status == .notDetermined {
            _ = await NotificationService.shared.requestAuthorization()
            preferences.notificationsExplained = true
            status = await NotificationService.shared.authorizationStatus()
            notificationStatus = status
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else {
            activeAlert = .notificationsDenied
            return
        }
        preferences.weeklyReportEnabled = true
        await NotificationService.shared.scheduleWeeklyReport(enabled: true)
        Haptics.success()
    }

    // MARK: - Données

    private var dataSection: some View {
        Section {
            Button {
                exportBackup()
            } label: {
                Label("Exporter une sauvegarde", systemImage: "square.and.arrow.up")
            }

            Button {
                isImporting = true
            } label: {
                Label("Restaurer une sauvegarde", systemImage: "square.and.arrow.down")
            }

            Button("Réinitialiser les habitudes", role: .destructive) {
                pendingDataAction = .reset
            }

            Button("Supprimer toutes les données", role: .destructive) {
                pendingDataAction = .deleteAll
            }
        } header: {
            Text("Sauvegarde et données")
        } footer: {
            Text("La sauvegarde est un fichier JSON local contenant vos habitudes, votre historique et vos préférences. Conservez-la avant de réinstaller l'application ou de renouveler sa signature. La réinitialisation efface les habitudes et l'historique ; la suppression totale efface également vos préférences et vos rappels.")
        }
    }

    private func exportBackup() {
        do {
            let backup = try BackupService.makeBackup(context: context, preferences: preferences)
            exportDocument = BackupDocument(data: try BackupService.encode(backup))
            isExporting = true
            Haptics.selection()
        } catch {
            Haptics.warning()
            activeAlert = .error(error.localizedDescription)
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let data = try Data(contentsOf: url)
                pendingImport = try BackupService.decode(data)
                showingRestoreConfirmation = true
            } catch {
                Haptics.warning()
                activeAlert = .error(error.localizedDescription)
            }
        case .failure(let error):
            let cancelled = (error as? CocoaError)?.code == .userCancelled
            if !cancelled {
                Haptics.warning()
                activeAlert = .error(error.localizedDescription)
            }
        }
    }

    private func restore(_ backup: HabitFlowBackup) {
        Task { @MainActor in
            await NotificationService.shared.cancelAll()
            do {
                let restored = try BackupService.restore(backup, context: context)
                preferences.theme = ThemePreference(rawValue: backup.preferences.theme) ?? .system
                preferences.notificationsExplained = backup.preferences.notificationsExplained

                for habit in restored where habit.reminderEnabled && !habit.isPaused {
                    await NotificationService.shared.schedule(for: habit)
                }
                WidgetUpdater.refresh(context: context)
                LiveActivityManager.shared.endAll()

                pendingImport = nil
                Haptics.success()
                activeAlert = .restoreDone(restored.count)
            } catch {
                pendingImport = nil
                Haptics.warning()
                activeAlert = .error(error.localizedDescription)
            }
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
                await NotificationService.shared.scheduleWeeklyReport(enabled: false)
                AchievementCenter.shared.reset()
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
    case restoreDone(Int)
    case error(String)

    var id: String {
        switch self {
        case .notificationPrimer: "notificationPrimer"
        case .notificationsDenied: "notificationsDenied"
        case .resetDone: "resetDone"
        case .deleteAllDone: "deleteAllDone"
        case .restoreDone: "restoreDone"
        case .error: "error"
        }
    }
}
