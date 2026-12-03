import SwiftUI
import SwiftData
import UIKit

/// Séance guidée, plein écran : un exercice à la fois, avec un compte à
/// rebours pour les exercices en durée. La progression est enregistrée à
/// chaque étape, la séance peut donc être reprise plus tard dans la journée.
struct WorkoutSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let habit: Habit

    @State private var day = Calendar.habitFlow.startOfDay(for: .now)
    @State private var done = 0
    @State private var countdownEnd: Date?
    @State private var pausedRemaining: Int?
    @State private var errorMessage: String?

    private var steps: [WorkoutStep] { habit.workoutSteps }
    private var tint: Color { Color(hex: habit.colorHex) }
    private var isFinished: Bool { !steps.isEmpty && done >= steps.count }
    private var currentStep: WorkoutStep? { done < steps.count ? steps[done] : nil }
    private var nextStep: WorkoutStep? { done + 1 < steps.count ? steps[done + 1] : nil }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 20)
                .padding(.top, 12)

            Spacer(minLength: 16)

            if steps.isEmpty {
                Text("Aucun exercice dans cette séance.")
                    .foregroundStyle(.secondary)
            } else if isFinished {
                finishedView
            } else if let currentStep {
                stepView(currentStep)
            }

            Spacer(minLength: 16)

            if !isFinished, let currentStep {
                controls(for: currentStep)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
            } else {
                Button {
                    dismiss()
                } label: {
                    Text("Fermer")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .tint(tint)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .background(Design.background.ignoresSafeArea())
        .onAppear {
            done = habit.isCompleted(on: day) ? steps.count : habit.workoutDone(on: day)
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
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

    // MARK: - Sous-vues

    private var topBar: some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Fermer la séance")

                Spacer()

                Text(habit.name)
                    .font(.headline)
                    .lineLimit(1)

                Spacer()

                Text("\(min(done, steps.count))/\(steps.count)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
            }
            .foregroundStyle(.primary)

            ProgressView(value: Double(min(done, steps.count)), total: Double(max(steps.count, 1)))
                .tint(tint)
                .animation(.snappy, value: done)
        }
    }

    private func stepView(_ step: WorkoutStep) -> some View {
        VStack(spacing: 14) {
            if let setLabel = step.setLabel {
                Text(setLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
            }

            Text(step.exercise.displayName)
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 24)

            if step.exercise.kind == .reps {
                Text("\(step.exercise.clampedReps)")
                    .font(.system(size: 104, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                Text("répétitions")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                countdownView(for: step)
            }

            if let nextStep {
                Text("Ensuite : \(nextStep.exercise.displayName) \(nextStep.exercise.compactLabel)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 12)
            }
        }
        .id(step.index)
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
    }

    private func countdownView(for step: WorkoutStep) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let total = step.exercise.clampedSeconds
            let remaining = remainingSeconds(total: total, now: timeline.date)
            ZStack {
                Circle()
                    .stroke(tint.opacity(0.15), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: Double(remaining) / Double(max(total, 1)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.2), value: remaining)
                Text(AppFormatters.clockDuration(seconds: remaining))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 230, height: 230)
        }
    }

    private func controls(for step: WorkoutStep) -> some View {
        HStack(spacing: 12) {
            Button {
                goBack()
            } label: {
                Image(systemName: "backward.fill")
                    .frame(width: 54, height: 54)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 16))
            .tint(tint)
            .disabled(done == 0)
            .accessibilityLabel("Étape précédente")

            if step.exercise.kind == .duration {
                Button {
                    toggleCountdown(total: step.exercise.clampedSeconds)
                } label: {
                    Label(
                        countdownEnd != nil ? "Pause" : (pausedRemaining != nil ? "Reprendre" : "Démarrer"),
                        systemImage: countdownEnd != nil ? "pause.fill" : "play.fill"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .tint(tint)

                Button {
                    advance()
                } label: {
                    Image(systemName: "forward.fill")
                        .frame(width: 54, height: 54)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .tint(tint)
                .accessibilityLabel("Passer")
            } else {
                Button {
                    advance()
                } label: {
                    Label("Fait", systemImage: "checkmark")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .tint(tint)
            }
        }
    }

    private var finishedView: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 84))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: isFinished)
            Text("Séance terminée")
                .font(.largeTitle.weight(.bold))
            Text(WorkoutPlan.summary(for: habit.workoutExercises))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Actions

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
        advance()
    }

    private func resetCountdown() {
        countdownEnd = nil
        pausedRemaining = nil
    }

    private func advance() {
        resetCountdown()
        save(done + 1)
    }

    private func goBack() {
        resetCountdown()
        save(done - 1)
    }

    private func save(_ value: Int) {
        let target = min(max(value, 0), steps.count)
        do {
            let finished = try HabitService(context: context)
                .setWorkoutProgress(target, for: habit, on: day)
            withAnimation(.snappy(duration: 0.3)) {
                done = target
            }
            if finished || target == steps.count {
                Haptics.success()
            } else {
                Haptics.impact(.light)
            }
            LiveActivityManager.shared.sync(for: habit)
            if habit.reminderEnabled {
                Task { await NotificationService.shared.schedule(for: habit) }
            }
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
        }
    }
}
