import Foundation
import LichtstandKit
import UIKit
import UserNotifications

extension AppModel {
    /// Ein Lauf ist eine Frage an Claude. Ohne Claude, ohne Zustimmung und mit Beispieldaten kommt deshalb auch keine Mitteilung.
    var canRunCheckIns: Bool { coach == .claude && ServerZugang.shared.hasConsent }

    /// Offene Termine, der neueste zuerst.
    func dueCheckIns(at now: Date) -> [CheckIn.Occurrence] {
        canRunCheckIns ? data.checkIns.compactMap { $0.due(at: now) }.sorted { $0.date > $1.date } : []
    }
}

/// Plant die örtlichen Mitteilungen der Check-ins. Text und Anzahl kommen aus `CheckInNotice`, dort stehen nie Werte.
@MainActor
enum CheckInMitteilungen {
    /// Wovon der Plan abhängt.
    struct Stand: Equatable { let checkIns: [CheckIn], isOn: Bool, isReady: Bool }
    static func stand(_ model: AppModel) -> Stand { Stand(checkIns: model.data.checkIns, isOn: model.canRunCheckIns, isReady: model.phase != .loading) }

    private static var running: Task<Void, Never>?

    /// Beliebig oft aufrufbar. Läuft nacheinander, sonst löschte der ältere Aufruf, was der neuere eben geplant hat.
    static func reschedule(_ model: AppModel) async {
        let before = running
        let next = Task { await before?.value; await plan(model) }
        running = next
        await next.value
    }

    private static func plan(_ model: AppModel) async {
        // Vor dem Laden sähe es so aus, als gäbe es keine.
        guard model.phase != .loading else { return }
        #if DEBUG
        if NachgestellterServer.isOn { return }      // Kein Test hinterlässt Mitteilungen oder öffnet die Frage danach.
        #endif
        let now = Date()
        let checkIns = model.canRunCheckIns ? model.data.checkIns : []
        let pending = await Mitteilungsdienst.pendingIDs(), own = pending.filter { CheckInNotice.Target(id: $0) != nil }
        let wanted = CheckInNotice.planned(checkIns, after: now, others: pending.count - own.count), ids = Set(wanted.map(\.target.id))
        Mitteilungsdienst.removePending(own.filter { !ids.contains($0) })
        Mitteilungsdienst.removeDelivered(CheckInNotice.outdated(await Mitteilungsdienst.deliveredIDs(), checkIns, at: now))
        guard !wanted.isEmpty else { return }
        var status = await Mitteilungsdienst.status()
        // Auch wenn der Check-in im Gespräch entstanden ist, fragt iOS genau dann, wenn klar ist, wofür.
        if status == .notDetermined, UIApplication.shared.applicationState == .active { status = await Reminders.requestPermission() ? .authorized : .denied }
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        for notice in wanted {
            let content = UNMutableNotificationContent()
            content.title = notice.title; content.body = CheckInNotice.body; content.sound = .default
            // Ohne Zeitzone: Die Uhrzeit gilt dort, wo das iPhone gerade ist.
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: notice.date)
            try? await Mitteilungsdienst.add(UNNotificationRequest(identifier: notice.target.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// Nach dem Zurückziehen der Zustimmung sofort, ohne auf die nächste Berechnung zu warten.
    static func removeAll() {
        let before = running
        running = Task {
            await before?.value
            Mitteilungsdienst.removePending(await Mitteilungsdienst.pendingIDs().filter { CheckInNotice.Target(id: $0) != nil })
            Mitteilungsdienst.removeDelivered(await Mitteilungsdienst.deliveredIDs().filter { CheckInNotice.Target(id: $0) != nil })
        }
    }
}
