import SwiftData
import SwiftUI

struct CalendarDaySummary: Equatable {
    var expected: Int = 0
    var completed: Int = 0

    var isComplete: Bool {
        completed > 0 && (expected == 0 || completed >= expected)
    }

    var isPartial: Bool {
        completed > 0 && expected > 0 && completed < expected
    }

    var hasActivity: Bool {
        expected > 0 || completed > 0
    }

    var fraction: Double {
        guard expected > 0 else { return completed > 0 ? 1 : 0 }
        return min(1, Double(completed) / Double(expected))
    }
}

struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @State private var model = CalendarViewModel()
    @State private var errorMessage: String?
    @State private var showingError = false

    private var calendar: Calendar { .habitFlow }

    private var selectedHabits: [Habit] {
        let engine = SchedulingEngine(calendar: calendar)
        let day = calendar.startOfDay(for: model.selectedDate)
        return habits.filter { habit in
            let due = engine.isDue(habit.snapshot, on: day, now: model.now)
            return due || habit.isCompleted(on: day, calendar: calendar)
        }
    }

    /// Une seule passe de calcul pour les 42 cellules affichées.
    private var summaries: [Date: CalendarDaySummary] {
        let engine = SchedulingEngine(calendar: calendar)
        let snapshots = habits.map(\.snapshot)
        let today = calendar.startOfDay(for: model.now)
        var result: [Date: CalendarDaySummary] = [:]

        for day in model.days.map(\.date) {
            guard day <= today else {
                result[day] = CalendarDaySummary()
                continue
            }

            var expected = 0
            var completed = 0

            for snapshot in snapshots {
                if engine.isDue(snapshot, on: day, now: model.now) {
                    expected +=
                        snapshot.frequency.usesPeriodTarget
                        ? 1
                        : snapshot.clampedDailyTarget
                }
                let count = snapshot.completionCount(on: day)
                if count > 0 {
                    completed +=
                        snapshot.frequency.usesPeriodTarget
                        ? 1
                        : min(count, snapshot.clampedDailyTarget)
                }
            }

            result[day] = CalendarDaySummary(expected: expected, completed: completed)
        }
        return result
    }

    var body: some View {
        let summaryMap = summaries

        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                calendarCard(summaryMap: summaryMap)
                selectedDaySection(summaryMap: summaryMap)
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, Spacing.xxs)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Calendrier")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Aujourd'hui") {
                    model.goToToday()
                }
                .font(.hfSupporting)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.refresh(now: .now)
            }
        }
        .alert("Une erreur est survenue", isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Réessayez dans un instant.")
        }
    }

    // MARK: - Calendrier

    private func calendarCard(summaryMap: [Date: CalendarDaySummary]) -> some View {
        VStack(spacing: Spacing.s) {
            HStack {
                Button {
                    model.moveMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.hfLabel)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Mois précédent")

                Spacer()

                Text(model.monthTitle)
                    .font(.hfCardTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer()

                Button {
                    model.moveMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.hfLabel)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Mois suivant")
            }

            HStack(spacing: 4) {
                ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.hfFootnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7),
                spacing: 5
            ) {
                ForEach(model.days) { day in
                    dayCell(day, summary: summaryMap[day.date] ?? CalendarDaySummary())
                }
            }
        }
        .cardBackground()
    }

    private func dayCell(_ day: CalendarDay, summary: CalendarDaySummary) -> some View {
        let isSelected = calendar.isDate(day.date, inSameDayAs: model.selectedDate)
        let fill = fillColor(for: day, summary: summary)
        let textColor = textColor(for: day, summary: summary)

        return Button {
            model.select(day.date)
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day.date))")
                    .font(.callout.weight(day.isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(textColor)

                Circle()
                    .fill(summary.hasActivity ? textColor.opacity(0.75) : .clear)
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .background(
                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                    .fill(fill)
            )
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.85), lineWidth: 2)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
            .opacity(day.isInDisplayedMonth ? 1 : 0.4)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(accessibilityLabel(for: day, summary: summary))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func fillColor(for day: CalendarDay, summary: CalendarDaySummary) -> Color {
        if day.isFuture { return .clear }
        if summary.isComplete { return .accentColor }
        if summary.isPartial { return Color.accentColor.opacity(0.22) }
        if summary.expected > 0 { return Palette.sunken }
        return .clear
    }

    private func textColor(for day: CalendarDay, summary: CalendarDaySummary) -> Color {
        if summary.isComplete { return Palette.onAccent }
        if day.isFuture { return .secondary.opacity(0.55) }
        return .primary
    }

    private func accessibilityLabel(for day: CalendarDay, summary: CalendarDaySummary) -> String {
        let date = AppFormatters.fullDate(day.date)
        if day.isFuture { return "\(date), journée à venir" }
        if summary.expected == 0 {
            return "\(date), aucune habitude prévue"
        }
        return "\(date), \(summary.completed) validée\(summary.completed > 1 ? "s" : "") sur \(summary.expected) prévue\(summary.expected > 1 ? "s" : "")"
    }

    // MARK: - Détail du jour

    private func selectedDaySection(summaryMap: [Date: CalendarDaySummary]) -> some View {
        let summary = summaryMap[calendar.startOfDay(for: model.selectedDate)] ?? CalendarDaySummary()

        return VStack(alignment: .leading, spacing: Design.headerSpacing) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(AppFormatters.relativeDay(model.selectedDate, calendar: calendar, now: model.now))
                    .font(.hfSectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(AppFormatters.fullDate(model.selectedDate))
                    .font(.hfSupporting)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            if habits.isEmpty {
                EmptyStateView(
                    symbol: "calendar.badge.plus",
                    title: "Aucune habitude",
                    message: "Ajoutez une habitude pour commencer à remplir votre calendrier."
                )
            } else if selectedHabits.isEmpty {
                EmptyStateView(
                    symbol: model.isFuture(model.selectedDate) ? "clock" : "checkmark.circle",
                    title: model.isFuture(model.selectedDate) ? "Journée à venir" : "Rien de prévu",
                    message: model.isFuture(model.selectedDate)
                        ? "Cette journée n'est pas encore arrivée. Les habitudes prévues apparaîtront ici."
                        : "Aucune habitude n'était prévue ou validée ce jour-là."
                )
            } else {
                daySummaryCard(summary: summary)

                VStack(spacing: 0) {
                    ForEach(Array(selectedHabits.enumerated()), id: \.element.id) { index, habit in
                        calendarHabitRow(habit)
                        if index < selectedHabits.count - 1 {
                            Rectangle()
                                .fill(Palette.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, 52)
                        }
                    }
                }
                .cardBackground(padding: Spacing.s)
            }
        }
    }

    private func daySummaryCard(summary: CalendarDaySummary) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                Text(
                    summary.expected > 0
                        ? "\(summary.completed) sur \(summary.expected) validée\(summary.completed > 1 ? "s" : "")"
                        : "\(summary.completed) validation\(summary.completed > 1 ? "s" : "")"
                )
                .font(.hfSupporting.weight(.medium))
                .monospacedDigit()
                Spacer()
                if summary.expected > 0 {
                    Text(AppFormatters.percentage(summary.fraction))
                        .font(.hfCaption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            if summary.expected > 0 {
                ProgressBar(progress: summary.fraction)
            }
        }
        .cardBackground()
        .accessibilityElement(children: .combine)
    }

    private func calendarHabitRow(_ habit: Habit) -> some View {
        let completed = habit.isCompleted(on: model.selectedDate, calendar: calendar)
        let future = model.isFuture(model.selectedDate)

        return HStack(spacing: Spacing.s) {
            HabitIcon(
                symbolName: habit.symbolName,
                letter: habit.displayLetter,
                color: Color(hex: habit.colorHex),
                size: 40
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.hfRowTitle)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(habit.scheduleDescription)
                    if habit.frequency.usesPeriodTarget {
                        Text("·")
                        Text(
                            "\(habit.periodCompletionCount(containing: model.selectedDate, calendar: calendar))/\(habit.effectivePeriodTarget) \(habit.periodLabel)"
                        )
                    } else if habit.clampedDailyTarget > 1 {
                        Text("·")
                        Text("\(habit.completionCount(on: model.selectedDate, calendar: calendar))/\(habit.clampedDailyTarget)")
                    }
                    if habit.completionMode == .timer {
                        Text("·")
                        Image(systemName: "stopwatch")
                        Text(AppFormatters.compactDuration(seconds: habit.effectiveTimerGoalSeconds))
                    }
                }
                .font(.hfCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                toggle(habit)
            } label: {
                Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 28))
                    .foregroundStyle(completed ? AnyShapeStyle(Color(hex: habit.colorHex)) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Design.minTapSize, height: Design.minTapSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .disabled(future)
            .accessibilityLabel(completed ? "Annuler la validation de \(habit.name)" : "Valider \(habit.name)")
        }
        .padding(.vertical, Spacing.xxs)
    }

    private func toggle(_ habit: Habit) {
        do {
            let completed = try HabitService(context: context)
                .toggleCompletion(for: habit, on: model.selectedDate)
            if completed {
                Haptics.success()
            } else {
                Haptics.impact(.light)
            }
            model.refresh(now: .now)
            refreshNotifications(for: habit)
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            Haptics.warning()
        }
    }

    private func refreshNotifications(for habit: Habit) {
        guard habit.reminderEnabled, !habit.isPaused else { return }
        Task { await NotificationService.shared.schedule(for: habit) }
    }
}
