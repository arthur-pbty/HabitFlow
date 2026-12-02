import SwiftUI

struct HabitRow: View {
    let habit: Habit
    let isCompleted: Bool
    var showsSchedule: Bool = true
    var onToggle: () -> Void

    private var tint: Color { Color(hex: habit.colorHex) }

    var body: some View {
        HStack(spacing: 12) {
            HabitIcon(symbolName: habit.symbolName, color: tint)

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
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 27, weight: .regular))
                    .foregroundStyle(isCompleted ? tint : Color.secondary.opacity(0.55))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isCompleted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCompleted ? "Marquer \(habit.name) comme non terminée" : "Marquer \(habit.name) comme terminée")
            .accessibilityAddTraits(isCompleted ? .isSelected : [])
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }

    private var subtitle: String {
        var parts: [String] = []
        if habit.isPaused {
            parts.append("En pause")
        } else {
            parts.append(habit.scheduleDescription)
        }
        if habit.frequency == .weekly, !habit.isPaused {
            parts.append("\(habit.completionsThisWeek())/\(habit.timesPerWeek) cette semaine")
        }
        if !habit.goal.isEmpty, parts.count == 1 {
            parts.append(habit.goal)
        }
        return parts.joined(separator: " · ")
    }
}
