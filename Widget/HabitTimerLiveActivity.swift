import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

struct HabitTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: HabitTimerAttributes.self) { context in
            HabitTimerLockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    timerIcon(context: context)
                        .font(.title3)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: timerRange(context: context), countsDown: false)
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(context.attributes.habitName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        ProgressView(
                            timerInterval: timerRange(context: context),
                            countsDown: false
                        )
                        .tint(Color(widgetHex: context.attributes.colorHex))
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                timerIcon(context: context)
                    .padding(.leading, 2)
            } compactTrailing: {
                Text(timerInterval: timerRange(context: context), countsDown: false)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Color(widgetHex: context.attributes.colorHex))
                    .padding(.trailing, 2)
            } minimal: {
                timerIcon(context: context)
            }
            .keylineTint(Color(widgetHex: context.attributes.colorHex))
        }
    }

    private func timerIcon(context: ActivityViewContext<HabitTimerAttributes>) -> some View {
        Image(systemName: context.attributes.symbolName)
            .foregroundStyle(Color(widgetHex: context.attributes.colorHex))
    }

    private func timerRange(
        context: ActivityViewContext<HabitTimerAttributes>
    ) -> ClosedRange<Date> {
        let start = context.state.startedAt
        let end = start.addingTimeInterval(Double(max(1, context.state.goalSeconds)))
        return start...end
    }

}

private struct HabitTimerLockScreenView: View {
    let context: ActivityViewContext<HabitTimerAttributes>

    private var tint: Color { Color(widgetHex: context.attributes.colorHex) }

    private var progress: Double {
        let goal = max(1, context.state.goalSeconds)
        return min(1, Double(context.state.elapsedSeconds) / Double(goal))
    }

    private var timerRange: ClosedRange<Date> {
        let start = context.state.startedAt
        let end = start.addingTimeInterval(Double(max(1, context.state.goalSeconds)))
        return start...end
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: context.attributes.symbolName)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(context.attributes.habitName)
                    .font(.headline)
                    .lineLimit(1)

                if context.state.isRunning {
                    Text(timerInterval: timerRange, countsDown: false)
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                } else {
                    Text(clock(context.state.elapsedSeconds))
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                }
            }
            Spacer(minLength: 8)

            ProgressView(value: progress)
                .progressViewStyle(.circular)
                .tint(tint)
                .frame(width: 38, height: 38)
        }
        .padding(16)
        .activityBackgroundTint(Color(.systemBackground).opacity(0.9))
        .activitySystemActionForegroundColor(tint)
    }

    private func clock(_ seconds: Int) -> String {
        let value = max(0, seconds)
        let hours = value / 3_600
        let minutes = (value % 3_600) / 60
        let remaining = value % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remaining)
        }
        return String(format: "%d:%02d", minutes, remaining)
    }
}
