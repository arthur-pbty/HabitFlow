import SwiftData
import SwiftUI

/// Tous les badges, débloqués ou non, avec la progression vers chacun.
struct AchievementsView: View {
    @Query private var habits: [Habit]

    private var progress: [AchievementProgress] {
        AchievementCalculator().progress(
            habits: habits.map(\.snapshot),
            journalEntries: habits.reduce(0) { $0 + $1.journalEntryCount }
        )
    }

    private var unlockedCount: Int {
        progress.filter(\.isUnlocked).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
                        Text("\(unlockedCount)")
                            .font(.hfDisplay)
                            .contentTransition(.numericText())
                        Text("sur \(progress.count) badges")
                            .font(.hfMetricSmall)
                            .foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                    ProgressBar(progress: Double(unlockedCount) / Double(max(progress.count, 1)), tint: Palette.gold)
                    Text("Les badges sont calculés à partir de votre historique réel.")
                        .font(.hfCaption)
                        .foregroundStyle(.secondary)
                }
                .cardBackground()

                ForEach(AchievementKind.allCases, id: \.self) { kind in
                    let items = progress.filter { $0.achievement.kind == kind }
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: Design.headerSpacing) {
                            SectionHeader(title: kind.title)
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: Spacing.s),
                                    GridItem(.flexible(), spacing: Spacing.s)
                                ],
                                spacing: Spacing.s
                            ) {
                                ForEach(items) { item in
                                    AchievementTile(progress: item)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.top, Spacing.xxs)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Badges")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AchievementTile: View {
    let progress: AchievementProgress

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Image(systemName: progress.achievement.symbolName)
                .font(.title2)
                .foregroundStyle(progress.isUnlocked ? AnyShapeStyle(Palette.gold) : AnyShapeStyle(.tertiary))
                .frame(width: 44, height: 44)
                .background(progress.isUnlocked ? AnyShapeStyle(Palette.gold.opacity(0.16)) : AnyShapeStyle(Palette.sunken), in: Circle())
                .accessibilityHidden(true)

            Text(progress.achievement.title)
                .font(.hfLabel)
                .foregroundStyle(progress.isUnlocked ? .primary : .secondary)
                .lineLimit(1)

            Text(progress.achievement.detail)
                .font(.hfFootnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if !progress.isUnlocked {
                ProgressBar(progress: progress.fraction, tint: Palette.gold, height: 6)
                Text("\(min(progress.value, progress.achievement.threshold))/\(progress.achievement.threshold)")
                    .font(.hfFootnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .accessibilityElement(children: .combine)
        .accessibilityValue(progress.isUnlocked ? "Débloqué" : "Non débloqué")
    }
}

/// Célébration présentée lorsqu'un badge vient d'être débloqué.
struct AchievementUnlockedView: View {
    @Environment(\.dismiss) private var dismiss

    let achievement: Achievement

    @State private var appeared = false

    var body: some View {
        VStack(spacing: Spacing.l) {
            Spacer(minLength: Spacing.s)

            ZStack {
                Circle()
                    .fill(Palette.gold.opacity(0.16))
                    .frame(width: 150, height: 150)
                    .scaleEffect(appeared ? 1 : 0.4)
                Image(systemName: achievement.symbolName)
                    .font(.system(size: 64, weight: .semibold))
                    .foregroundStyle(Palette.gold)
                    .symbolEffect(.bounce, value: appeared)
                    .scaleEffect(appeared ? 1 : 0.2)
            }
            .motion(.spring(response: 0.5, dampingFraction: 0.7), value: appeared)
            .accessibilityHidden(true)

            Text("Nouveau badge")
                .font(.hfOverline)
                .foregroundStyle(.secondary)

            Text(achievement.title)
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)

            Text(achievement.detail)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Spacer(minLength: 12)

            Button("Continuer") {
                dismiss()
            }
            .buttonStyle(.primary)
            .padding(.horizontal, Spacing.xl)
            .padding(.bottom, Spacing.m)
        }
        .presentationDetents([.medium])
        .onAppear {
            appeared = true
            Haptics.success()
        }
    }
}
