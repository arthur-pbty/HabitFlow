import SwiftUI

struct HabitRow: View {
    let habit: Habit
    let isCompleted: Bool
    var showsSchedule: Bool = true
    var now: Date = .now
    var onToggle: () -> Void

    private var tint: Color { Color(hex: habit.colorHex) }

    var body: some View {
        HStack(spacing: Spacing.s) {
            HabitIcon(
                symbolName: habit.symbolName,
                letter: habit.displayLetter,
                color: tint,
                size: 40
            )
            .opacity(isCompleted ? 0.6 : 1)

            VStack(alignment: .leading, spacing: 2) {
                // Une habitude faite passe au second plan : l'œil va vers
                // ce qui reste à faire.
                Text(habit.name)
                    .font(.hfRowTitle)
                    .foregroundStyle(isCompleted ? .secondary : .primary)
                    .lineLimit(2)

                if showsSchedule, let subtitle = detailLine {
                    Text(subtitle)
                        .font(.hfCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: Spacing.xs)

            Button(action: onToggle) {
                Group {
                    if habit.completionMode == .limit {
                        let exceeded = habit.isLimitExceeded(on: now)
                        ZStack {
                            Circle()
                                .stroke(Palette.sunken, lineWidth: 3)
                            Circle()
                                .trim(from: 0, to: min(1, quantityFraction))
                                .stroke(exceeded ? Palette.warning : tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: exceeded ? "exclamationmark" : "plus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(exceeded ? Palette.warning : tint)
                        }
                        .frame(width: 28, height: 28)
                        .motion(Motion.progress, value: quantityFraction)
                    } else if habit.completionMode == .quantity || habit.completionMode == .workout, !isCompleted {
                        ZStack {
                            Circle()
                                .stroke(Palette.sunken, lineWidth: 3)
                            Circle()
                                .trim(from: 0, to: quantityFraction)
                                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: habit.completionMode == .workout ? "play.fill" : "plus")
                                .font(.system(size: habit.completionMode == .workout ? 10 : 12, weight: .bold))
                                .foregroundStyle(tint)
                        }
                        .frame(width: 28, height: 28)
                        .motion(Motion.progress, value: quantityFraction)
                    } else {
                        Image(
                            systemName: habit.completionMode == .quit
                                ? (isCompleted ? "checkmark.shield.fill" : "shield")
                                : (isCompleted ? "checkmark.circle.fill" : "circle")
                        )
                        .font(.system(size: 28, weight: .regular))
                        .foregroundStyle(isCompleted ? AnyShapeStyle(tint) : AnyShapeStyle(.tertiary))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: isCompleted)
                    }
                }
                .frame(width: Design.minTapSize, height: Design.minTapSize)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(accessibilityAction)
            .accessibilityAddTraits(isCompleted ? .isSelected : [])
        }
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .contain)
    }

    private var quantityFraction: Double {
        if habit.completionMode == .workout {
            return WorkoutPlan.fraction(done: habit.workoutDone(on: now), exercises: habit.workoutSessionExercises(on: now))
        }
        if habit.completionMode == .limit {
            return QuantityMath.fraction(amount: habit.quantity(on: now), goal: habit.effectiveQuantityGoal)
        }
        return QuantityMath.fraction(
            amount: habit.quantity(on: now),
            goal: habit.dailyQuantityGoal
        )
    }

    private var accessibilityAction: String {
        if habit.completionMode == .limit {
            return "Ajouter \(habit.effectiveQuantityStep) \(habit.displayQuantityUnit) à \(habit.name)"
        }
        if habit.completionMode == .quit {
            return isCompleted ? "J'ai craqué pour \(habit.name)" : "Valider la journée sans \(habit.name)"
        }
        if isCompleted { return "Annuler la validation de \(habit.name)" }
        if habit.completionMode == .workout {
            return "Lancer la séance \(habit.name)"
        }
        if habit.completionMode == .quantity {
            return "Ajouter \(habit.effectiveQuantityStep) \(habit.displayQuantityUnit) à \(habit.name)"
        }
        return "Valider \(habit.name)"
    }

    private var detailLine: String? {
        let parts = [subtitle, timeWindowHint].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Créneau horaire, tant que l'habitude n'est pas faite.
    private var timeWindowHint: String? {
        guard !isCompleted, let window = habit.activeTimeWindow else { return nil }
        switch window.phase(at: now) {
        case .upcoming: return "à partir de \(HabitTimeWindow.format(window.startMinutes))"
        case .open: return window.label
        case .closed: return "créneau passé"
        }
    }

    /// Seulement ce qui aide à agir maintenant : l'avancement en cours.
    /// Le tableau de bord n'affiche que les habitudes du jour, la fréquence
    /// y serait redondante.
    private var subtitle: String? {
        if habit.isPaused { return "En pause" }
        switch habit.completionMode {
        case .quantity:
            return QuantityMath.label(
                amount: habit.quantity(on: now),
                goal: habit.dailyQuantityGoal,
                unit: habit.displayQuantityUnit
            )
        case .workout:
            if isCompleted { return nil }
            let done = habit.workoutDone(on: now)
            let routine = habit.workoutRoutine(on: now)
            let exercises = routine?.exercises ?? []
            let prefix = habit.workoutRoutines.count > 1 ? "\(routine?.displayName ?? "") · " : ""
            return done > 0
                ? "\(prefix)\(done)/\(habit.workoutStepCount(on: now)) étapes"
                : prefix + WorkoutPlan.summary(for: exercises)
        case .limit:
            return habit.limitLabel(on: now)
        case .quit:
            let days = habit.quitDays(now: now)
            if !isCompleted { return "Rechute aujourd'hui · on repart" }
            return days == 0 ? "Premier jour" : "\(days) j sans"
        case .timer:
            let goal = AppFormatters.compactDuration(seconds: habit.effectiveTimerGoalSeconds)
            let elapsed = habit.timerSeconds(on: now, now: now)
            guard elapsed > 0 else { return goal }
            let running = habit.timerRunningSince != nil ? " · en cours" : ""
            return "\(AppFormatters.compactDuration(seconds: elapsed)) / \(goal)\(running)"
        case .simple:
            if habit.frequency.usesPeriodTarget {
                return "\(habit.periodCompletionCount(containing: now))/\(habit.effectivePeriodTarget) \(periodLabel)"
            }
            if habit.clampedDailyTarget > 1 {
                return "\(habit.completionCount(on: now))/\(habit.clampedDailyTarget)"
            }
            return nil
        }
    }

    private var periodLabel: String {
        switch habit.frequency {
        case .weekly:
            return "cette semaine"
        case .everyNWeeks:
            return "sur ce cycle"
        case .monthly:
            return "ce mois-ci"
        case .daily, .specificDays:
            return "aujourd'hui"
        }
    }
}
