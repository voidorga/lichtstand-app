#if canImport(HealthKit) && os(iOS)
import Foundation
import HealthKit

/// Die Trainingssitzung der Uhr, gespiegelt auf dem iPhone. Solange sie läuft, weckt iOS die App für Daten von der Uhr auch im Hintergrund.
@MainActor
public final class WatchMirror {
    /// Eine Sitzung beginnt oder ist nach einem Abbruch wieder da.
    private let onConnect: @MainActor () -> Void
    private let onData: @MainActor (Data) -> Void
    private let store = HKHealthStore()
    private let bridge = MirrorBridge()
    private var session: HKWorkoutSession?
    /// Nacheinander, damit kein älterer Stand nach einem neueren ankommt.
    private var queue: Task<Void, Never>?

    /// Früh beim Start der App, auch im Hintergrund: Sonst findet die Uhr hier niemanden.
    public init(onConnect: @escaping @MainActor () -> Void, onData: @escaping @MainActor (Data) -> Void) {
        self.onConnect = onConnect; self.onData = onData
        bridge.mirror = self
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let bridge = self.bridge
        store.workoutSessionMirroringStartHandler = { session in
            session.delegate = bridge
            Task { @MainActor in bridge.mirror?.take(session) }
        }
    }

    public var isConnected: Bool { session != nil }

    /// Öffnet die App auf der Uhr und bittet sie, eine Trainingssitzung zu beginnen.
    public func startWatchApp() async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        try await store.startWatchApp(toHandle: configuration)
    }

    public func send(_ data: Data) {
        guard let session else { return }
        let previous = queue
        queue = Task {
            await previous?.value
            // Scheitert es, kommt der nächste Stand oder die Uhr fragt nach. Jeder Stand ist vollständig.
            try? await session.sendToRemoteWorkoutSession(data: data)
        }
    }

    private func take(_ new: HKWorkoutSession) { session = new; onConnect() }
    fileprivate func receive(_ data: [Data], from source: HKWorkoutSession) { if source === session { for item in data { onData(item) } } }
    /// Danach ist die Sitzung hier wertlos. Verbindet sich die Uhr wieder, kommt eine neue.
    fileprivate func drop(_ source: HKWorkoutSession) { if source === session { session = nil } }
}

/// Nimmt die Rückrufe auf ihrem eigenen Thread an und reicht sie an den Hauptthread weiter.
private final class MirrorBridge: NSObject, HKWorkoutSessionDelegate, @unchecked Sendable {
    weak var mirror: WatchMirror?

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        let target = mirror
        Task { @MainActor in target?.drop(workoutSession) }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        let target = mirror
        Task { @MainActor in target?.drop(workoutSession) }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let target = mirror
        Task { @MainActor in target?.receive(data, from: workoutSession) }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: (any Error)?) {
        let target = mirror
        Task { @MainActor in target?.drop(workoutSession) }
    }
}
#endif
