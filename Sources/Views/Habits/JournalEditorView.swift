import SwiftData
import SwiftUI

/// Note et humeur associées à la validation d'une journée.
struct JournalEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let habit: Habit
    let day: Date

    @State private var note = ""
    @State private var mood: JournalMood?
    @State private var errorMessage: String?
    @FocusState private var isNoteFocused: Bool

    private var hasCompletion: Bool {
        HabitService(context: context).latestCompletion(for: habit, on: day) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 6) {
                        ForEach(JournalMood.allCases) { option in
                            Button {
                                mood = mood == option ? nil : option
                                Haptics.selection()
                            } label: {
                                VStack(spacing: 4) {
                                    Text(option.emoji)
                                        .font(.system(size: 30))
                                        .scaleEffect(mood == option ? 1.15 : 1)
                                        .opacity(mood == nil || mood == option ? 1 : 0.4)
                                    Text(option.title)
                                        .font(.hfFootnote)
                                        .foregroundStyle(mood == option ? .primary : .secondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .frame(minHeight: Design.minTapSize)
                                .background(
                                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                                        .fill(mood == option ? Color(hex: habit.colorHex).opacity(0.15) : .clear)
                                )
                            }
                            .buttonStyle(.pressable)
                            .accessibilityLabel(option.title)
                            .accessibilityAddTraits(mood == option ? .isSelected : [])
                        }
                    }
                    .motion(Motion.quick, value: mood)
                } header: {
                    Text("Humeur")
                }

                Section {
                    TextField("Comment s'est passée cette habitude ?", text: $note, axis: .vertical)
                        .lineLimit(4...10)
                        .focused($isNoteFocused)
                } header: {
                    Text("Note")
                } footer: {
                    if !hasCompletion {
                        Text("Validez d'abord l'habitude ce jour-là pour écrire dans le journal.")
                    } else {
                        Text("La note reste sur cet iPhone et apparaît dans l'historique de l'habitude.")
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Palette.warning)
                            .font(.hfSupporting)
                    }
                }
            }
            .themedList()
            .navigationTitle(AppFormatters.relativeDay(day, calendar: .habitFlow, now: .now))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }
                        .fontWeight(.semibold)
                        .disabled(!hasCompletion)
                }
            }
            .onAppear(perform: load)
        }
        .presentationDetents([.medium, .large])
    }

    private func load() {
        let service = HabitService(context: context)
        let entry =
            service.journalCompletion(for: habit, on: day)
            ?? service.latestCompletion(for: habit, on: day)
        note = entry?.note ?? ""
        mood = entry?.mood
    }

    private func save() {
        do {
            try HabitService(context: context).updateJournal(
                for: habit,
                on: day,
                note: note,
                mood: mood
            )
            Haptics.success()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
        }
    }
}
