import SwiftUI
import SwiftData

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
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(unlockedCount) sur \(progress.count) badges")
                        .font(.title2.weight(.bold))
                    ProgressView(value: Double(unlockedCount), total: Double(max(progress.count, 1)))
                        .tint(.yellow)
                    Text("Les badges sont calculés à partir de votre historique réel.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .cardBackground()

                ForEach(AchievementKind.allCases, id: \.self) { kind in
                    let items = progress.filter { $0.achievement.kind == kind }
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: kind.title)
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 12),
                                    GridItem(.flexible(), spacing: 12)
                                ],
                                spacing: 12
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
            .padding(.top, 6)
            .padding(.bottom, 32)
        }
        .background(Design.background.ignoresSafeArea())
        .navigationTitle("Badges")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AchievementTile: View {
    let progress: AchievementProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: progress.achievement.symbolName)
                .font(.title2)
                .foregroundStyle(progress.isUnlocked ? Color.yellow : Color.secondary.opacity(0.5))
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(
                        progress.isUnlocked ? Color.yellow.opacity(0.18) : Color.primary.opacity(0.05)
                    )
                )

            Text(progress.achievement.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(progress.isUnlocked ? .primary : .secondary)
                .lineLimit(1)

            Text(progress.achievement.detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if !progress.isUnlocked {
                ProgressView(value: progress.fraction)
                    .tint(.yellow)
                Text("\(min(progress.value, progress.achievement.threshold))/\(progress.achievement.threshold)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(padding: 14)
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
        VStack(spacing: 18) {
            Spacer(minLength: 12)

            ZStack {
                Circle()
                    .fill(Color.yellow.opacity(0.18))
                    .frame(width: 150, height: 150)
                    .scaleEffect(appeared ? 1 : 0.4)
                Image(systemName: achievement.symbolName)
                    .font(.system(size: 64, weight: .semibold))
                    .foregroundStyle(.yellow)
                    .symbolEffect(.bounce, value: appeared)
                    .scaleEffect(appeared ? 1 : 0.2)
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.6), value: appeared)

            Text("Nouveau badge !")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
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

            Button {
                dismiss()
            } label: {
                Text("Continuer")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: Design.controlCornerRadius))
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .presentationDetents([.medium])
        .onAppear {
            appeared = true
            Haptics.success()
        }
    }
}
