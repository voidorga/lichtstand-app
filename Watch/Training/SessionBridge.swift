import Foundation
import HealthKit
import LichtstandKit

/// Nimmt die HealthKit-Rückrufe auf ihrem eigenen Thread an und reicht sie an den Hauptthread weiter.
final class SessionBridge: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate, @unchecked Sendable {
    weak var runner: TrainingRunner?

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        let target = runner
        Task { @MainActor in target?.changed(workoutSession, to: toState, at: date) }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let target = runner, message = error.localizedDescription
        Task { @MainActor in target?.failed(workoutSession, message: message) }
    }
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let target = runner, reading = Self.reading(from: workoutBuilder)
        Task { @MainActor in target?.collected(workoutBuilder, reading) }
    }
    /// Vom iPhone über die gespiegelte Sitzung.
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let target = runner, messages = data.compactMap { TrainingMessage(data: $0) }
        Task { @MainActor in for message in messages { target?.receive(message) } }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: (any Error)?) {
        let target = runner
        Task { @MainActor in target?.disconnected(workoutSession) }
    }
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    static func reading(from builder: HKLiveWorkoutBuilder) -> TrainingRunner.Reading {
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        let pulse = builder.statistics(for: HKQuantityType(.heartRate))
        let distances: [HKQuantityTypeIdentifier] = [.distanceWalkingRunning, .distanceCycling, .distanceRowing]
        let meters: [Double] = distances.compactMap { builder.statistics(for: HKQuantityType($0))?.sumQuantity()?.doubleValue(for: .meter()) }
        return TrainingRunner.Reading(
            heartRate: pulse?.mostRecentQuantity()?.doubleValue(for: perMinute),
            heartRateAt: pulse?.mostRecentQuantityDateInterval()?.end,
            average: pulse?.averageQuantity()?.doubleValue(for: perMinute),
            highest: pulse?.maximumQuantity()?.doubleValue(for: perMinute),
            kcal: builder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
            meters: meters.max())
    }
}
