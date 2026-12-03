import SwiftData
import SwiftUI

/// « Ton année » : récapitulatif annuel en cartes, partageable en image.
struct YearReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Query(sort: [SortDescriptor(\Habit.sortOrder), SortDescriptor(\Habit.createdAt)])
    private var habits: [Habit]

    @State private var year: Int
    @State private var image: Image?

    init(year: Int = YearReviewView.defaultYear()) {
        _year = State(initialValue: year)
    }

    /// L'année en cours, ou la précédente au tout début de janvier.
    nonisolated static func defaultYear(now: Date = .now) -> Int {
        let calendar = Calendar.habitFlow
        let components = calendar.dateComponents([.year, .month, .day], from: now)
        let current = components.year ?? 2026
        return components.month == 1 && (components.day ?? 1) <= 15 ? current - 1 : current
    }

    private var currentYear: Int {
        Calendar.habitFlow.component(.year, from: .now)
    }

    private var review: YearReview? {
        YearReviewBuilder().review(
            habits: habits.map(\.snapshot),
            workoutLog: habits.flatMap(\.workoutLog),
            year: year
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        Button {
                            year -= 1
                        } label: {
                            Image(systemName: "chevron.left").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Année précédente")
                        Spacer()
                        Text(String(year))
                            .font(.headline)
                        Spacer()
                        Button {
                            year += 1
                        } label: {
                            Image(systemName: "chevron.right").frame(width: 44, height: 44)
                        }
                        .disabled(year >= currentYear)
                        .accessibilityLabel("Année suivante")
                    }

                    YearReviewCard(review: review, year: year)
                        .frame(maxWidth: 360)
                        .shadow(color: .black.opacity(0.15), radius: 18, y: 8)

                    if let image, review?.isEmpty == false {
                        ShareLink(
                            item: image,
                            preview: SharePreview("Mon année \(year) avec HabitFlow", image: image)
                        ) {
                            Label("Partager mon année", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
                .padding(20)
            }
            .background(Design.background.ignoresSafeArea())
            .navigationTitle("Ton année")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .task(id: year) {
                render()
            }
        }
    }

    @MainActor
    private func render() {
        let renderer = ImageRenderer(content: YearReviewCard(review: review, year: year).frame(width: 360))
        renderer.scale = max(displayScale, 2)
        image = renderer.uiImage.map { Image(uiImage: $0) }
    }
}

/// Carte rendue telle quelle dans l'image partagée.
struct YearReviewCard: View {
    let review: YearReview?
    let year: Int

    private static let monthNames = [
        "janvier", "février", "mars", "avril", "mai", "juin",
        "juillet", "août", "septembre", "octobre", "novembre", "décembre"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Mon année")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
                Text(String(year))
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }

            if let review, !review.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(review.completions)")
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.6)
                    Text("habitudes validées · \(review.successPercentage) % de réussite")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(spacing: 10) {
                    tile("\(review.activeDays)", "jours actifs")
                    tile("\(review.longestActiveRun)", "jours d'affilée")
                    tile("\(review.perfectDays)", "jours parfaits")
                }

                VStack(alignment: .leading, spacing: 8) {
                    if let month = review.bestMonth {
                        line("calendar", "Meilleur mois : \(Self.monthNames[month - 1]) (\(review.bestMonthPercentage) %)")
                    }
                    if let top = review.topHabits.first {
                        line("star.fill", "Habitude phare : \(top.name) (\(top.completions)×)")
                    }
                    if let exercise = review.favoriteExercise {
                        let total =
                            review.favoriteExerciseKind == .duration
                            ? WorkoutExercise.durationLabel(review.favoriteExerciseTotal)
                            : "\(review.favoriteExerciseTotal) rép."
                        line("figure.strengthtraining.traditional", "\(exercise) : \(total) au total")
                    }
                }
            } else {
                Text("Pas encore de validations cette année.")
                    .foregroundStyle(.white.opacity(0.85))
            }

            Text("HabitFlow")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: "#1F3A5F"), Color(hex: "#3E9C7A"), Color(hex: "#E0A33C")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
        )
        .environment(\.colorScheme, .dark)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white)
            Text(label)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
                .lineLimit(2)
        } icon: {
            Image(systemName: symbol)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.white)
    }
}
