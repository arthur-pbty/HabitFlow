import AudioToolbox
import SwiftData
import SwiftUI
import UIKit

/// Séance guidée, plein écran : un exercice à la fois, un repos entre les
/// étapes, et ce qui a vraiment été fait enregistré dans le journal des
/// performances. La progression est sauvegardée à chaque étape, la séance
/// peut donc être reprise plus tard dans la journée.
struct WorkoutSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let habit: Habit

    @State private var day = Calendar.habitFlow.startOfDay(for: .now)
    @State private var steps: [WorkoutStep] = []
    @State private var routine: WorkoutRoutine?
    @State private var done = 0
    /// Répétitions réellement faites sur l'étape en cours.
    @State private var actualReps = 0
    /// Fin du compte à rebours en cours (exercice en durée ou repos).
    @State private var countdownEnd: Date?
    @State private var pausedRemaining: Int?
    @State private var isResting = false
    /// Chrono montant d'un exercice « au maximum » en durée.
    @State private var stopwatchStart: Date?
    @State private var stopwatchAccumulated = 0
    @State private var showingTip = false
    @State private var increaseHandled = false
    @State private var errorMessage: String?

    private var tint: Color { Color(hex: habit.colorHex) }
    private var isFinished: Bool { !steps.isEmpty && done >= steps.count }
    private var currentStep: WorkoutStep? { done < steps.count ? steps[done] : nil }
    private var nextStep: WorkoutStep? { done + 1 < steps.count ? steps[done + 1] : nil }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 20)
                .padding(.top, 8)

            Spacer(minLength: 12)

            Group {
                if steps.isEmpty {
                    Text("Aucun exercice dans cette séance.")
                        .foregroundStyle(.secondary)
                } else if isFinished {
                    finishedView
                } else if isResting, let currentStep {
                    restView(next: currentStep)
                } else if let currentStep {
                    stepView(currentStep)
                }
            }
            .padding(.horizontal, 24)

            Spacer(minLength: 12)

            bottomControls
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
        }
        .background(Design.background.ignoresSafeArea())
        .onAppear(perform: load)
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            WorkoutActivityManager.end(habitID: habit.id)
        }
        .onChange(of: habit.workoutProgressData) { _, _ in
            // Une étape validée depuis l'écran verrouillé ou le widget.
            let stored = habit.isCompleted(on: day) ? steps.count : habit.workoutDone(on: day)
            if stored != done {
                withAnimation(.snappy(duration: 0.3)) {
                    done = stored
                    isResting = false
                }
                resetStepState()
            }
        }
        .onChange(of: done) { _, _ in updateActivity() }
        .onChange(of: isResting) { _, _ in updateActivity() }
        .onChange(of: countdownEnd) { _, _ in
            if isResting { updateActivity() }
        }
        .task(id: countdownEnd) {
            await waitForCountdown()
        }
        .alert(
            "Une erreur est survenue",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - En-tête

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 40, height: 40)
                        .background(Color(uiColor: .tertiarySystemFill), in: Circle())
                }
                .accessibilityLabel("Fermer la séance")

                VStack(spacing: 1) {
                    Text(habit.name)
                        .font(.headline)
                        .lineLimit(1)
                    if habit.workoutRoutines.count > 1, let routine {
                        Text(routine.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)

                Text("\(min(done, steps.count))/\(steps.count)")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary)
                    .frame(minWidth: 40, alignment: .trailing)
                    .accessibilityLabel("Étape \(min(done, steps.count)) sur \(steps.count)")
            }

            ProgressView(value: Double(min(done, steps.count)), total: Double(max(steps.count, 1)))
                .tint(tint)
                .animation(.snappy, value: done)
        }
    }

    // MARK: - Étape

    private func stepView(_ step: WorkoutStep) -> some View {
        VStack(spacing: 12) {
            if let phase = phaseLabel(step.exercise) {
                Text(phase)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
            }
            if let setLabel = step.setLabel {
                Text(setLabel)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(tint, in: Capsule())
            }

            Text(step.exercise.displayName)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)

            if let tip = WorkoutLibrary.tip(for: step.exercise.name) {
                Button {
                    withAnimation(.snappy) { showingTip.toggle() }
                } label: {
                    Label(showingTip ? "Masquer le conseil" : "Comment faire ?", systemImage: "info.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)
                if showingTip {
                    Text(tip)
                        .font(.subheadline)
                        .foregroundStyle(Color.primary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            if step.exercise.kind == .reps {
                repsCounter(target: step.exercise.clampedReps, isMax: step.exercise.isMaxEffort, record: record(for: step.exercise))
            } else if step.exercise.isMaxEffort {
                stopwatch(record: record(for: step.exercise))
            } else {
                countdownRing(total: step.exercise.clampedSeconds, label: "à tenir")
            }

            if let nextStep {
                Text("Ensuite : \(nextStep.exercise.displayName) · \(amountText(nextStep.exercise))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
        }
        .id(step.index)
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
    }

    /// Nombre de répétitions, en grand et explicitement nommé, ajustable si
    /// l'on a fait plus ou moins que prévu.
    private func repsCounter(target: Int, isMax: Bool, record: Int) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 18) {
                roundButton(symbol: "minus", label: "Une répétition de moins") {
                    actualReps = max(isMax ? 0 : 1, actualReps - 1)
                }
                .disabled(actualReps <= (isMax ? 0 : 1))

                Text("\(actualReps)")
                    .font(.system(size: 96, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(minWidth: 120)
                    .accessibilityLabel("\(actualReps) répétitions")

                roundButton(symbol: "plus", label: "Une répétition de plus") {
                    actualReps = min(WorkoutExercise.maxReps, actualReps + 1)
                }
            }

            if isMax {
                HStack(spacing: 10) {
                    quickAdjust(-5)
                    Text(record > 0 ? "répétitions au max · record : \(record)" : "répétitions au max")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    quickAdjust(5)
                }
            } else {
                Text(actualReps == target ? "répétitions" : "répétitions (prévu : \(target))")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func quickAdjust(_ delta: Int) -> some View {
        Button {
            actualReps = min(WorkoutExercise.maxReps, max(0, actualReps + delta))
            Haptics.selection()
        } label: {
            Text(delta > 0 ? "+\(delta)" : "\(delta)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.primary)
                .frame(width: 48, height: 34)
                .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Chrono montant pour tenir le plus longtemps possible.
    private func stopwatch(record: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let elapsed = stopwatchElapsed(now: timeline.date)
            VStack(spacing: 4) {
                Text(AppFormatters.clockDuration(seconds: elapsed))
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary)
                Text(record > 0 ? "au max · record : \(WorkoutExercise.durationLabel(record))" : "tenez le plus longtemps possible")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(record > 0 && elapsed > record ? tint : .secondary)
            }
            .frame(height: 200)
        }
    }

    private func stopwatchElapsed(now: Date) -> Int {
        stopwatchAccumulated + (stopwatchStart.map { max(0, Int(now.timeIntervalSince($0))) } ?? 0)
    }

    private func record(for exercise: WorkoutExercise) -> Int {
        WorkoutHistory.best(habit.workoutLog, exerciseID: exercise.id)
    }

    private func phaseLabel(_ exercise: WorkoutExercise) -> String? {
        if WorkoutPlan.warmup.contains(where: { $0.id == exercise.id }) { return "Échauffement" }
        if WorkoutPlan.cooldown.contains(where: { $0.id == exercise.id }) { return "Étirements" }
        return nil
    }

    private func roundButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.selection()
        } label: {
            Image(systemName: symbol)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.primary)
                .frame(width: 52, height: 52)
                .background(Color(uiColor: .tertiarySystemFill), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func countdownRing(total: Int, label: String) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let remaining = remainingSeconds(total: total, now: timeline.date)
            ZStack {
                Circle()
                    .stroke(tint.opacity(0.18), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: Double(remaining) / Double(max(total, 1)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.2), value: remaining)
                VStack(spacing: 2) {
                    Text(AppFormatters.clockDuration(seconds: remaining))
                        .font(.system(size: 60, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.primary)
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 230, height: 230)
        }
    }

    // MARK: - Repos

    private func restView(next: WorkoutStep) -> some View {
        VStack(spacing: 14) {
            Text("Repos")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color.primary)

            countdownRing(total: habit.clampedRestSeconds, label: "de pause")

            VStack(spacing: 2) {
                Text("Ensuite")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("\(next.exercise.displayName) · \(amountText(next.exercise))")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.center)
                if let setLabel = next.setLabel {
                    Text(setLabel)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Fin

    private var finishedView: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 80))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: isFinished)
            Text("Séance terminée")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color.primary)
            Text(WorkoutPlan.summary(for: routine?.exercises ?? []))
                .foregroundStyle(.secondary)

            if habit.isWorkoutIncreaseDue, !increaseHandled, let routine {
                increaseProposal(routine)
                    .padding(.top, 8)
            }
        }
    }

    private func increaseProposal(_ routine: WorkoutRoutine) -> some View {
        let next = WorkoutPlan.progressed(routine.exercises)
        return VStack(alignment: .leading, spacing: 10) {
            Label("Prêt à monter d'un cran ?", systemImage: "chart.line.uptrend.xyaxis")
                .font(.headline)
                .foregroundStyle(Color.primary)
            ForEach(routine.exercises.indices, id: \.self) { index in
                let before = routine.exercises[index]
                let after = next[index]
                HStack {
                    Text(before.displayName)
                        .foregroundStyle(Color.primary)
                    Spacer()
                    Text("\(amountText(before)) → \(amountText(after))")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
            HStack(spacing: 10) {
                Button {
                    handleIncrease(accept: false)
                } label: {
                    Text("Pas maintenant")
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.bordered)
                .tint(Color.primary)

                Button {
                    handleIncrease(accept: true)
                } label: {
                    Text("Augmenter")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Commandes

    @ViewBuilder
    private var bottomControls: some View {
        if isFinished || steps.isEmpty {
            primaryButton(title: "Fermer", symbol: nil) { dismiss() }
        } else if isResting {
            HStack(spacing: 10) {
                secondaryButton(title: "+15 s", symbol: "plus") {
                    extendRest(by: 15)
                }
                primaryButton(title: "Passer le repos", symbol: "forward.fill") {
                    endRest(playSound: false)
                }
            }
        } else if let step = currentStep {
            VStack(spacing: 10) {
                if step.exercise.kind == .duration, step.exercise.isMaxEffort {
                    if stopwatchStart == nil && stopwatchAccumulated == 0 {
                        primaryButton(title: "Démarrer", symbol: "play.fill") {
                            stopwatchStart = .now
                            Haptics.impact(.medium)
                        }
                    } else {
                        primaryButton(title: "Stop : \(AppFormatters.clockDuration(seconds: stopwatchElapsed(now: .now)))", symbol: "stop.fill") {
                            completeStep()
                        }
                    }
                } else if step.exercise.kind == .duration {
                    primaryButton(
                        title: countdownEnd != nil ? "Pause" : (pausedRemaining != nil ? "Reprendre" : "Démarrer"),
                        symbol: countdownEnd != nil ? "pause.fill" : "play.fill"
                    ) {
                        toggleCountdown(total: step.exercise.clampedSeconds)
                    }
                } else {
                    primaryButton(title: "Fait : \(actualReps) \(step.exercise.displayName.lowercased())", symbol: "checkmark") {
                        completeStep()
                    }
                }

                HStack(spacing: 10) {
                    secondaryButton(title: "Précédent", symbol: "backward.fill") {
                        goBack()
                    }
                    .disabled(done == 0)
                    .opacity(done == 0 ? 0.4 : 1)

                    secondaryButton(
                        title: step.exercise.kind == .duration ? "Terminer" : "Passer",
                        symbol: "forward.fill"
                    ) {
                        completeStep()
                    }
                }
            }
        }
    }

    /// Bouton principal : fond plein, texte blanc, toujours lisible.
    private func primaryButton(title: String, symbol: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(tint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// Bouton secondaire : fond gris système, texte en couleur principale.
    private func secondaryButton(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Logique

    private func load() {
        routine = habit.workoutRoutine(on: day)
        steps = habit.workoutSteps(on: day)
        done = habit.isCompleted(on: day) ? steps.count : habit.workoutDone(on: day)
        resetStepState()
        UIApplication.shared.isIdleTimerDisabled = true
        updateActivity()
    }

    /// Écran verrouillé et Dynamic Island : exercice en cours, repos.
    private func updateActivity() {
        guard !steps.isEmpty else { return }
        if isFinished {
            WorkoutActivityManager.end(habitID: habit.id)
        } else {
            WorkoutActivityManager.show(
                for: habit,
                day: day,
                restEndsAt: isResting ? countdownEnd : nil
            )
        }
    }

    private func amountText(_ exercise: WorkoutExercise) -> String {
        if exercise.isMaxEffort {
            return exercise.clampedSets > 1 ? "\(exercise.clampedSets) × max" : "max"
        }
        let amount =
            exercise.kind == .reps
            ? "\(exercise.clampedReps) rép."
            : WorkoutExercise.durationLabel(exercise.clampedSeconds)
        return exercise.clampedSets > 1 ? "\(exercise.clampedSets) × \(amount)" : amount
    }

    private func resetStepState() {
        countdownEnd = nil
        pausedRemaining = nil
        stopwatchStart = nil
        stopwatchAccumulated = 0
        if let currentStep {
            actualReps =
                currentStep.exercise.isMaxEffort
                ? record(for: currentStep.exercise)
                : currentStep.exercise.clampedReps
        }
    }

    private func remainingSeconds(total: Int, now: Date) -> Int {
        if let countdownEnd {
            return max(0, Int(countdownEnd.timeIntervalSince(now).rounded(.up)))
        }
        return pausedRemaining ?? total
    }

    private func toggleCountdown(total: Int) {
        if let countdownEnd {
            pausedRemaining = max(0, Int(countdownEnd.timeIntervalSinceNow.rounded(.up)))
            self.countdownEnd = nil
            Haptics.selection()
        } else {
            let remaining = pausedRemaining ?? total
            countdownEnd = Date.now.addingTimeInterval(TimeInterval(remaining))
            pausedRemaining = nil
            Haptics.impact(.medium)
        }
    }

    private func waitForCountdown() async {
        guard let end = countdownEnd else { return }
        let delay = end.timeIntervalSinceNow
        if delay > 0 {
            try? await Task.sleep(for: .seconds(delay))
        }
        guard !Task.isCancelled, countdownEnd == end else { return }
        if isResting {
            endRest(playSound: true)
        } else {
            playSignal()
            completeStep()
        }
    }

    /// Valeur réellement faite : répétitions ajustées, ou secondes tenues.
    private func performedValue(for step: WorkoutStep) -> Int {
        switch step.exercise.kind {
        case .reps:
            return actualReps
        case .duration where step.exercise.isMaxEffort:
            return stopwatchElapsed(now: .now)
        case .duration:
            let total = step.exercise.clampedSeconds
            let remaining = remainingSeconds(total: total, now: .now)
            let started = countdownEnd != nil || pausedRemaining != nil
            // Terminé sans lancer le chrono : on considère l'exercice fait.
            return started ? total - remaining : total
        }
    }

    private func completeStep() {
        guard let step = currentStep else { return }
        let value = performedValue(for: step)
        let target = done + 1
        guard save(target, value: value) else { return }
        if target < steps.count, habit.clampedRestSeconds > 0 {
            startRest()
        } else {
            resetStepState()
        }
    }

    private func goBack() {
        isResting = false
        guard save(done - 1, value: nil) else { return }
        resetStepState()
    }

    private func startRest() {
        isResting = true
        pausedRemaining = nil
        countdownEnd = Date.now.addingTimeInterval(TimeInterval(habit.clampedRestSeconds))
    }

    private func extendRest(by seconds: Int) {
        guard let end = countdownEnd else { return }
        countdownEnd = end.addingTimeInterval(TimeInterval(seconds))
        Haptics.selection()
    }

    private func endRest(playSound: Bool) {
        if playSound { playSignal() }
        withAnimation(.snappy(duration: 0.3)) {
            isResting = false
        }
        resetStepState()
    }

    /// Son court + vibration, audible même écran verrouillé sous le pouce.
    private func playSignal() {
        AudioServicesPlayAlertSound(SystemSoundID(1005))
        Haptics.success()
    }

    @discardableResult
    private func save(_ value: Int, value performed: Int?) -> Bool {
        let target = min(max(value, 0), steps.count)
        do {
            let finished = try HabitService(context: context)
                .setWorkoutProgress(target, for: habit, on: day, value: performed)
            withAnimation(.snappy(duration: 0.3)) {
                done = target
            }
            if finished || target == steps.count {
                countdownEnd = nil
                isResting = false
                Haptics.success()
            } else {
                Haptics.impact(.light)
            }
            if habit.reminderEnabled {
                Task { await NotificationService.shared.schedule(for: habit) }
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
            return false
        }
    }

    private func handleIncrease(accept: Bool) {
        guard let routine else { return }
        do {
            let service = HabitService(context: context)
            if accept {
                try service.applyWorkoutIncrease(for: habit, routineID: routine.id)
                self.routine = habit.workoutRoutines.first { $0.id == routine.id }
                Haptics.success()
            } else {
                try service.postponeWorkoutIncrease(for: habit)
                Haptics.selection()
            }
            withAnimation { increaseHandled = true }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
