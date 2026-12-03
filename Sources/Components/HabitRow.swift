import SwiftUI

struct HabitRow: View {
    let habit: Habit
    let isCompleted: Bool
    var showsSchedule: Bool = true
    var now: Date = .now
    var onToggle: () -> Void

    private var tint: Color { Color(hex: habit.colorHex) }

    var body: some View {
        HStack(spacing: 12) {
            HabitIcon(
                symbolName: habit.symbolName,
                letter: habit.displayLetter,
                color: tint
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(habit.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)

                if showsSchedule {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Button(action: onToggle) {
                Group {
                    if habit.completionMode == .quantity, !isCompleted {
                        ZStack {
                            Circle()
                                .stroke(Color.secondary.opacity(0.3), lineWidth: 2.5)
                            Circle()
                                .trim(from: 0, to: quantityFraction)
                                .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(tint)
                        }
                        .frame(width: 25, height: 25)
                        .animation(.snappy(duration: 0.25), value: quantityFraction)
                    } else {
                        Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 27, weight: .regular))
                            .foregroundStyle(isCompleted ? tint : Color.secondary.opacity(0.55))
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isCompleted)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityAction)
            .accessibilityAddTraits(isCompleted ? .isSelected : [])
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }

    private var quantityFraction: Double {
        QuantityMath.fraction(
            amount: habit.quantity(on: now),
            goal: habit.dailyQuantityGoal
        )
    }

    private var accessibilityAction: String {
        if isCompleted { return "Annuler la validation de \(habit.name)" }
        if habit.completionMode == .quantity {
            return "Ajouter \(habit.effectiveQuantityStep) \(habit.displayQuantityUnit) à \(habit.name)"
        }
        return "Valider \(habit.name)"
    }

    private var subtitle: String {
        var parts: [String] = []
        if habit.isPaused {
            parts.append("En pause")
        } else {
            parts.append(habit.scheduleDescription)
        }
        if !habit.isPaused {
            if habit.frequency.usesPeriodTarget {
                let count = habit.periodCompletionCount(containing: now)
                parts.append(
                    "\(count)/\(habit.effectivePeriodTarget) \(periodLabel)"
                )
            } else if habit.clampedDailyTarget > 1, habit.completionMode != .quantity {
                parts.append(
                    "\(habit.completionCount(on: now))/\(habit.clampedDailyTarget) aujourd'hui"
                )
            }
            if habit.completionMode == .quantity {
                parts.append(
                    QuantityMath.label(
                        amount: habit.quantity(on: now),
                        goal: habit.dailyQuantityGoal,
                        unit: habit.displayQuantityUnit
                    )
                )
            }
            if habit.completionMode == .timer {
                let goal = AppFormatters.compactDuration(
                    seconds: habit.effectiveTimerGoalSeconds
                )
                let elapsed = habit.timerSeconds(on: now, now: now)
                if elapsed > 0 {
                    var duration = "\(AppFormatters.compactDuration(seconds: elapsed)) / \(goal)"
                    if habit.timerRunningSince != nil {
                        duration += " · en cours"
                    }
                    parts.append(duration)
                } else {
                    parts.append(goal)
                }
            }
        }
        if !habit.goal.isEmpty, parts.count == 1 {
            parts.append(habit.goal)
        }
        return parts.joined(separator: " · ")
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
