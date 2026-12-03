import SwiftUI

/// Bibliothèque de modèles d'habitudes proposée à la création.
struct TemplatePickerView: View {
    @Environment(\.dismiss) private var dismiss

    let onSelect: (HabitTemplate) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(HabitTemplateLibrary.grouped) { group in
                    Section {
                        ForEach(group.templates) { template in
                            Button {
                                onSelect(template)
                                dismiss()
                            } label: {
                                TemplateRow(template: template)
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Label(group.category.title, systemImage: group.category.symbolName)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Design.background)
            .navigationTitle("Modèles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}

private struct TemplateRow: View {
    let template: HabitTemplate

    private var summary: String {
        var parts: [String] = []
        switch template.frequency {
        case .weekly:
            parts.append("\(template.timesPerWeek) fois par semaine")
        case .specificDays:
            parts.append(Weekday.compactDescription(of: template.weekdays))
        default:
            parts.append(template.frequency.shortTitle)
        }
        switch template.completionMode {
        case .timer:
            parts.append("\(template.timerMinutes) min")
        case .quantity:
            parts.append("\(template.quantityGoal) \(template.quantityUnit)")
        case .workout:
            parts.append(WorkoutPlan.summary(for: template.workoutExercises))
        case .limit:
            parts.append("max \(template.quantityGoal) \(template.quantityUnit)")
        case .simple, .quit:
            break
        }
        if template.healthMetric != .none {
            parts.append("Santé")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            HabitIcon(
                symbolName: template.symbolName,
                color: Color(hex: template.colorHex)
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(template.name)
                    .font(.body.weight(.medium))
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Image(systemName: "plus.circle.fill")
                .font(.title3)
                .foregroundStyle(Color(hex: template.colorHex))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }
}
