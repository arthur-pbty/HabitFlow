import SwiftUI
import SwiftData

struct HabitDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let habit: Habit

    @State private var now = Date.now
    @State private var showingEditor = false
    @State private var activeAlert: DetailAlert?
    @State private var isDeleted = false

    private var calendar: Calendar { .habitFlow }
    private var tint: Color { Color(hex: habit.colorHex) }

    private var stats: HabitStatistics {
        StatisticsCalculator().statistics(for: habit.snapshot, now: now)
    }

    private var isDueToday: Bool {
        !habit.isPaused && habit.isDue(on: now, now: now)
    }

    private var isCompletedToday: Bool {
        habit.isCompleted(on: now)
    }

    private var recentCompletions: [HabitCompletion] {
        habit.completions
            .filter { $0.day <= now }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        Group {
            if isDeleted {
                Color.clear
            } else {
                content
            }
        }
        .navigationTitle(habit.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingEditor = true
                } label: {
                    Image(systemName: "pencil")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Modifier l'habitude")
            }
        }
        .sheet(isPresented: $showingEditor) {
            HabitEditorView(habit: habit)
        }
        .alert(item: $activeAlert) { alert in
            switch alert {
            case .delete:
                Alert(
                    title: Text("Supprimer cette habitude ?"),
                    message: Text("Son historique de validations sera définitivement supprimé. Cette action est irréversible."),
                    primaryButton: .destructive(Text("Supprimer")) {
                        deleteHabit()
                    },
                    secondaryButton: .cancel(Text("Annuler"))
                )
            case .error(let message):
                Alert(
                    title: Text("Une erreur est survenue"),
                    message: Text(message),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
        .onChange(of: isDeleted) { _, deleted in
            if deleted { dismiss() }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                header
                todayAction
                statisticsSection
                heatmapSection
                historySection
                managementSection
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Design.background.ignoresSafeArea())
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                HabitIcon(symbolName: habit.symbolName, color: tint, size: 64)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(habit.name)
                            .font(.title2.weight(.bold))
                            .lineLimit(2)
                        if habit.isPaused {
                            Text("En pause")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.orange.opacity(0.12), in: Capsule())
                        }
                    }

                    Text(habit.scheduleDescription)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if !habit.goal.isEmpty {
                        Label(habit.goal, systemImage: "target")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(tint)
                    }
                }

                Spacer(minLength: 0)
            }

            if !habit.details.isEmpty {
                Text(habit.details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let pausedAt = habit.pausedAt {
                Text("En pause depuis le \(AppFormatters.shortDate(pausedAt))")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .cardBackground()
        .accessibilityElement(children: .combine)
    }

    // MARK: - Action du jour

    @ViewBuilder
    private var todayAction: some View {
        if isDueToday {
            Button {
                toggleToday()
            } label: {
                Label(
                    isCompletedToday ? "Annuler la validation du jour" : "Marquer comme terminée",
                    systemImage: isCompletedToday ? "arrow.uturn.backward.circle" : "checkmark.circle.fill"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 46)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
            .tint(isCompletedToday ? Color.secondary : Color.accentColor)
        } else if habit.isPaused {
            Label("Habitude en pause. Réactivez-la pour la suivre à nouveau.", systemImage: "pause.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(padding: 14)
        } else {
            Label("Cette habitude n'est pas prévue aujourd'hui.", systemImage: "moon.zzz")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground(padding: 14)
        }
    }

    // MARK: - Statistiques

    private var statisticsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Statistiques")

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                StatCard(
                    symbol: "checkmark.circle",
                    title: "Validations",
                    value: "\(stats.totalCompletions)",
                    detail: "depuis la création",
                    tint: tint
                )
                StatCard(
                    symbol: "flame",
                    title: "Série actuelle",
                    value: "\(stats.currentStreak)",
                    detail: pluralized(stats.currentStreak, unit: stats.streakUnit),
                    tint: .orange
                )
                StatCard(
                    symbol: "trophy",
                    title: "Meilleure série",
                    value: "\(stats.bestStreak)",
                    detail: pluralized(stats.bestStreak, unit: stats.streakUnit),
                    tint: .yellow
                )
                StatCard(
                    symbol: "percent",
                    title: "Réussite",
                    value: AppFormatters.percentage(stats.successRate),
                    detail: "\(stats.successes)/\(stats.opportunities) occasions",
                    tint: tint
                )
            }
        }
    }

    private func pluralized(_ value: Int, unit: StreakUnit) -> String {
        switch unit {
        case .days:
            return value > 1 ? "jours consécutifs" : "jour consécutif"
        case .weeks:
            return value > 1 ? "semaines consécutives" : "semaine consécutive"
        }
    }

    // MARK: - Historique visuel

    private var heatmapSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Dernières semaines", detail: "21 jours")

            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7),
                    spacing: 6
                ) {
                    ForEach(heatmapDays, id: \.self) { day in
                        heatmapCell(for: day)
                    }
                }

                HStack(spacing: 14) {
                    legend(color: tint, label: "Validée")
                    legend(color: tint.opacity(0.14), label: "Prévue")
                    legend(color: Color.primary.opacity(0.06), label: "Hors fréquence")
                    Spacer(minLength: 0)
                }
            }
            .cardBackground()
        }
    }

    private func heatmapCell(for day: Date) -> some View {
        let completed = habit.isCompleted(on: day)
        let due = habit.isDue(on: day, now: now)
        let isToday = calendar.isDateInToday(day)

        return RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(completed ? tint : (due ? tint.opacity(0.14) : Color.primary.opacity(0.06)))
            .frame(height: 28)
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(tint.opacity(0.8), lineWidth: 1.5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(AppFormatters.shortDate(day))
            .accessibilityValue(completed ? "Validée" : (due ? "Prévue, non validée" : "Hors fréquence"))
    }

    private func legend(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 9, height: 9)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var heatmapDays: [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<21).reversed().compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }
    }

    // MARK: - Historique

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Historique",
                detail: recentCompletions.isEmpty ? nil : "\(recentCompletions.count)"
            )

            if recentCompletions.isEmpty {
                Text("Aucune validation enregistrée pour le moment.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardBackground()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(recentCompletions.prefix(10).enumerated()), id: \.element.id) { index, completion in
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(tint)
                            Text(AppFormatters.relativeDay(completion.day, calendar: calendar, now: now))
                                .font(.subheadline)
                            Spacer()
                            Text(AppFormatters.shortDate(completion.day))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 10)

                        if index < min(recentCompletions.count, 10) - 1 {
                            Divider()
                        }
                    }
                }
                .cardBackground(padding: 14)
            }
        }
    }

    // MARK: - Gestion

    private var managementSection: some View {
        VStack(spacing: 10) {
            Button {
                togglePause()
            } label: {
                Label(
                    habit.isPaused ? "Réactiver l'habitude" : "Mettre en pause",
                    systemImage: habit.isPaused ? "play.fill" : "pause.fill"
                )
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))

            Button(role: .destructive) {
                activeAlert = .delete
            } label: {
                Label("Supprimer l'habitude", systemImage: "trash")
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
            .tint(.red)
        }
    }

    // MARK: - Actions

    private func toggleToday() {
        do {
            let completed = try HabitService(context: context).toggleCompletion(for: habit, on: now)
            if completed {
                Haptics.success()
            } else {
                Haptics.impact(.light)
            }
            withAnimation(.snappy(duration: 0.25)) {
                now = .now
            }
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    private func togglePause() {
        do {
            let service = HabitService(context: context)
            if habit.isPaused {
                try service.resume(habit)
                Haptics.success()
                if habit.reminderEnabled {
                    Task { await NotificationService.shared.schedule(for: habit) }
                }
            } else {
                try service.pause(habit)
                NotificationService.shared.cancel(for: habit.id)
                Haptics.impact(.medium)
            }
            withAnimation(.snappy) {
                now = .now
            }
        } catch {
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }

    private func deleteHabit() {
        NotificationService.shared.cancel(for: habit.id)
        do {
            isDeleted = true
            try HabitService(context: context).delete(habit)
            Haptics.success()
        } catch {
            isDeleted = false
            activeAlert = .error(error.localizedDescription)
            Haptics.warning()
        }
    }
}

private enum DetailAlert: Identifiable {
    case delete
    case error(String)

    var id: String {
        switch self {
        case .delete: "delete"
        case .error: "error"
        }
    }
}
