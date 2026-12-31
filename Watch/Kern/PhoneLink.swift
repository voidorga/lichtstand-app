import Foundation
import LichtstandKit
import WatchConnectivity

/// Verbindung zum iPhone. Rückrufe kommen immer auf dem Hauptthread an.
final class PhoneLink: NSObject, WCSessionDelegate, @unchecked Sendable {
    private let onState: @MainActor (PhoneState) -> Void
    private let onWake: @MainActor (PhoneWake) -> Void
    private let onTraining: @MainActor (TrainingMessage) -> Void
    private let onActive: @MainActor () -> Void

    init(onState: @escaping @MainActor (PhoneState) -> Void, onWake: @escaping @MainActor (PhoneWake) -> Void,
         onTraining: @escaping @MainActor (TrainingMessage) -> Void, onActive: @escaping @MainActor () -> Void) {
        self.onState = onState; self.onWake = onWake; self.onTraining = onTraining; self.onActive = onActive
        super.init()
    }

    var isActive: Bool { WCSession.default.activationState == .activated }
    var isReachable: Bool { isActive && WCSession.default.isReachable }
    var hasContentPending: Bool { WCSession.default.hasContentPending }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func transfer(_ event: WatchEvent) throws { _ = WCSession.default.transferUserInfo(try WireFormat.encode(event)) }

    /// Zum laufenden Krafttraining: sofort, wenn das iPhone in Reichweite ist, und was ankommen muss, zusätzlich über die Warteschlange von watchOS.
    func send(_ message: TrainingMessage) {
        let payload = message.payload
        if WCSession.default.isReachable { WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: nil) }
        if message.mustArrive { WCSession.default.transferUserInfo(payload) }
    }

    /// Weckt die iPhone-App bei Bedarf im Hintergrund.
    func ask(_ event: WatchEvent) async -> WakeAnswer {
        guard isActive, let message = try? WireFormat.encode(event) else { return .notSent }
        return await withCheckedContinuation { done in
            WCSession.default.sendMessage(message, replyHandler: { answer in
                done.resume(returning: (try? WireFormat.decode(WakeReply.self, from: answer)).map(WakeAnswer.reply) ?? .silent)
            }, errorHandler: { error in
                // Nur bei diesen Fehlern ist sicher, dass nichts hinausging. Sonst kann bloß die Antwort fehlen.
                let unsent: Set<WCError.Code> = [.notReachable, .sessionNotActivated, .deviceNotPaired, .companionAppNotInstalled]
                done.resume(returning: (error as? WCError).map { unsent.contains($0.code) } == true ? .notSent : .silent)
            })
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        guard activationState == .activated else { return }
        receive(session.receivedApplicationContext)
        let done = onActive
        Task { @MainActor in done() }
    }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) { receive(applicationContext) }
    /// Dringende Stände für Komplikationen schickt das iPhone auf diesem Weg.
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { receive(userInfo) }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { receive(message) }

    /// Ohne vollen Stand schickt das iPhone nur den Wecker, etwa gesperrt oder nach dem Löschen aller Daten.
    private func receiveWake(_ message: [String: Any]) {
        guard let wake = try? WireFormat.decode(PhoneWake.self, from: message) else { return }
        let deliver = onWake
        Task { @MainActor in deliver(wake) }
    }

    private func receive(_ message: [String: Any]) {
        if let training = TrainingMessage(payload: message) {
            let deliver = onTraining
            Task { @MainActor in deliver(training) }
            return
        }
        guard let decoded = try? WireFormat.decode(PhoneState.self, from: message) else { receiveWake(message); return }
        let state: PhoneState = decoded
        let deliver = onState
        Task { @MainActor in deliver(state) }
    }
}
