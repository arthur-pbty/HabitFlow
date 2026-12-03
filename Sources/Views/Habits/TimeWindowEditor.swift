import SwiftUI

/// Réglage du créneau horaire dans l'éditeur d'habitude : « avant », « après »
/// ou « entre » deux heures.
struct TimeWindowEditor: View {
    @Binding var window: HabitTimeWindow?

    private enum Kind: Hashable {
        case before, after, between
    }

    var body: some View {
        Toggle("Créneau horaire", isOn: enabledBinding)

        if let window {
            Picker("Valider", selection: kindBinding(for: window)) {
                Text("Avant").tag(Kind.before)
                Text("Après").tag(Kind.after)
                Text("Entre").tag(Kind.between)
            }
            .pickerStyle(.segmented)

            if kind(of: window) != .before {
                DatePicker("À partir de", selection: timeBinding(start: true), displayedComponents: .hourAndMinute)
            }
            if kind(of: window) != .after {
                DatePicker(
                    kind(of: window) == .before ? "Avant" : "Jusqu'à",
                    selection: timeBinding(start: false),
                    displayedComponents: .hourAndMinute
                )
            }
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { window != nil },
            set: { window = $0 ? (window ?? .morning) : nil }
        )
    }

    private func kind(of window: HabitTimeWindow) -> Kind {
        if window.startMinutes == 0 { return .before }
        if window.endMinutes == HabitTimeWindow.minutesPerDay { return .after }
        return .between
    }

    private func kindBinding(for current: HabitTimeWindow) -> Binding<Kind> {
        Binding(
            get: { kind(of: current) },
            set: { newKind in
                let day = HabitTimeWindow.minutesPerDay
                let start = current.startMinutes == 0 ? 6 * 60 : current.startMinutes
                let end = current.endMinutes == day ? 8 * 60 : current.endMinutes
                switch newKind {
                case .before:
                    window = HabitTimeWindow(startMinutes: 0, endMinutes: end)
                case .after:
                    window = HabitTimeWindow(startMinutes: current.startMinutes == 0 ? 18 * 60 : start, endMinutes: day)
                case .between:
                    window = HabitTimeWindow(startMinutes: start, endMinutes: max(end, start + 60))
                }
            }
        )
    }

    private func timeBinding(start: Bool) -> Binding<Date> {
        let calendar = Calendar.habitFlow
        let midnight = calendar.startOfDay(for: .now)
        return Binding(
            get: {
                let minutes = start ? (window?.startMinutes ?? 0) : (window?.endMinutes ?? 0)
                return calendar.date(byAdding: .minute, value: minutes, to: midnight) ?? midnight
            },
            set: { date in
                guard let current = window else { return }
                let minutes = HabitTimeWindow.minutes(of: date, calendar: calendar)
                window =
                    start
                    ? HabitTimeWindow(startMinutes: minutes, endMinutes: current.endMinutes)
                    : HabitTimeWindow(startMinutes: current.startMinutes, endMinutes: max(minutes, 1))
            }
        )
    }
}
