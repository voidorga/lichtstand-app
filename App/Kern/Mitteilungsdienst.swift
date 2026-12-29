import Foundation
import LichtstandKit
import UserNotifications

/// Einziger Weg zum Mitteilungsdienst von iOS. Laut Apple kehrt etwa das Entfernen sofort zurück, tatsächlich wartet es auf die Antwort des
/// Dienstes und hält so lange jeden weiteren Aufruf auf. Deshalb läuft hier keiner auf dem Hauptthread.
@MainActor
enum Mitteilungsdienst {
    private static let line: ServiceLine = {
        let line = ServiceLine("mitteilungen")
        #if DEBUG
        if Pruefansicht.blocksNotices { line.send { Thread.sleep(forTimeInterval: 3600) } }
        #endif
        return line
    }()

    /// Zusammengehörendes am Stück, zum Beispiel Entfernen und neu Planen. Kehrt sofort zurück und läuft auch zu Ende, wenn jemand die App gleich verlässt.
    @discardableResult
    static func inOrder(_ steps: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let time = BackgroundTime("Mitteilungen"), work = line.run(steps)
        Task { await work.value; time.end() }
        return work
    }

    // MARK: Mit Antwort

    static func requestPermission() async -> Bool {
        await line.ask { done in UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { isAllowed, _ in done(isAllowed) } }
    }
    static func status() async -> UNAuthorizationStatus {
        await line.ask { done in UNUserNotificationCenter.current().getNotificationSettings { done($0.authorizationStatus) } }
    }
    static func add(_ request: UNNotificationRequest) async throws {
        let handover = Handover(request: request)
        let problem: (any Error)? = await line.ask { done in UNUserNotificationCenter.current().add(handover.request) { done($0) } }
        if let problem { throw problem }
    }
    static func pendingIDs() async -> [String] {
        await line.ask { done in UNUserNotificationCenter.current().getPendingNotificationRequests { done($0.map(\.identifier)) } }
    }
    static func deliveredIDs() async -> [String] {
        await line.ask { done in UNUserNotificationCenter.current().getDeliveredNotifications { done($0.map(\.request.identifier)) } }
    }

    // MARK: Entfernen

    static func removePending(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        line.send { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
    }
    static func removeDelivered(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        line.send { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids) }
    }
    static func removeEverything() {
        line.send {
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests(); center.removeAllDeliveredNotifications()
        }
    }

    /// Eine fertige Anfrage ändert niemand mehr, sie darf auf den anderen Thread.
    private struct Handover: @unchecked Sendable { let request: UNNotificationRequest }
}
