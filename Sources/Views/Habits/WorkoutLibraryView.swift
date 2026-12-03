import SwiftUI

/// Bibliothèque de programmes de séance tout prêts.
struct WorkoutLibraryView: View {
    @Environment(\.dismiss) private var dismiss

    var onSelect: (WorkoutProgram) -> Void

    @State private var previewing: WorkoutProgram?

    var body: some View {
        NavigationStack {
            List {
                ForEach(WorkoutLibrary.programs) { program in
                    Button {
                        previewing = program
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: program.symbolName)
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .frame(width: 32)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(program.name)
                                        .font(.hfCardTitle)
                                        .foregroundStyle(.primary)
                                    Pill(text: program.level.rawValue)
                                }
                                Text(program.summary)
                                    .font(.hfSupporting)
                                    .foregroundStyle(.secondary)
                                Text(WorkoutPlan.summary(for: program.exercises))
                                    .font(.hfCaption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .themedList()
            .navigationTitle("Programmes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .navigationDestination(item: $previewing) { program in
                WorkoutProgramDetailView(program: program) {
                    onSelect(program)
                    dismiss()
                }
            }
        }
    }
}

/// Détail d'un programme : exercices et conseils d'exécution.
private struct WorkoutProgramDetailView: View {
    let program: WorkoutProgram
    var onUse: () -> Void

    var body: some View {
        List {
            Section {
                Text(program.summary)
                    .foregroundStyle(.secondary)
            }
            Section("Exercices") {
                ForEach(program.exercises) { exercise in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(exercise.displayName)
                                .font(.hfCardTitle)
                            Spacer()
                            Text(exercise.compactLabel)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if let tip = WorkoutLibrary.tip(for: exercise.name) {
                            Text(tip)
                                .font(.hfSupporting)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .themedList()
        .navigationTitle(program.name)
        .safeAreaInset(edge: .bottom) {
            Button("Utiliser ce programme", action: onUse)
                .buttonStyle(.primary)
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xs)
        }
    }
}
