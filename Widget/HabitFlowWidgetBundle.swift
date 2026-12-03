import SwiftUI
import WidgetKit

@main
struct HabitFlowWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WeekWidget()
        StreakWidget()
        WorkoutWidget()
        HabitTimerLiveActivity()
        WorkoutLiveActivity()
    }
}
