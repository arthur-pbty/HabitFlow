import Foundation
import Observation

struct CalendarDay: Identifiable, Hashable {
    let date: Date
    let isInDisplayedMonth: Bool
    let isToday: Bool
    let isFuture: Bool
    var id: Date { date }
}

@MainActor
@Observable
final class CalendarViewModel {
    var displayedMonth: Date
    var selectedDate: Date
    var now: Date

    @ObservationIgnored private let calendar: Calendar

    init(now: Date = .now, calendar: Calendar = .habitFlow) {
        self.calendar = calendar
        self.now = now
        let today = calendar.startOfDay(for: now)
        self.selectedDate = today
        self.displayedMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
    }

    var monthTitle: String {
        AppFormatters.monthYear(displayedMonth)
    }

    var weekdaySymbols: [String] {
        ["L", "M", "M", "J", "V", "S", "D"]
    }

    var days: [CalendarDay] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth) else {
            return []
        }

        let monthStart = calendar.startOfDay(for: monthInterval.start)
        let weekday = calendar.component(.weekday, from: monthStart)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        guard let gridStart = calendar.date(byAdding: .day, value: -offset, to: monthStart) else {
            return []
        }

        let today = calendar.startOfDay(for: now)

        return (0..<42).compactMap { index in
            guard let date = calendar.date(byAdding: .day, value: index, to: gridStart) else {
                return nil
            }
            let day = calendar.startOfDay(for: date)
            return CalendarDay(
                date: day,
                isInDisplayedMonth: calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month),
                isToday: calendar.isDate(day, inSameDayAs: today),
                isFuture: day > today
            )
        }
    }

    func moveMonth(by value: Int) {
        guard let target = calendar.date(byAdding: .month, value: value, to: displayedMonth),
              let interval = calendar.dateInterval(of: .month, for: target)
        else { return }
        let newMonth = calendar.startOfDay(for: interval.start)
        displayedMonth = newMonth
        selectedDate = newMonth
    }

    func select(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        selectedDate = day
        if !calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month) {
            displayedMonth = calendar.dateInterval(of: .month, for: day)?.start ?? day
        }
        Haptics.selection()
    }

    func goToToday() {
        let today = calendar.startOfDay(for: now)
        selectedDate = today
        displayedMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        Haptics.selection()
    }

    func refresh(now: Date = .now) {
        self.now = now
    }

    func isFuture(_ date: Date) -> Bool {
        calendar.startOfDay(for: date) > calendar.startOfDay(for: now)
    }
}
