import Foundation
import LichtstandKit
import OSLog
import UserNotifications

/// Einziger Weg zum Mitteilungsdienst von iOS. Laut Apple kehrt etwa das Entfernen sofort zurück, tatsächlich wartet es auf die Antwort des
/// Dienstes und hält so lange jeden weiteren Aufruf auf. Deshalb läuft hier keiner auf dem Hauptthread.
/// Wer schreibt, braucht einen `Turn`: Ist zum selben Thema schon ein neuerer Auftrag da, passiert nichts mehr.
@MainActor
enum Mitteilungsdienst {
    enum Topic: CaseIterable { case reminders, checkIns, rest, ownAI, wakeExpiry, wakeAlert, erasing }

    nonisolated private static let log = Logger(subsystem: "Lichtstand", category: "Mitteilungen")
    private static let line: ServiceLine<Topic> = {
        let line = ServiceLine<Topic>("mitteilungen", began: { began() }, drained: { drained() })
        #if DEBUG
        if Pruefansicht.blocksNotices { line.send(line.begin(.erasing)) { Thread.sleep(forTimeInterval: 3600) } }
        #endif
        return line
    }()

    static func begin(_ topic: Topic) -> Turn { line.begin(topic) }
    /// Zusammengehörendes am Stück, zum Beispiel Entfernen und neu Planen. Kehrt sofort zurück.
    @discardableResult
    static func run<Value: Sendable>(_ topic: Topic, _ steps: @escaping @MainActor (Turn) async -> Value) -> Task<Value, Never> { line.run(topic, steps) }

    // MARK: Laufzeit

    private static var time: BackgroundTime?
    private static var patience: Task<Void, Never>?

    /// Was abgeschickt ist, soll auch ankommen, wenn jemand die App gleich verlässt oder das iPhone sperrt.
    private static func began() {
        if time?.isRunning != true { time = BackgroundTime("Mitteilungen") }
        guard patience == nil else { return }
        patience = Task {
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { log.error("iOS hat Aufträge für Mitteilungen nach 10 Sekunden noch nicht beantwortet") }
        }
    }
    private static func drained() {
        time?.end(); time = nil
        patience?.cancel(); patience = nil
    }

    // MARK: Lesen

    static func requestPermission() async -> Bool {
        await line.ask { done in UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { isAllowed, _ in done(isAllowed) } }
    }
    static func status() async -> UNAuthorizationStatus {
        await line.ask { done in UNUserNotificationCenter.current().getNotificationSettings { done($0.authorizationStatus) } }
    }
    static func pendingIDs() async -> [String] {
        await line.ask { done in UNUserNotificationCenter.current().getPendingNotificationRequests { done($0.map(\.identifier)) } }
    }
    static func deliveredIDs() async -> [String] {
        await line.ask { done in UNUserNotificationCenter.current().getDeliveredNotifications { done($0.map(\.request.identifier)) } }
    }

    // MARK: Schreiben

    /// `true` erst, wenn iOS die Mitteilung angenommen hat.
    @discardableResult
    static func add(_ request: UNNotificationRequest, _ turn: Turn) async -> Bool {
        let handover = Handover(request: request)
        let isAdded: Bool? = await line.ask(turn) { done in
            UNUserNotificationCenter.current().add(handover.request) { problem in
                if let problem { log.error("Mitteilung nicht angenommen: \(problem.localizedDescription, privacy: .public)") }
                done(problem == nil)
            }
        }
        return isAdded ?? false
    }
    static func removePending(_ ids: [String], _ turn: Turn) {
        guard !ids.isEmpty else { return }
        line.send(turn) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
    }
    static func removeDelivered(_ ids: [String], _ turn: Turn) {
        guard !ids.isEmpty else { return }
        line.send(turn) { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids) }
    }

    // MARK: Alles löschen

    private static let erasingKey = "mitteilungen.loeschen"

    /// Entfernt alles, auch was gerade noch geplant wird. Kommt das nicht mehr durch, holt es der nächste Start nach.
    static func eraseAll() {
        // Die Meldung zu einem ausgefallenen Wecker zieht der Wecker selbst zurück.
        for topic in Topic.allCases where topic != .wakeAlert { _ = begin(topic) }
        UserDefaults.standard.set(true, forKey: erasingKey)
        finishErasing()
    }
    /// Beim Start der App, bevor etwas Neues geplant wird.
    static func finishErasing() {
        guard UserDefaults.standard.bool(forKey: erasingKey) else { return }
        let turn = begin(.erasing)
        line.send(turn) {
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests(); center.removeAllDeliveredNotifications()
        }
        Task {
            // Erst mit der nächsten Antwort steht fest, dass der Dienst auch das Entfernen bekommen hat.
            _ = await deliveredIDs()
            if turn.isCurrent { UserDefaults.standard.removeObject(forKey: erasingKey) }
        }
    }

    /// Eine fertige Anfrage ändert niemand mehr, sie darf auf den anderen Thread.
    private struct Handover: @unchecked Sendable { let request: UNNotificationRequest }
}
