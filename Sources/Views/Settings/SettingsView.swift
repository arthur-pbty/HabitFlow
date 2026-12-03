import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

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
    @State private var autoBackupEnabled = AutoBackupService.isEnabled
    @State private var autoBackupFolder = AutoBackupService.externalFolderName
    @State private var lastAutoBackup = AutoBackupService.lastBackup
    @State private var autoBackupFailure = AutoBackupService.lastFailure
    @State private var isPickingBackupFolder = false
    @State private var showingVacation = false
    @State private var vacationReturn = Calendar.habitFlow.date(byAdding: .day, value: 7, to: .now) ?? .now
    @State private var currentIcon = AppIconChoice(iconName: UIApplication.shared.alternateIconName)
    @Query private var allHabits: [Habit]

    var body: some View {
        Form {
            appearanceSection
            notificationsSection
            motivationSection
            vacationSection
            autoBackupSection
            dataSection
            aboutSection
        }
        .themedList()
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
                    message: Text(
                        "HabitFlow utilise des rappels locaux pour vous aider à tenir vos habitudes. Aucune donnée n'est envoyée sur Internet. Vous pouvez choisir l'heure de chaque rappel dans la fiche d'une habitude."
                    ),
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

            HStack(spacing: Spacing.xxs) {
                Text("Couleur")
                Spacer(minLength: Spacing.xs)
                ForEach(AccentTheme.allCases) { accent in
                    Button {
                        preferences.accent = accent
                        Haptics.selection()
                    } label: {
                        Circle()
                            .fill(accent.color)
                            .frame(width: 28, height: 28)
                            .overlay {
                                if preferences.accent == accent {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Palette.onAccent)
                                }
                            }
                            .frame(width: 36, height: Design.minTapSize)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(accent.title)
                    .accessibilityAddTraits(preferences.accent == accent ? .isSelected : [])
                }
            }

            if UIApplication.shared.supportsAlternateIcons {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(AppIconChoice.allCases) { choice in
                            Button {
                                setIcon(choice)
                            } label: {
                                VStack(spacing: 4) {
                                    Image(choice.previewImageName)
                                        .resizable()
                                        .frame(width: 56, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                .strokeBorder(Palette.hairline, lineWidth: 0.5)
                                        }
                                        .padding(3)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .strokeBorder(currentIcon == choice ? Color.accentColor : .clear, lineWidth: 2.5)
                                        }
                                    Text(choice.title)
                                        .font(.hfFootnote)
                                        .foregroundStyle(currentIcon == choice ? .primary : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Icône \(choice.title)")
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Text("Apparence")
        } footer: {
            Text("Le mode Système suit automatiquement le réglage clair ou sombre de l'iPhone.")
        }
    }

    private func setIcon(_ choice: AppIconChoice) {
        guard choice != currentIcon else { return }
        Haptics.selection()
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(choice.iconName)
                currentIcon = choice
            } catch {
                activeAlert = .error(error.localizedDescription)
            }
        }
    }

    // MARK: - Vacances

    private var habitsOnVacation: Int {
        allHabits.filter { !$0.isPaused && $0.isOnVacation(on: .now) }.count
    }

    private var vacationSection: some View {
        Section {
            if habitsOnVacation > 0 {
                Button("Revenir de vacances maintenant") {
                    do {
                        try HabitService(context: context).endVacation(for: allHabits)
                        WidgetUpdater.refresh(context: context)
                        Haptics.success()
                    } catch {
                        activeAlert = .error(error.localizedDescription)
                    }
                }
            } else {
                Button("Partir en vacances…") {
                    showingVacation = true
                }
                .sheet(isPresented: $showingVacation) {
                    NavigationStack {
                        Form {
                            DatePicker(
                                "Retour le",
                                selection: $vacationReturn,
                                in: Date.now...,
                                displayedComponents: .date
                            )
                            .datePickerStyle(.graphical)
                        }
                        .themedList()
                        .navigationTitle("Vacances")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Annuler") { showingVacation = false }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Valider") {
                                    startVacation()
                                }
                                .fontWeight(.semibold)
                            }
                        }
                    }
                    .presentationDetents([.large])
                }
            }
        } header: {
            Text("Vacances")
        } footer: {
            Text(
                habitsOnVacation > 0
                    ? "\(habitsOnVacation) habitude(s) en vacances : vos séries sont protégées."
                    : "Met toutes vos habitudes en pause jusqu'à la date de retour, sans casser vos séries."
            )
        }
    }

    private func startVacation() {
        do {
            try HabitService(context: context).startVacation(for: allHabits, until: vacationReturn)
            WidgetUpdater.refresh(context: context)
            showingVacation = false
            Haptics.success()
        } catch {
            activeAlert = .error(error.localizedDescription)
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
                    .labelStyle(.settings(Palette.danger))
                Spacer()
                Text(statusTitle)
                    .font(.hfSupporting)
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
        case .authorized, .provisional, .ephemeral: Palette.success
        case .denied: Palette.danger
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
                        .labelStyle(.settings(Palette.info))
                    Text(
                        preferences.freezesPerMonth == 0
                            ? "Désactivés"
                            : "\(preferences.freezesPerMonth) par mois et par habitude"
                    )
                    .font(.hfCaption)
                    .foregroundStyle(.secondary)
                }
            }

            Toggle(isOn: weeklyReportBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Bilan hebdomadaire", systemImage: "doc.text.magnifyingglass")
                        .labelStyle(.settings(Color.accentColor))
                    Text("Chaque dimanche à 19 h")
                        .font(.hfCaption)
                        .foregroundStyle(.secondary)
                }
            }

            Toggle(isOn: streakAlertBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Série en danger", systemImage: "flame")
                        .labelStyle(.settings(Palette.ember))
                    Text("À 20 h 30, seulement si une série de 3 jours ou plus risque de casser")
                        .font(.hfCaption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Motivation")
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

    private var streakAlertBinding: Binding<Bool> {
        Binding {
            preferences.streakAlertEnabled
        } set: { enabled in
            preferences.streakAlertEnabled = enabled
            Haptics.selection()
            let habits = allHabits
            Task {
                await NotificationService.shared.scheduleStreakRisk(habits: habits, enabled: enabled)
            }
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

    // MARK: - Sauvegarde automatique

    private var autoBackupSection: some View {
        Section {
            Toggle(isOn: autoBackupBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sauvegarde automatique")
                    Text(
                        lastAutoBackup.map { "Dernière : \(AppFormatters.shortDate($0))" }
                            ?? "Chaque semaine, dans Fichiers"
                    )
                    .font(.hfCaption)
                    .foregroundStyle(.secondary)
                    if autoBackupEnabled, let autoBackupFailure {
                        Label("Échec : \(autoBackupFailure)", systemImage: "exclamationmark.triangle.fill")
                            .font(.hfCaption)
                            .foregroundStyle(Palette.warning)
                    }
                }
            }

            if autoBackupEnabled {
                Button {
                    isPickingBackupFolder = true
                } label: {
                    HStack {
                        Text("Copie hors de l'app")
                        Spacer()
                        Text(autoBackupFolder ?? "Choisir un dossier")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .fileImporter(
                    isPresented: $isPickingBackupFolder,
                    allowedContentTypes: [.folder]
                ) { result in
                    chooseBackupFolder(result)
                }

                if autoBackupFolder != nil {
                    // Les sauvegardes déjà copiées restent dans le dossier.
                    Button("Ne plus copier dans ce dossier") {
                        AutoBackupService.clearExternalFolder()
                        autoBackupFolder = nil
                        autoBackupFailure = AutoBackupService.lastFailure
                        Haptics.selection()
                    }
                }

                Button("Sauvegarder maintenant") {
                    runAutoBackupNow()
                }
            }
        } footer: {
            Text(
                "Une copie est rangée dans Fichiers > HabitFlow > Sauvegardes. Choisissez aussi un dossier « Sur mon iPhone » : il est conservé même si l'app est supprimée. Les 5 dernières sauvegardes sont gardées."
            )
        }
    }

    private var autoBackupBinding: Binding<Bool> {
        Binding {
            autoBackupEnabled
        } set: { enabled in
            autoBackupEnabled = enabled
            AutoBackupService.isEnabled = enabled
            if enabled {
                AutoBackupService.runIfDue(context: context, preferences: preferences)
                lastAutoBackup = AutoBackupService.lastBackup
                autoBackupFailure = AutoBackupService.lastFailure
            }
            Haptics.selection()
        }
    }

    private func chooseBackupFolder(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            do {
                try AutoBackupService.setExternalFolder(url)
                autoBackupFolder = AutoBackupService.externalFolderName
                runAutoBackupNow()
            } catch {
                activeAlert = .error(error.localizedDescription)
            }
        case .failure(let error):
            if (error as? CocoaError)?.code != .userCancelled {
                activeAlert = .error(error.localizedDescription)
            }
        }
    }

    private func runAutoBackupNow() {
        do {
            try AutoBackupService.backupNow(context: context, preferences: preferences)
            lastAutoBackup = AutoBackupService.lastBackup
            autoBackupFailure = AutoBackupService.lastFailure
            // Copie locale écrite, mais la copie hors de l'app a échoué.
            if autoBackupFailure == nil {
                Haptics.success()
            } else {
                Haptics.warning()
            }
        } catch {
            autoBackupFailure = AutoBackupService.lastFailure
            Haptics.warning()
            activeAlert = .error(error.localizedDescription)
        }
    }

    // MARK: - Données

    private var dataSection: some View {
        Section {
            Button {
                exportBackup()
            } label: {
                Label("Exporter une sauvegarde", systemImage: "square.and.arrow.up")
                    .labelStyle(.settings(Palette.info))
            }

            Button {
                isImporting = true
            } label: {
                Label("Restaurer une sauvegarde", systemImage: "square.and.arrow.down")
                    .labelStyle(.settings(Palette.success))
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
            Text(
                "La sauvegarde est un fichier JSON local contenant vos habitudes, votre historique et vos préférences. Conservez-la avant de réinstaller l'application ou de renouveler sa signature. La réinitialisation efface les habitudes et l'historique ; la suppression totale efface également vos préférences et vos rappels."
            )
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
        // En stockage de secours, la restauration ne serait écrite qu'en
        // mémoire et disparaîtrait à la fermeture.
        guard !AppEnvironment.shared.isUsingFallbackStore else {
            activeAlert = .error(AutoBackupError.storeUnavailable.localizedDescription)
            return
        }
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
                Image("AppIconPreview")
                    .resizable()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Palette.hairline, lineWidth: 0.5)
                    }
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("HabitFlow")
                        .font(.hfCardTitle)
                    Text("Suivi d'habitudes, hors ligne")
                        .font(.hfCaption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)

            LabeledContent("Version", value: AppInfo.versionDescription)
            LabeledContent("Langue", value: "Français")
            LabeledContent("Confidentialité", value: "Locale")
        } header: {
            Text("À propos")
        } footer: {
            Text(
                "Toutes vos données restent sur cet iPhone. HabitFlow ne crée aucun compte, n'utilise aucun serveur et ne nécessite aucune connexion Internet.")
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
