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
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(program.name)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text(program.level.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color(.tertiarySystemFill), in: Capsule())
                                }
                                Text(program.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(WorkoutPlan.summary(for: program.exercises))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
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
                                .font(.headline)
                            Spacer()
                            Text(exercise.compactLabel)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if let tip = WorkoutLibrary.tip(for: exercise.name) {
                            Text(tip)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(program.name)
        .safeAreaInset(edge: .bottom) {
            Button(action: onUse) {
                Text("Utiliser ce programme")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}
