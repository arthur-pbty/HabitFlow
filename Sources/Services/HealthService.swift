import Foundation
import HealthKit
import SwiftData

/// Lecture des données de l'app Santé pour alimenter les habitudes à quantité.
///
/// Toutes les fonctions sont non isolées et créent leur propre
/// `HKHealthStore` local : aucune valeur non `Sendable` ne traverse
/// d'acteur, ce qui respecte le contrôle de concurrence strict de Swift 6.
/// HabitFlow ne fait que lire ; rien n'est jamais écrit dans Santé.
enum HealthService {
    enum HealthError: LocalizedError {
        case unavailable
        case denied(String)

        var errorDescription: String? {
            switch self {
            case .unavailable:
                "L'app Santé n'est pas disponible sur cet appareil."
            case .denied(let reason):
                "L'accès à Santé n'a pas pu être autorisé. \(reason)"
            }
        }
    }

    static var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    /// Demande la lecture des mesures utilisées par les habitudes.
    static func requestAuthorization(for metrics: [HealthMetric]) async throws {
        guard isAvailable else { throw HealthError.unavailable }
        let types = Set(metrics.compactMap(objectType(for:)))
        guard !types.isEmpty else { return }
        let store = HKHealthStore()
        do {
            try await store.requestAuthorization(toShare: Set<HKSampleType>(), read: types)
        } catch {
            // Sans l'entitlement HealthKit (installation non signée par
            // Apple, par exemple), iOS refuse la demande.
            throw HealthError.denied(error.localizedDescription)
        }
    }

    /// Valeur cumulée du jour pour une mesure, arrondie à l'entier.
    ///
    /// Retourne `nil` si la mesure est indisponible ou non autorisée. iOS ne
    /// révèle pas un refus de lecture : une valeur nulle est alors renvoyée.
    static func todayValue(
        for metric: HealthMetric,
        now: Date = .now,
        calendar: Calendar = .habitFlow
    ) async -> Int? {
        guard isAvailable, metric != .none else { return nil }
        let start = calendar.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(
            withStart: start,
            end: now,
            options: .strictStartDate
        )
        let store = HKHealthStore()

        do {
            if metric == .mindfulMinutes {
                let descriptor = HKSampleQueryDescriptor(
                    predicates: [
                        .categorySample(
                            type: HKCategoryType(.mindfulSession),
                            predicate: predicate
                        )
                    ],
                    sortDescriptors: []
                )
                let samples = try await descriptor.result(for: store)
                let seconds = samples.reduce(0.0) { total, sample in
                    total + max(0, sample.endDate.timeIntervalSince(sample.startDate))
                }
                return Int((seconds / 60).rounded())
            }

            guard let type = quantityType(for: metric), let unit = unit(for: metric) else {
                return nil
            }
            let descriptor = HKStatisticsQueryDescriptor(
                predicate: .quantitySample(type: type, predicate: predicate),
                options: .cumulativeSum
            )
            let statistics = try await descriptor.result(for: store)
            guard let value = statistics?.sumQuantity()?.doubleValue(for: unit) else {
                return 0
            }
            return Int(value.rounded())
        } catch {
            return nil
        }
    }

    // MARK: - Types

    private static func objectType(for metric: HealthMetric) -> HKObjectType? {
        if metric == .mindfulMinutes {
            return HKCategoryType(.mindfulSession)
        }
        return quantityType(for: metric)
    }

    private static func quantityType(for metric: HealthMetric) -> HKQuantityType? {
        switch metric {
        case .steps: HKQuantityType(.stepCount)
        case .exerciseMinutes: HKQuantityType(.appleExerciseTime)
        case .activeEnergy: HKQuantityType(.activeEnergyBurned)
        case .distance: HKQuantityType(.distanceWalkingRunning)
        case .flightsClimbed: HKQuantityType(.flightsClimbed)
        case .mindfulMinutes, .none: nil
        }
    }

    private static func unit(for metric: HealthMetric) -> HKUnit? {
        switch metric {
        case .steps, .flightsClimbed: .count()
        case .exerciseMinutes: .minute()
        case .activeEnergy: .kilocalorie()
        case .distance: .meter()
        case .mindfulMinutes, .none: nil
        }
    }
}

/// Synchronise les habitudes liées à Santé avec les valeurs du jour.
@MainActor
enum HealthSync {
    /// Met à jour la quantité du jour de chaque habitude liée à Santé.
    ///
    /// - Returns: les habitudes qui viennent d'atteindre une validation.
    @discardableResult
    static func syncToday(habits: [Habit], context: ModelContext) async -> [Habit] {
        let linked = habits.filter {
            $0.completionMode == .quantity && $0.healthMetric != .none && !$0.isPaused
        }
        guard !linked.isEmpty, HealthService.isAvailable else { return [] }

        let now = Date.now
        var reached: [Habit] = []
        for habit in linked {
            guard habit.isDue(on: now, now: now) else { continue }
            let metric = habit.healthMetric
            guard let value = await HealthService.todayValue(for: metric, now: now) else {
                continue
            }
            if (try? HabitService(context: context).syncQuantity(value, for: habit, on: now)) == true {
                reached.append(habit)
            }
        }
        return reached
    }
}
