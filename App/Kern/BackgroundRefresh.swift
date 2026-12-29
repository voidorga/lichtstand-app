import BackgroundTasks
import Foundation
import OSLog
import UIKit

/// Aktualisiert die Werte ab und zu im Hintergrund, damit Widgets, Uhr und Morgenbericht stimmen.
/// Den Aufruf selbst meldet SwiftUI über `.backgroundTask(.appRefresh)` an; hier wird nur geplant.
@MainActor
enum BackgroundRefresh {
    static let identifier = (Bundle.main.bundleIdentifier ?? "lichtstand") + ".refresh"
    private static let log = Logger(subsystem: "Lichtstand", category: "Hintergrund")
    private static var observer: (any NSObjectProtocol)?

    /// Einmal beim App-Start: Verbindung zur Uhr öffnen und bei jedem Verlassen der App den nächsten Lauf planen.
    static func register() {
        PhoneLink.shared.activate()
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { schedule() }
        }
    }

    static func run(_ model: AppModel) async {
        schedule()
        // Hängt der Abgleich mit iOS oder der Mitteilungsdienst, bekommen Widgets und Uhr trotzdem neue Werte.
        let wake = started { await Wecker.shared.refresh() }
        // Bei gesperrtem Gerät ist Apple Health verschlüsselt; der nächste Lauf versucht es wieder.
        if UIApplication.shared.isProtectedDataAvailable {
            await model.start()
            let reminders = Reminders.reschedule(settings: model.data.settings, today: model.today)
            let notices = started { await CheckInMitteilungen.reschedule(model); await reminders.value }
            // Mit den neuen Werten. Reicht die Zeit nicht, holt es der nächste Lauf nach.
            await Abgleich.shared.run()
            for await _ in notices {}
        }
        for await _ in wake {}
    }

    /// Beginnt die Arbeit und endet mit ihr, aber auch, wenn iOS die Laufzeit zurücknimmt. Auf den `Task` selbst zu warten, ließe sich nicht abbrechen.
    private static func started(_ work: @escaping @MainActor () async -> Void) -> AsyncStream<Void> {
        let (stream, end) = AsyncStream<Void>.makeStream()
        Task { await work(); end.finish() }
        return stream
    }

    private static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 45 * 60)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { log.info("Aktualisierung im Hintergrund nicht geplant: \(error.localizedDescription, privacy: .public)") }
    }
}
