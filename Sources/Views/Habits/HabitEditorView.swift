import SwiftData
import SwiftUI
import UIKit

struct HabitEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(PreferencesStore.self) private var preferences

    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var allHabits: [Habit]
    @State private var model: HabitEditorViewModel
    @State private var showingSymbolPicker = false
    @State private var showingTemplates = false
    @State private var showingLibrary = false
    @State private var showingMoreOptions = false
    @State private var activeAlert: EditorAlert?
    @State private var quickExercise = ""
    @State private var editingExercise: ExerciseRef?
    @FocusState private var quickExerciseFocused: Bool

    init(habit: Habit? = nil) {
        _model = State(initialValue: HabitEditorViewModel(habit: habit))
    }

    var body: some View {
        NavigationStack {
            Form {
                if !model.isEditing {
                    templateSection
                }
                identitySection
                typeSection
                if !model.completionMode.forcesDailyFrequency {
                    frequencySection
                }
                reminderSection
                moreSection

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
            .sheet(isPresented: $showingTemplates) {
                TemplatePickerView { template in
                    model.apply(template)
                    Haptics.success()
                }
            }
            .sheet(isPresented: $showingLibrary) {
                WorkoutLibraryView { program in
                    applyProgram(program)
                }
            }
            .sheet(item: $editingExercise) { ref in
                ExerciseEditorSheet(
                    exercise: exerciseBinding(for: ref.id),
                    onDelete: {
                        model.workoutExercises.removeAll { $0.id == ref.id }
                    }
                )
            }
            .onChange(of: model.healthMetric) { _, metric in
                guard metric != .none else { return }
                model.applyHealthDefaults(for: metric)
                requestHealthAccess(for: metric)
            }
            .onChange(of: model.frequency) { _, newValue in
                clampPeriodTarget(for: newValue)
            }
            .onChange(of: model.cycleWeeks) { _, newValue in
                guard model.frequency == .everyNWeeks else { return }
                let weeks = min(max(newValue, 1), HabitSnapshot.maxCycleWeeks)
                model.timesPerWeek = min(max(model.timesPerWeek, 1), 7 * weeks)
            }
            .alert(item: $activeAlert) { alert in
                switch alert {
                case .reminderPrimer:
                    Alert(
                        title: Text("Activer les rappels ?"),
                        message: Text("HabitFlow peut vous envoyer un rappel local à l'heure choisie. Les notifications restent sur cet appareil."),
                        primaryButton: .default(Text("Activer")) {
                            requestReminderAuthorization()
                        },
                        secondaryButton: .cancel(Text("Pas maintenant"))
                    )
                case .notificationsDenied:
                    Alert(
                        title: Text("Notifications désactivées"),
                        message: Text("Autorisez-les dans Réglages > HabitFlow > Notifications."),
                        primaryButton: .default(Text("Ouvrir les réglages")) {
                            openSystemSettings()
                        },
                        secondaryButton: .cancel(Text("Plus tard"))
                    )
                case .healthError(let message):
                    Alert(
                        title: Text("Santé indisponible"),
                        message: Text(message + " La quantité reste modifiable à la main."),
                        dismissButton: .default(Text("OK"))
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

    private var templateSection: some View {
        Section {
            Button {
                showingTemplates = true
            } label: {
                Label(
                    model.appliedTemplateName.map { "Modèle : \($0)" } ?? "Partir d'un modèle",
                    systemImage: "square.grid.2x2"
                )
            }
        }
    }

    private var identitySection: some View {
        Section {
            HStack(spacing: 12) {
                Button {
                    if !model.usesLetterIcon { showingSymbolPicker = true }
                } label: {
                    HabitIcon(
                        symbolName: model.symbolName,
                        letter: model.usesLetterIcon ? model.letterIcon : nil,
                        color: Color(hex: model.colorHex),
                        size: 44
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Changer l'icône")

                TextField("Nom de l'habitude", text: $model.name)
                    .font(.title3.weight(.medium))
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
            }

            ColorPalettePicker(selectedHex: $model.colorHex)
                .padding(.vertical, 2)
        }
    }

    private var typeSection: some View {
        Section {
            Picker("Type", selection: $model.completionMode) {
                ForEach(HabitCompletionMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.menu)

            switch model.completionMode {
            case .simple, .quit:
                EmptyView()
            case .timer:
                Stepper(
                    "Durée : \(model.timerGoalMinutes) min",
                    value: $model.timerGoalMinutes,
                    in: 1...240
                )
            case .quantity:
                quantityFields
            case .limit:
                limitFields
            case .workout:
                workoutFields
            }
        } footer: {
            Text(model.completionMode.explanation)
        }
    }

    @ViewBuilder
    private var limitFields: some View {
        HStack {
            Text("Maximum par jour")
            Spacer(minLength: 12)
            TextField("Quantité", value: $model.quantityGoal, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }
        HStack {
            Text("Unité")
            Spacer(minLength: 12)
            TextField("cafés, heures…", text: $model.quantityUnit)
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
                .frame(maxWidth: 170)
        }
    }

    @ViewBuilder
    private var quantityFields: some View {
        HStack {
            Text("Objectif")
            Spacer(minLength: 12)
            TextField("Quantité", value: $model.quantityGoal, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }

        HStack {
            Text("Unité")
            Spacer(minLength: 12)
            TextField("verres, pages…", text: $model.quantityUnit)
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
                .frame(maxWidth: 170)
        }

        HStack {
            Text("Pas du bouton +")
            Spacer(minLength: 12)
            TextField("Pas", value: $model.quantityStep, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
        }

        if HealthService.isAvailable {
            Picker(selection: $model.healthMetric) {
                ForEach(HealthMetric.allCases) { metric in
                    Text(metric.title).tag(metric)
                }
            } label: {
                Text("Lire dans Santé")
            }
            .pickerStyle(.menu)
        }
    }

    // MARK: - Séance

    @ViewBuilder
    private var workoutFields: some View {
        if model.workoutRoutines.count > 1 {
            Picker("Séance", selection: $model.selectedRoutineIndex) {
                ForEach(Array(model.workoutRoutines.enumerated()), id: \.element.id) { index, routine in
                    Text(routine.displayName).tag(index)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                TextField("Nom de la séance", text: routineNameBinding)
                    .textInputAutocapitalization(.sentences)
                Button(role: .destructive) {
                    model.removeSelectedRoutine()
                    Haptics.impact(.light)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Supprimer cette séance")
            }
        }

        ForEach(model.workoutExercises) { exercise in
            Button {
                editingExercise = ExerciseRef(id: exercise.id)
            } label: {
                HStack {
                    Text(exercise.displayName)
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Text(exercise.compactLabel)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .onDelete { offsets in
            model.workoutExercises.remove(atOffsets: offsets)
        }
        .onMove { source, destination in
            model.workoutExercises.move(fromOffsets: source, toOffset: destination)
        }

        if model.workoutExercises.count < WorkoutPlan.maxExercises {
            HStack {
                TextField("20 pompes, 1 min de gainage…", text: $quickExercise)
                    .focused($quickExerciseFocused)
                    .submitLabel(.done)
                    .autocorrectionDisabled()
                    .onSubmit(addQuickExercises)
                Button {
                    addQuickExercises()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .buttonStyle(.borderless)
                .disabled(quickExercise.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Ajouter")
            }
        }

        Button {
            showingLibrary = true
        } label: {
            Label("Choisir un programme tout prêt", systemImage: "books.vertical")
        }

        if model.workoutExercises.isEmpty {
            Button("Exemple : 20 pompes, 20 squats, 1 min de gainage") {
                model.workoutExercises = WorkoutPlan.example
                Haptics.selection()
            }
            .font(.footnote)
        } else {
            Text(WorkoutPlan.summary(for: model.workoutExercises))
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        if model.workoutRoutines.count < WorkoutRoutine.maxRoutines, !model.workoutExercises.isEmpty {
            Button {
                model.addRoutine()
                Haptics.selection()
            } label: {
                Label(
                    model.workoutRoutines.count > 1 ? "Ajouter une séance à la rotation" : "Alterner avec une autre séance",
                    systemImage: "arrow.triangle.2.circlepath"
                )
            }
        }

        Stepper(
            model.workoutRestSeconds == 0
                ? "Sans repos"
                : "Repos : \(WorkoutExercise.durationLabel(model.workoutRestSeconds))",
            value: $model.workoutRestSeconds,
            in: 0...WorkoutPlan.maxRestSeconds,
            step: 15
        )

        Toggle("Échauffement avant", isOn: $model.workoutWarmup)
        Toggle("Étirements après", isOn: $model.workoutCooldown)

        Toggle("Augmenter peu à peu", isOn: $model.workoutAutoProgress)
        if model.workoutAutoProgress {
            Text("Toutes les \(WorkoutPlan.sessionsBeforeIncrease) séances terminées, l'app propose +10 % de répétitions et quelques secondes de plus.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Remplace la séance en cours d'édition par un programme de la
    /// bibliothèque, ou l'ajoute à la rotation si elle est déjà remplie.
    private func applyProgram(_ program: WorkoutProgram) {
        if !model.workoutExercises.isEmpty, model.workoutRoutines.count < WorkoutRoutine.maxRoutines {
            model.addRoutine()
        }
        model.workoutExercises = program.freshExercises()
        if model.workoutRoutines.indices.contains(model.selectedRoutineIndex) {
            model.workoutRoutines[model.selectedRoutineIndex].name = program.name
        }
        if model.name.trimmingCharacters(in: .whitespaces).isEmpty {
            model.name = program.name
        }
        Haptics.success()
    }

    private var routineNameBinding: Binding<String> {
        Binding {
            model.workoutRoutines.indices.contains(model.selectedRoutineIndex)
                ? model.workoutRoutines[model.selectedRoutineIndex].name
                : ""
        } set: { newValue in
            guard model.workoutRoutines.indices.contains(model.selectedRoutineIndex) else { return }
            model.workoutRoutines[model.selectedRoutineIndex].name = newValue
        }
    }

    private func addQuickExercises() {
        let parsed = WorkoutParser.parseList(quickExercise)
        guard !parsed.isEmpty else { return }
        let room = WorkoutPlan.maxExercises - model.workoutExercises.count
        model.workoutExercises.append(contentsOf: parsed.prefix(max(0, room)))
        quickExercise = ""
        quickExerciseFocused = true
        Haptics.selection()
    }

    private func exerciseBinding(for id: UUID) -> Binding<WorkoutExercise> {
        Binding {
            model.workoutExercises.first { $0.id == id } ?? WorkoutExercise(id: id, name: "")
        } set: { updated in
            guard let index = model.workoutExercises.firstIndex(where: { $0.id == id }) else { return }
            model.workoutExercises[index] = updated
        }
    }

    // MARK: - Fréquence

    private var frequencySection: some View {
        Section {
            Picker("Fréquence", selection: $model.frequency) {
                ForEach(HabitFrequency.allCases) { frequency in
                    Text(frequency.shortTitle).tag(frequency)
                }
            }
            .pickerStyle(.menu)

            switch model.frequency {
            case .specificDays:
                WeekdaySelector(selection: $model.weekdays)
                    .padding(.vertical, 4)
            case .weekly:
                Stepper(
                    "\(model.timesPerWeek) fois par semaine",
                    value: $model.timesPerWeek,
                    in: 1...7
                )
            case .everyNWeeks:
                Stepper(
                    "Toutes les \(model.cycleWeeks) semaines",
                    value: $model.cycleWeeks,
                    in: 1...HabitSnapshot.maxCycleWeeks
                )
                Stepper(
                    "\(model.timesPerWeek) fois par cycle",
                    value: $model.timesPerWeek,
                    in: model.cycleTargetRange
                )
            case .monthly:
                Stepper(
                    "\(model.timesPerMonth) fois par mois",
                    value: $model.timesPerMonth,
                    in: 1...HabitSnapshot.maxMonthlyTarget
                )
            case .daily:
                EmptyView()
            }

            if (model.frequency == .daily || model.frequency == .specificDays),
                !model.completionMode.hasSingleDailyValidation
            {
                Stepper(
                    model.dailyTarget > 1
                        ? "\(model.dailyTarget) fois par jour"
                        : "1 fois par jour",
                    value: $model.dailyTarget,
                    in: 1...HabitSnapshot.maxDailyTarget
                )
            }

            if !model.completionMode.isAutoValidated {
                TimeWindowEditor(window: $model.timeWindow)
            }
        } footer: {
            if !model.completionMode.isAutoValidated, let window = model.timeWindow {
                Text("Aujourd'hui, l'habitude ne se valide que \(window.label). Les jours passés restent modifiables.")
            }
        }
    }

    // MARK: - Plus d'options

    private var moreSection: some View {
        Section {
            DisclosureGroup("Plus d'options", isExpanded: $showingMoreOptions) {
                TextField("Description", text: $model.details, axis: .vertical)
                    .lineLimit(1...4)
                    .textInputAutocapitalization(.sentences)

                TextField("Objectif (ex. 30 minutes)", text: $model.goal)
                    .textInputAutocapitalization(.sentences)

                Picker("Catégorie", selection: $model.category) {
                    ForEach(HabitCategory.selectable) { category in
                        Text(category.title).tag(category)
                    }
                }
                .pickerStyle(.menu)

                Picker("Moment", selection: $model.timeOfDay) {
                    ForEach(TimeOfDay.allCases) { moment in
                        Text(moment.title).tag(moment)
                    }
                }
                .pickerStyle(.menu)

                Toggle("Lettre au lieu d'une icône", isOn: $model.usesLetterIcon)

                if model.usesLetterIcon {
                    TextField("Lettre", text: $model.letterIcon)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .onChange(of: model.letterIcon) { _, newValue in
                            let filtered = String(newValue.prefix(2))
                            if filtered != newValue {
                                model.letterIcon = filtered
                            }
                        }
                }

                Picker("Ensuite", selection: $model.nextHabitID) {
                    Text("Rien").tag(UUID?.none)
                    // L'habitude déjà choisie reste proposée même en pause,
                    // pour que la sélection corresponde toujours à une option.
                    ForEach(
                        allHabits.filter {
                            $0.id != model.originalHabit?.id && (!$0.isPaused || $0.id == model.nextHabitID)
                        }
                    ) { other in
                        Text(other.name).tag(UUID?.some(other.id))
                    }
                }
                .pickerStyle(.menu)

                NavigationLink {
                    DeadlineGoalEditorView(model: model)
                } label: {
                    HStack {
                        Text("Objectif à échéance")
                        Spacer()
                        if let goal = model.deadlineGoal {
                            Text("\(goal.clampedTarget) · \(AppFormatters.shortDate(goal.deadline))")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                NavigationLink {
                    ExceptionsVacationsView(model: model)
                } label: {
                    HStack {
                        Text("Exceptions et vacances")
                        Spacer()
                        let count = model.exceptionDays.count + model.vacations.count
                        if count > 0 {
                            Text("\(count)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    /// Garde l'objectif de période cohérent lorsqu'on change de fréquence.
    private func clampPeriodTarget(for frequency: HabitFrequency) {
        switch frequency {
        case .weekly:
            model.timesPerWeek = min(max(model.timesPerWeek, 1), 7)
        case .everyNWeeks:
            let weeks = min(max(model.cycleWeeks, 1), HabitSnapshot.maxCycleWeeks)
            model.timesPerWeek = min(max(model.timesPerWeek, 1), 7 * weeks)
        case .monthly:
            model.timesPerMonth = min(
                max(model.timesPerMonth, 1),
                HabitSnapshot.maxMonthlyTarget
            )
        case .daily, .specificDays:
            model.dailyTarget = min(
                max(model.dailyTarget, 1),
                HabitSnapshot.maxDailyTarget
            )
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

                Toggle("S'adapter à mes horaires", isOn: $model.reminderAdaptive)
                if model.reminderAdaptive {
                    Text("Après \(ReminderTiming.minimumSamples) validations, le rappel arrive 30 min avant votre heure habituelle.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle("Prévenir avant", isOn: reminderLeadBinding)
                if model.reminderLeadMinutes > 0 {
                    Stepper(
                        "\(model.reminderLeadMinutes) min avant",
                        value: $model.reminderLeadMinutes,
                        in: 5...120,
                        step: 5
                    )
                }

                Toggle("Relancer jusqu'à validation", isOn: reminderRepeatBinding)
                if model.reminderRepeatMinutes > 0 {
                    Stepper(
                        "Toutes les \(model.reminderRepeatMinutes) min",
                        value: $model.reminderRepeatMinutes,
                        in: 5...120,
                        step: 5
                    )
                }
            }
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

    private var reminderLeadBinding: Binding<Bool> {
        Binding {
            model.reminderLeadMinutes > 0
        } set: { newValue in
            model.reminderLeadMinutes =
                newValue
                ? min(max(model.reminderLeadMinutes, 10), 120)
                : 0
            Haptics.selection()
        }
    }

    private var reminderRepeatBinding: Binding<Bool> {
        Binding {
            model.reminderRepeatMinutes > 0
        } set: { newValue in
            model.reminderRepeatMinutes =
                newValue
                ? min(max(model.reminderRepeatMinutes, 15), 120)
                : 0
            Haptics.selection()
        }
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

    private func requestHealthAccess(for metric: HealthMetric) {
        Task {
            do {
                try await HealthService.requestAuthorization(for: [metric])
            } catch {
                activeAlert = .healthError(error.localizedDescription)
            }
        }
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
    case healthError(String)
    case saveError(String)

    var id: String {
        switch self {
        case .reminderPrimer: "reminderPrimer"
        case .notificationsDenied: "notificationsDenied"
        case .healthError: "healthError"
        case .saveError: "saveError"
        }
    }
}

private struct ExerciseRef: Identifiable {
    let id: UUID
}

/// Réglage détaillé d'un exercice de séance.
private struct ExerciseEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var exercise: WorkoutExercise
    let onDelete: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nom de l'exercice", text: $exercise.name)
                        .textInputAutocapitalization(.sentences)

                    Picker("Type", selection: $exercise.kind) {
                        ForEach(WorkoutExercise.Kind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)

                    if exercise.kind == .reps {
                        Stepper(
                            "\(exercise.clampedReps) répétitions",
                            value: $exercise.reps,
                            in: 1...WorkoutExercise.maxReps
                        )
                    } else {
                        Stepper(
                            WorkoutExercise.durationLabel(exercise.clampedSeconds),
                            value: $exercise.seconds,
                            in: WorkoutExercise.minSeconds...WorkoutExercise.maxSeconds,
                            step: 5
                        )
                    }

                    Stepper(
                        exercise.clampedSets > 1 ? "\(exercise.clampedSets) séries" : "1 série",
                        value: $exercise.sets,
                        in: 1...WorkoutExercise.maxSets
                    )
                }

                Section {
                    Button("Supprimer l'exercice", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                }
            }
            .navigationTitle(exercise.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Jours d'exception et vacances, sortis de l'éditeur principal.
private struct ExceptionsVacationsView: View {
    @Bindable var model: HabitEditorViewModel

    @State private var newExceptionDate = Date.now
    @State private var newVacationStart = Date.now
    @State private var newVacationEnd = Calendar.habitFlow.date(byAdding: .day, value: 6, to: .now) ?? .now

    var body: some View {
        Form {
            Section {
                ForEach(model.exceptionDays.sorted(), id: \.self) { day in
                    Text(AppFormatters.shortDate(day))
                }
                .onDelete { offsets in
                    let sorted = model.exceptionDays.sorted()
                    for index in offsets { model.exceptionDays.remove(sorted[index]) }
                }

                DatePicker("Jour", selection: $newExceptionDate, displayedComponents: .date)
                Button("Ajouter ce jour") {
                    model.exceptionDays.insert(Calendar.habitFlow.startOfDay(for: newExceptionDate))
                    Haptics.selection()
                }
            } header: {
                Text("Jours d'exception")
            }

            Section {
                ForEach(model.vacations) { vacation in
                    Text(description(of: vacation))
                }
                .onDelete { offsets in
                    model.vacations.remove(atOffsets: offsets)
                }

                DatePicker("Début", selection: $newVacationStart, displayedComponents: .date)
                DatePicker("Fin", selection: $newVacationEnd, displayedComponents: .date)
                Button("Ajouter ces vacances") {
                    let start = Calendar.habitFlow.startOfDay(for: newVacationStart)
                    let end = Calendar.habitFlow.startOfDay(for: newVacationEnd)
                    model.vacations.append(HabitVacation(start: start, end: end))
                    Haptics.selection()
                }
            } header: {
                Text("Vacances")
            } footer: {
                Text("Ces jours ne comptent ni comme réussite ni comme échec.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Design.background)
        .navigationTitle("Exceptions et vacances")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func description(of vacation: HabitVacation) -> String {
        if Calendar.habitFlow.isDate(vacation.start, inSameDayAs: vacation.end) {
            return AppFormatters.shortDate(vacation.start)
        }
        return "\(AppFormatters.shortDate(vacation.start)) – \(AppFormatters.shortDate(vacation.end))"
    }
}

/// Objectif daté : un nombre de validations, ou un record d'exercice.
private struct DeadlineGoalEditorView: View {
    @Bindable var model: HabitEditorViewModel

    private var exercises: [WorkoutExercise] {
        model.workoutRoutines.flatMap(\.exercises)
    }

    private var availableKinds: [DeadlineGoal.Kind] {
        model.completionMode == .workout && !exercises.isEmpty
            ? DeadlineGoal.Kind.allCases
            : [.completions]
    }

    var body: some View {
        Form {
            if let goal = model.deadlineGoal {
                Section {
                    if availableKinds.count > 1 {
                        Picker("Type", selection: kindBinding(goal)) {
                            ForEach(availableKinds) { kind in
                                Text(kind.title).tag(kind)
                            }
                        }
                    }

                    if goal.kind == .exerciseBest {
                        Picker("Exercice", selection: exerciseBinding(goal)) {
                            ForEach(exercises) { exercise in
                                Text(exercise.displayName).tag(Optional(exercise.id))
                            }
                        }
                    }

                    HStack {
                        Text(targetLabel(goal))
                        Spacer(minLength: 12)
                        TextField("Cible", value: targetBinding(goal), format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 110)
                    }

                    DatePicker(
                        "Échéance",
                        selection: deadlineBinding(goal),
                        in: Calendar.habitFlow.startOfDay(for: .now)...,
                        displayedComponents: .date
                    )
                } footer: {
                    Text(footer(goal))
                }

                Section {
                    Button("Retirer l'objectif", role: .destructive) {
                        model.deadlineGoal = nil
                    }
                }
            } else {
                Section {
                    Button("Fixer un objectif") {
                        let start = Calendar.habitFlow.startOfDay(for: .now)
                        let deadline = Calendar.habitFlow.date(byAdding: .month, value: 1, to: start) ?? start
                        model.deadlineGoal = DeadlineGoal(kind: .completions, target: 20, start: start, deadline: deadline)
                    }
                } footer: {
                    Text(
                        "Par exemple « 20 séances d'ici un mois » ou « 50 pompes d'affilée d'ici l'été ». La progression s'affiche sur la fiche de l'habitude.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Design.background)
        .navigationTitle("Objectif à échéance")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func targetLabel(_ goal: DeadlineGoal) -> String {
        guard goal.kind == .exerciseBest,
            let exercise = exercises.first(where: { $0.id == goal.exerciseID })
        else { return "Validations" }
        return exercise.kind == .reps ? "Répétitions d'affilée" : "Secondes tenues"
    }

    private func footer(_ goal: DeadlineGoal) -> String {
        switch goal.kind {
        case .completions:
            return "Compte les validations à partir du \(AppFormatters.shortDate(goal.start))."
        case .exerciseBest:
            return "Compte la meilleure série faite pendant une séance guidée, à partir du \(AppFormatters.shortDate(goal.start))."
        }
    }

    private func update(_ change: (inout DeadlineGoal) -> Void) {
        guard var goal = model.deadlineGoal else { return }
        change(&goal)
        model.deadlineGoal = goal
    }

    private func kindBinding(_ goal: DeadlineGoal) -> Binding<DeadlineGoal.Kind> {
        Binding {
            goal.kind
        } set: { kind in
            update { goal in
                goal.kind = kind
                if kind == .exerciseBest, goal.exerciseID == nil, let first = exercises.first {
                    goal.exerciseID = first.id
                    goal.exerciseName = first.displayName
                    goal.target = first.kind == .reps ? first.clampedReps * 2 : first.clampedSeconds * 2
                }
            }
        }
    }

    private func exerciseBinding(_ goal: DeadlineGoal) -> Binding<UUID?> {
        Binding {
            goal.exerciseID
        } set: { id in
            update { goal in
                goal.exerciseID = id
                goal.exerciseName = exercises.first { $0.id == id }?.displayName
            }
        }
    }

    private func targetBinding(_ goal: DeadlineGoal) -> Binding<Int> {
        Binding {
            goal.target
        } set: { value in
            update { $0.target = min(max(value, 1), DeadlineGoal.maxTarget) }
        }
    }

    private func deadlineBinding(_ goal: DeadlineGoal) -> Binding<Date> {
        Binding {
            goal.deadline
        } set: { date in
            update { $0.deadline = Calendar.habitFlow.startOfDay(for: date) }
        }
    }
}
