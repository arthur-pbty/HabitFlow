import AudioToolbox
import SwiftUI
import SwiftData

/// Minuteur immersif en plein écran : grand anneau, commandes simples et
/// écran maintenu allumé pendant la session.
///
/// La vue s'appuie sur le même service que le détail d'une habitude. Elle ne
/// crée aucune donnée propre : temps, pauses et validations restent enregistrés
/// dans SwiftData et synchronisés avec la Live Activity.
struct TimerFocusView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let habit: Habit

    @State private var now = Date.now
    @State private var hasCelebrated = false

    private var calendar: Calendar { .habitFlow }
    private var tint: Color { Color(hex: habit.colorHex) }

    private var isRunning: Bool {
        habit.timerRunningSince != nil
    }

    private var todayCount: Int {
        habit.completionCount(on: now, calendar: calendar)
    }

    private var periodCount: Int {
        habit.periodCompletionCount(containing: now, calendar: calendar)
    }

    private var targetCount: Int {
        habit.effectivePeriodTarget
    }

    private var progressLabel: String {
        if habit.frequency.usesPeriodTarget {
            return "\(periodCount)/\(max(targetCount, periodCount)) validations \(habit.periodLabel)"
        }
        return "\(todayCount)/\(max(targetCount, todayCount)) validations aujourd'hui"
    }

    private var elapsedSeconds: Int {
        habit.timerSeconds(on: now, now: now, calendar: calendar)
    }

    private var goalSeconds: Int {
        max(1, habit.effectiveTimerGoalSeconds)
    }

    /// Temps total de la session en cours, pour un anneau stable au fil des
    /// validations.
    private var sessionSeconds: Int {
        max(elapsedSeconds, goalSeconds)
    }

    private var remainingSeconds: Int {
        max(0, goalSeconds - elapsedSeconds % goalSeconds)
    }

    private var progress: Double {
        guard goalSeconds > 0 else { return 0 }
        return min(1, Double(elapsedSeconds % goalSeconds) / Double(goalSeconds))
    }

    private var isComplete: Bool {
        habit.isTargetReached(on: now, calendar: calendar)
    }

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                topBar

                Spacer(minLength: 12)

                ring
                    .frame(maxWidth: 340)
                    .padding(.horizontal, 24)

                status
                    .padding(.top, 28)

                Spacer(minLength: 24)

                controls
                    .padding(.horizontal, 24)
                    .padding(.bottom, 36)
            }
        }
        .preferredColorScheme(.dark)
        .task(id: habit.timerRunningSince) {
            await runLoop()
        }
        .task {
            now = .now
            UIApplication.shared.isIdleTimerDisabled = isRunning
        }
        .onChange(of: isRunning) { _, running in
            UIApplication.shared.isIdleTimerDisabled = running && scenePhase == .active
        }
        .onChange(of: scenePhase) { _, phase in
            UIApplication.shared.isIdleTimerDisabled = isRunning && phase == .active
            if phase == .active { now = .now }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: isComplete) { _, complete in
            guard complete else {
                hasCelebrated = false
                return
            }
            guard !hasCelebrated else { return }
            hasCelebrated = true
            celebrate()
        }
    }

    // MARK: - Décor

    private var background: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            RadialGradient(
                colors: [
                    tint.opacity(isRunning ? 0.45 : 0.22),
                    Color.black.opacity(0.96)
                ],
                center: .center,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()

            LinearGradient(
                colors: [tint.opacity(0.16), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            HabitIcon(
                symbolName: habit.symbolName,
                letter: habit.displayLetter,
                color: tint,
                size: 44
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(isComplete ? "Objectif atteint" : "Minuteur immersif")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .accessibilityLabel("Fermer le minuteur")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    // MARK: - Anneau

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.08), lineWidth: 18)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(
                        colors: [tint.opacity(0.65), tint, .white.opacity(0.9)],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 18, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.45), value: progress)
                .shadow(color: tint.opacity(0.55), radius: 18)

            Circle()
                .fill(.white.opacity(0.04))
                .padding(30)

            VStack(spacing: 8) {
                Text(AppFormatters.clockDuration(seconds: remainingSeconds))
                    .font(.system(size: 64, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .contentTransition(.numericText(countsDown: true))

                Text("restant sur \(AppFormatters.compactDuration(seconds: goalSeconds))")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))

                if sessionSeconds > goalSeconds {
                    Text(
                        "Déjà \(AppFormatters.clockDuration(seconds: sessionSeconds - goalSeconds)) en plus"
                    )
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(42)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Temps restant")
        .accessibilityValue(AppFormatters.clockDuration(seconds: remainingSeconds))
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: - État

    private var status: some View {
        VStack(spacing: 10) {
            if isComplete {
                Label("Objectif atteint", systemImage: "checkmark.seal.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(tint)
                    .transition(.scale.combined(with: .opacity))
            } else {
                Label(statusLabel, systemImage: statusSymbol)
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
            }

            Text(progressLabel)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.55))
                .monospacedDigit()
        }
        .multilineTextAlignment(.center)
        .animation(.snappy, value: isComplete)
    }

    private var statusLabel: String {
        if isRunning { return "Session en cours" }
        return elapsedSeconds > 0 ? "Session en pause" : "Prêt à démarrer"
    }

    private var statusSymbol: String {
        if isRunning { return "waveform.path.ecg" }
        return elapsedSeconds > 0 ? "pause.circle" : "play.circle"
    }

    // MARK: - Commandes

    private var controls: some View {
        VStack(spacing: 16) {
            HStack(spacing: 18) {
                circleButton(symbol: "minus", label: "Retirer une minute") {
                    adjust(by: -60)
                }
                .disabled(!isRunning && elapsedSeconds == 0)

                Button(action: toggleTimer) {
                    ZStack {
                        Circle()
                            .fill(isComplete ? tint.opacity(0.25) : .white)
                            .frame(width: 88, height: 88)
                        Image(
                            systemName: isComplete
                                ? "checkmark"
                                : (isRunning ? "pause.fill" : "play.fill")
                        )
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(isComplete ? tint : .black)
                        .offset(x: isRunning ? 0 : 2)
                    }
                }
                .disabled(isComplete)
                .accessibilityLabel(isRunning ? "Mettre en pause" : "Démarrer le minuteur")

                circleButton(symbol: "plus", label: "Ajouter une minute") {
                    adjust(by: 60)
                }
                .disabled(isComplete)
            }

            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Label("Réduire", systemImage: "chevron.down")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                }
                .buttonStyle(.bordered)
                .tint(.white)

                Button {
                    focusOnHabit()
                } label: {
                    Label("Détail", systemImage: "info.circle")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                }
                .buttonStyle(.bordered)
                .tint(.white)
            }
            .foregroundStyle(.white)

            Text(
                isComplete
                    ? "La validation a été enregistrée. Vous pouvez réduire le minuteur et continuer votre journée."
                    : "L'écran reste allumé pendant la session. Le minuteur continue si vous réduisez cette vue."
            )
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.45))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func circleButton(
        symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 58, height: 58)
                .background(.white.opacity(0.1), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 1))
                .foregroundStyle(.white)
        }
        .accessibilityLabel(label)
    }

    // MARK: - Actions

    @MainActor
    private func runLoop() async {
        guard habit.timerRunningSince != nil else { return }

        while !Task.isCancelled, habit.timerRunningSince != nil {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { break }

            now = .now
            do {
                let reached = try HabitService(context: context)
                    .advanceTimerIfNeeded(for: habit, now: now)
                if reached, !hasCelebrated {
                    hasCelebrated = true
                    celebrate()
                }
                if habit.timerRunningSince == nil {
                    LiveActivityManager.shared.sync(for: habit)
                    refreshNotifications()
                }
            } catch {
                // Le prochain rafraîchissement retentera la sauvegarde sans
                // interrompre la session affichée.
            }
        }
    }

    private func toggleTimer() {
        do {
            let service = HabitService(context: context)
            if isRunning {
                try service.pauseTimer(for: habit, now: .now)
                Haptics.impact(.light)
            } else {
                try service.startTimer(for: habit, now: .now)
                Haptics.impact(.medium)
            }
            withAnimation(.snappy(duration: 0.25)) {
                now = .now
            }
            LiveActivityManager.shared.sync(for: habit)
            refreshNotifications()
        } catch {
            Haptics.warning()
        }
    }

    private func adjust(by seconds: Int) {
        do {
            try HabitService(context: context)
                .adjustTimer(for: habit, by: seconds, on: now, now: .now)
            withAnimation(.snappy(duration: 0.2)) {
                now = .now
            }
            Haptics.selection()
            refreshNotifications()
        } catch {
            Haptics.warning()
        }
    }

    /// Réduit le plein écran tout en laissant le minuteur actif.
    private func focusOnHabit() {
        let habit = habit
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            AppRouter.shared.open(habit: habit)
        }
    }

    private func celebrate() {
        Haptics.success()
        AudioServicesPlaySystemSound(1057)
    }

    private func refreshNotifications() {
        guard habit.reminderEnabled, !habit.isPaused else { return }
        let habit = habit
        Task { await NotificationService.shared.schedule(for: habit) }
    }
}
