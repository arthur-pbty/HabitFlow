import SwiftUI
import WidgetKit

@main
struct HabitFlowWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WeekWidget()
        StreakWidget()
        SingleHabitWidget()
        WorkoutWidget()
        HabitTimerLiveActivity()
        WorkoutLiveActivity()
        if #available(iOS 18.0, *) {
            NextHabitControl()
            StartWorkoutControl()
        }
    }
}
