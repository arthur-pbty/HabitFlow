import SwiftUI

struct WeekdaySelector: View {
    @Binding var selection: Set<Weekday>

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Weekday.mondayFirst) { day in
                let isSelected = selection.contains(day)
                Button {
                    if isSelected {
                        selection.remove(day)
                    } else {
                        selection.insert(day)
                    }
                    Haptics.selection()
                } label: {
                    Text(day.letter)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .frame(width: 38, height: 38)
                        .background(
                            Circle()
                                .fill(isSelected ? Color.accentColor : Color(uiColor: .tertiarySystemFill))
                        )
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct ColorPalettePicker: View {
    @Binding var selectedHex: String

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 10),
        count: 5
    )

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(HabitColor.palette) { color in
                let isSelected = selectedHex.caseInsensitiveCompare(color.hex) == .orderedSame
                Button {
                    selectedHex = color.hex
                    Haptics.selection()
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(hex: color.hex))
                            .frame(width: 32, height: 32)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(color.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

struct SymbolPickerView: View {
    @Binding var selectedSymbol: String
    @Environment(\.dismiss) private var dismiss

    private let symbols: [String] = [
        "figure.walk", "figure.run", "dumbbell.fill", "bicycle", "figure.yoga",
        "drop.fill", "cup.and.saucer.fill", "fork.knife", "carrot.fill", "leaf.fill",
        "bed.double.fill", "moon.zzz.fill", "sun.max.fill", "heart.fill", "lungs.fill",
        "brain.head.profile", "book.fill", "graduationcap.fill", "pencil.line", "text.book.closed.fill",
        "pills.fill", "cross.case.fill", "stethoscope", "face.smiling", "hands.sparkles.fill",
        "music.note", "paintbrush.fill", "camera.fill", "phone.down.fill", "wallet.pass.fill",
        "banknote.fill", "cart.fill", "house.fill", "person.2.fill", "envelope.fill",
        "checkmark.seal.fill", "target", "flame.fill", "star.fill", "sparkles",
        "clock.fill", "calendar", "key.fill", "shield.fill", "recycle",
        "car.fill", "shower.fill", "sofa.fill", "tray.fill", "square.grid.2x2.fill"
    ]

    private let columns = [GridItem(.adaptive(minimum: 54, maximum: 64), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(symbols, id: \.self) { symbol in
                        let isSelected = symbol == selectedSymbol
                        Button {
                            selectedSymbol = symbol
                            Haptics.selection()
                            dismiss()
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 22, weight: .regular))
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .frame(width: 52, height: 52)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(isSelected ? Color.accentColor : Color(uiColor: .tertiarySystemFill))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(symbol)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(16)
            }
            .background(Design.background)
            .navigationTitle("Choisir une icône")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
