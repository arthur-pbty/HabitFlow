import SwiftUI
import SwiftData
import UIKit

struct HabitEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(PreferencesStore.self) private var preferences

    @State private var model: HabitEditorViewModel
    @State private var showingSymbolPicker = false
    @State private var activeAlert: EditorAlert?

    init(habit: Habit? = nil) {
        _model = State(initialValue: HabitEditorViewModel(habit: habit))
    }

    var body: some View {
        NavigationStack {
            Form {
                identitySection
                appearanceSection
                frequencySection
                reminderSection

                if let message = model.validationMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Design.background)
            .navigationTitle(model.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }
                        .fontWeight(.semibold)
                        .disabled(!model.isValid)
                }
            }
            .sheet(isPresented: $showingSymbolPicker) {
                SymbolPickerView(selectedSymbol: $model.symbolName)
            }
            .alert(item: $activeAlert) { alert in
                switch alert {
                case .reminderPrimer:
                    Alert(
                        title: Text("Activer les rappels ?"),
                        message: Text("HabitFlow peut vous envoyer un rappel local à l'heure choisie. Les notifications restent sur cet appareil et aucune donnée n'est envoyée."),
                        primaryButton: .default(Text("Activer")) {
                            requestReminderAuthorization()
                        },
                        secondaryButton: .cancel(Text("Pas maintenant"))
                    )
                case .notificationsDenied:
                    Alert(
                        title: Text("Notifications désactivées"),
                        message: Text("Les notifications sont bloquées pour HabitFlow. Vous pouvez les autoriser dans Réglages > HabitFlow > Notifications."),
                        primaryButton: .default(Text("Ouvrir les réglages")) {
                            openSystemSettings()
                        },
                        secondaryButton: .cancel(Text("Plus tard"))
                    )
                case .saveError(let message):
                    Alert(
                        title: Text("Enregistrement impossible"),
                        message: Text(message),
                        dismissButton: .default(Text("OK"))
                    )
                }
            }
        }
    }

    // MARK: - Sections

    private var identitySection: some View {
        Section {
            TextField("Nom de l'habitude", text: $model.name)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)

            TextField("Description (facultatif)", text: $model.details, axis: .vertical)
                .lineLimit(2...4)
                .textInputAutocapitalization(.sentences)

            TextField("Objectif (facultatif)", text: $model.goal)
                .textInputAutocapitalization(.sentences)
        } header: {
            Text("Habitude")
        } footer: {
            Text("L'objectif peut préciser une durée, une distance ou une quantité, par exemple « 30 minutes ».")
        }
    }

    private var appearanceSection: some View {
        Section {
            HStack(spacing: 12) {
                HabitIcon(symbolName: model.symbolName, color: Color(hex: model.colorHex), size: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Icône")
                        .font(.body)
                    Text("Choisissez un symbole discret.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Changer") {
                    showingSymbolPicker = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            ColorPalettePicker(selectedHex: $model.colorHex)
                .padding(.vertical, 2)
        } header: {
            Text("Apparence")
        }
    }

    private var frequencySection: some View {
        Section {
            Picker("Fréquence", selection: $model.frequency) {
                ForEach(HabitFrequency.allCases) { frequency in
                    Text(frequency.shortTitle).tag(frequency)
                }
            }
            .pickerStyle(.segmented)

            switch model.frequency {
            case .specificDays:
                WeekdaySelector(selection: $model.weekdays)
                    .padding(.vertical, 4)
            case .weekly:
                Stepper(
                    "Objectif : \(model.timesPerWeek) fois par semaine",
                    value: $model.timesPerWeek,
                    in: 1...7
                )
            case .daily:
                EmptyView()
            }

            Text(model.frequency.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("Fréquence")
        }
    }

    private var reminderSection: some View {
        Section {
            Toggle("Rappel", isOn: reminderBinding)

            if model.reminderEnabled {
                DatePicker(
                    "Heure",
                    selection: reminderTimeBinding,
                    displayedComponents: .hourAndMinute
                )
            }

            if let statusText = reminderStatusText {
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Rappel")
        } footer: {
            Text(reminderFooter)
        }
    }

    // MARK: - Rappels

    private var reminderBinding: Binding<Bool> {
        Binding {
            model.reminderEnabled
        } set: { newValue in
            if newValue {
                Task { await prepareReminderActivation() }
            } else {
                model.reminderEnabled = false
                Haptics.selection()
            }
        }
    }

    private var reminderTimeBinding: Binding<Date> {
        Binding {
            Calendar.habitFlow.date(
                bySettingHour: min(max(model.reminderHour, 0), 23),
                minute: min(max(model.reminderMinute, 0), 59),
                second: 0,
                of: .now
            ) ?? .now
        } set: { newValue in
            let components = Calendar.habitFlow.dateComponents([.hour, .minute], from: newValue)
            model.reminderHour = components.hour ?? 9
            model.reminderMinute = components.minute ?? 0
        }
    }

    private var reminderFooter: String {
        switch model.frequency {
        case .daily:
            "Un rappel local chaque jour à l'heure choisie."
        case .specificDays:
            "Un rappel local les jours sélectionnés, à l'heure choisie."
        case .weekly:
            "Un rappel local chaque jour à l'heure choisie. La répartition des validations reste libre sur la semaine."
        }
    }

    private var reminderStatusText: String? {
        guard model.reminderEnabled else { return nil }
        return "Les rappels sont programmés uniquement lorsque l'habitude est enregistrée."
    }

    @MainActor
    private func prepareReminderActivation() async {
        let status = await NotificationService.shared.authorizationStatus()
        switch status {
        case .notDetermined:
            activeAlert = .reminderPrimer
        case .authorized, .provisional, .ephemeral:
            model.reminderEnabled = true
            Haptics.selection()
        default:
            activeAlert = .notificationsDenied
        }
    }

    private func requestReminderAuthorization() {
        Task {
            let granted = await NotificationService.shared.requestAuthorization()
            preferences.notificationsExplained = true
            if granted {
                model.reminderEnabled = true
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

    // MARK: - Sauvegarde

    private func save() {
        do {
            let habit = try model.save(in: context)
            Task {
                if habit.reminderEnabled, !habit.isPaused {
                    await NotificationService.shared.schedule(for: habit)
                } else {
                    NotificationService.shared.cancel(for: habit.id)
                }
            }
            Haptics.success()
            dismiss()
        } catch {
            activeAlert = .saveError(error.localizedDescription)
            Haptics.warning()
        }
    }
}

private enum EditorAlert: Identifiable {
    case reminderPrimer
    case notificationsDenied
    case saveError(String)

    var id: String {
        switch self {
        case .reminderPrimer: "reminderPrimer"
        case .notificationsDenied: "notificationsDenied"
        case .saveError: "saveError"
        }
    }
}
