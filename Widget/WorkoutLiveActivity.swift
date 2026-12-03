import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Séance en cours sur l'écran verrouillé et dans le Dynamic Island.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            WorkoutLockScreenView(context: context)
        } dynamicIsland: { context in
            let tint = Color(widgetHex: context.attributes.colorHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("\(context.state.stepIndex + 1)/\(context.state.stepCount)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(tint)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let rest = context.state.restEndsAt, rest > .now {
                        Text(timerInterval: Date.now...rest, countsDown: true)
                            .font(.headline.monospacedDigit())
                            .multilineTextAlignment(.trailing)
                            .frame(width: 60)
                            .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.state.restEndsAt != nil ? "Repos · ensuite" : (context.state.detail.isEmpty ? "Maintenant" : context.state.detail))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("\(context.state.exerciseName) · \(context.state.amount)")
                                .font(.headline)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Button(intent: ToggleHabitWidgetIntent(habitID: context.attributes.habitID)) {
                            Label("Fait", systemImage: "checkmark")
                                .font(.subheadline.weight(.bold))
                        }
                        .tint(tint)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: context.attributes.symbolName)
                    .foregroundStyle(tint)
            } compactTrailing: {
                if let rest = context.state.restEndsAt, rest > .now {
                    Text(timerInterval: Date.now...rest, countsDown: true)
                        .font(.caption2.monospacedDigit())
                        .frame(width: 40)
                        .foregroundStyle(tint)
                } else {
                    Text("\(context.state.stepIndex + 1)/\(context.state.stepCount)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(tint)
                }
            } minimal: {
                Image(systemName: context.attributes.symbolName)
                    .foregroundStyle(tint)
            }
            .keylineTint(tint)
        }
    }
}

private struct WorkoutLockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    private var tint: Color { Color(widgetHex: context.attributes.colorHex) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: context.attributes.symbolName)
                    .foregroundStyle(tint)
                Text(context.attributes.habitName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text("Étape \(context.state.stepIndex + 1)/\(context.state.stepCount)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    if let rest = context.state.restEndsAt, rest > .now {
                        Text("Repos")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(timerInterval: Date.now...rest, countsDown: true)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(tint)
                        Text("Ensuite : \(context.state.exerciseName) · \(context.state.amount)")
                            .font(.subheadline)
                            .lineLimit(1)
                    } else {
                        if !context.state.detail.isEmpty {
                            Text(context.state.detail)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(context.state.exerciseName)
                            .font(.title2.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(context.state.amount)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(tint)
                    }
                }
                Spacer(minLength: 8)
                Button(intent: ToggleHabitWidgetIntent(habitID: context.attributes.habitID)) {
                    Image(systemName: "checkmark")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(tint, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Exercice fait")
            }

            ProgressView(value: Double(context.state.stepIndex), total: Double(max(context.state.stepCount, 1)))
                .tint(tint)
        }
        .padding(16)
        .activityBackgroundTint(Color(.systemBackground).opacity(0.9))
        .activitySystemActionForegroundColor(tint)
    }
}
