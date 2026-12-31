import Foundation
import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import UIKit
import UserNotifications

/// Lokale Benachrichtigungen: Morgenbericht und Schlafenszeit.
@MainActor
enum Reminders {
    private enum Kind: String, CaseIterable { case morning = "morgen", bedtime = "schlafenszeit" }
    private enum Key { static let wake = "erinnerung.wach", bed = "erinnerung.bett", need = "erinnerung.bedarf", done = "erinnerung.berichtet" }

    private static let bedtimeLead: TimeInterval = 30 * 60
    private static let morningDelay: TimeInterval = 20 * 60
    /// So viele Tage im Voraus, falls die App zwischendurch nicht läuft.
    private static let daysAhead = 3
    private static var defaults: UserDefaults { .standard }

    static func requestPermission() async -> Bool {
        #if DEBUG
        if let answer = Pruefansicht.noticeAnswer { return answer }
        #endif
        return await Mitteilungsdienst.requestPermission()
    }

    /// In den iOS-Einstellungen abgelehnt oder ausgeschaltet. Noch nie gefragt zählt nicht dazu.
    static func isDenied() async -> Bool {
        await Mitteilungsdienst.status() == .denied
    }

    /// Ohne ausgewertete Nacht gibt es noch keine Uhrzeit, zu der erinnert werden könnte.
    static func knowsTimes(today: DayReport?) -> Bool { today?.sleep != nil || defaults.object(forKey: Key.bed) != nil }

    static let firstNightNote = "Die Uhrzeiten entstehen aus deinem Schlaf. Sobald die erste Nacht ausgewertet ist, geht es los."

    /// Plant alles neu. Beliebig oft aufrufbar: Jede Erinnerung hat je Tag eine feste Kennung, und der letzte Aufruf gilt.
    /// Ohne `async`, damit der Start der App nie auf iOS wartet. Wer das Ende braucht, wartet auf den `Task`.
    @discardableResult
    static func reschedule(settings: AppSettings, today: DayReport?) -> Task<Void, Never> {
        if let plan = today?.sleep?.tonight {
            defaults.set(plan.wakeTime, forKey: Key.wake); defaults.set(plan.bedtime, forKey: Key.bed); defaults.set(plan.needMinutes, forKey: Key.need)
        }
        let isOpen = UIApplication.shared.applicationState == .active
        return Mitteilungsdienst.run(.reminders) { turn in
            removePending(turn)
            let status = await Mitteilungsdienst.status()
            guard status == .authorized || status == .provisional || status == .ephemeral else { return }
            if settings.notifyBedtime { await planBedtime(turn) }
            if settings.notifyMorning { await planMorning(today, isOpen: isOpen, turn) }
        }
    }

    static func cancelAll() {
        for key in [Key.wake, Key.bed, Key.need, Key.done] { defaults.removeObject(forKey: key) }
        reporting = nil
        Mitteilungsdienst.eraseAll()
    }

    // MARK: Deine eigene KI

    nonisolated static let ownAI = "eigene-ki"

    /// Nur, dass es etwas gibt. Was es ist, steht erst in der App, denn die Mitteilung ist auch auf dem Sperrbildschirm zu lesen.
    /// `waiting`: alles, was gerade wartet, auch von früher. Die neue Mitteilung ersetzt die alte, und Wartendes darf dabei nicht untergehen.
    static func tellOwnAI(_ arrivals: ChangeInbox.Arrivals, waiting: Int) async {
        // Bei offener App stehen Karte und Zeile schon da.
        guard UIApplication.shared.applicationState != .active else { return }
        let content = UNMutableNotificationContent(), names = Set(arrivals.applied.map(\.authorName))
        if waiting > 0 { content.title = waiting == 1 ? "Eine Änderung wartet auf dich" : "\(waiting) Änderungen warten auf dich" }
        else if let name = names.first { content.title = names.count == 1 ? "\(name) hat etwas geändert" : "Deine KIs haben etwas geändert" }
        else { return }
        content.body = "Tippe hier, um es anzusehen."
        content.sound = .default
        await Mitteilungsdienst.add(UNNotificationRequest(identifier: ownAI, content: content, trigger: nil), Mitteilungsdienst.begin(.ownAI))
    }
    static func clearOwnAI() { Mitteilungsdienst.removeDelivered([ownAI], Mitteilungsdienst.begin(.ownAI)) }

    // MARK: Schlafenszeit

    private static func planBedtime(_ turn: Turn) async {
        guard let bed = defaults.object(forKey: Key.bed) as? Date else { return }
        let need = defaults.double(forKey: Key.need)
        // Bewusst ohne Zustand: Die Mitteilung entsteht Tage im Voraus.
        let watchHint = Wecker.shared.alarm.next(after: Date()) != nil && PhoneLink.shared.watch != .none
        for bedtime in upcoming(bed, lead: -bedtimeLead) {
            let content = UNMutableNotificationContent()
            content.title = "In 30 Minuten ist Schlafenszeit"
            content.body = need > 0 ? "Gegen \(Format.time(bedtime)) ins Bett, dann passen \(Format.duration(need)) Schlaf in deine Nacht." : "Gegen \(Format.time(bedtime)) ist heute ein guter Zeitpunkt."
            if watchHint { content.body += " Öffne dabei kurz Lichtstand auf der Uhr, dort siehst du, ob dein Wecker bereit ist." }
            content.sound = .default
            await add(content, .bedtime, day: DayKey(bedtime.addingTimeInterval(-bedtimeLead)), at: bedtime.addingTimeInterval(-bedtimeLead), turn)
        }
    }

    // MARK: Morgenbericht

    /// Sobald die Nacht ausgewertet ist, kommt der echte Bericht. Bis dahin steht eine schlichte Erinnerung bereit, weil iOS
    /// nicht zusagt, wann die App im Hintergrund rechnen darf.
    private static func planMorning(_ today: DayReport?, isOpen: Bool, _ turn: Turn) async {
        guard turn.isCurrent else { return }
        let now = Date(), day = DayKey.today
        let usualWake = (defaults.object(forKey: Key.wake) as? Date).map { onSameTime(as: $0, day: day) }
        let reminder = usualWake?.addingTimeInterval(morningDelay)
        var isDone = isReported(day)

        if !isDone, let today, today.day == day, let sleep = today.sleep, nightIsOver(sleep, usualWake: usualWake, now: now) {
            isDone = true
            if isOpen {
                // Er schaut gerade selbst hinein.
                Mitteilungsdienst.removeDelivered([id(.morning, day)], turn)
            } else if now.timeIntervalSince(sleep.wakeTime) < 5 * 3600 {
                let content = UNMutableNotificationContent()
                content.title = "Deine Nacht ist ausgewertet"
                // Nur sichere Werte. Geschätzte stehen allein am Ring.
                let scores = [("Schlaf", sleep.score), ("Erholung", today.recovery?.score)].compactMap { name, score in score.map { "\(name) \(Int($0.rounded()))" } }
                content.body = scores.isEmpty ? sleep.headline : "\(scores.joined(separator: ", ")). \(sleep.headline)"
                // Lag die schlichte Erinnerung schon da, ersetzt der Bericht sie leise.
                if let reminder, reminder < now { content.interruptionLevel = .passive } else { content.sound = .default }
                reporting = day
                isDone = await add(content, .morning, day: day, at: nil, turn)
                // Inzwischen kann alles gelöscht sein.
                guard reporting == day else { return }
                reporting = nil
            }
            if isDone { defaults.set(day.description, forKey: Key.done) }
        }

        guard let wake = defaults.object(forKey: Key.wake) as? Date else { return }
        for time in upcoming(wake, lead: morningDelay) where !(isDone && DayKey(time) == day) {
            let content = UNMutableNotificationContent()
            content.title = "Guten Morgen"
            content.body = "Öffne Lichtstand, um deine Nacht und deine Erholung anzusehen."
            content.sound = .default
            await add(content, .morning, day: DayKey(time), at: time.addingTimeInterval(morningDelay), turn)
        }
    }

    /// Der Bericht, den iOS gerade annimmt. Ein neuerer Auftrag schickt ihn dann nicht noch einmal und nimmt ihn auch nicht weg.
    private static var reporting: DayKey?
    private static func isReported(_ day: DayKey) -> Bool { reporting == day || defaults.string(forKey: Key.done) == day.description }

    /// Kurz wach um vier Uhr ist noch kein Morgen.
    private static func nightIsOver(_ sleep: SleepReport, usualWake: Date?, now: Date) -> Bool {
        guard now.timeIntervalSince(sleep.wakeTime) > 10 * 60 else { return false }
        if sleep.asleepMinutes >= sleep.needMinutes * 0.75 { return true }
        return usualWake.map { now >= $0 } ?? true
    }

    // MARK: Hilfen

    /// Die nächsten Tage mit derselben Uhrzeit, deren Erinnerung (`lead` davor oder danach) noch in der Zukunft liegt.
    private static func upcoming(_ date: Date, lead: TimeInterval) -> [Date] {
        (-1...(daysAhead + 1)).map { onSameTime(as: date, day: DayKey.today.adding($0)) }
            .filter { $0.addingTimeInterval(lead) > Date() }.prefix(daysAhead).map { $0 }
    }

    private static func onSameTime(as date: Date, day: DayKey) -> Date {
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Calendar.current.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day.start()) ?? day.start()
    }

    private static func id(_ kind: Kind, _ day: DayKey) -> String { "\(kind.rawValue)-\(day)" }

    private static func removePending(_ turn: Turn) {
        let days = (-1...(daysAhead + 2)).map { DayKey.today.adding($0) }
        var ids = Kind.allCases.flatMap { kind in days.map { id(kind, $0) } }
        if isReported(.today) { ids.removeAll { $0 == id(.morning, .today) } }
        Mitteilungsdienst.removePending(ids, turn)
    }

    @discardableResult
    private static func add(_ content: UNMutableNotificationContent, _ kind: Kind, day: DayKey, at date: Date?, _ turn: Turn) async -> Bool {
        let trigger = date.map { UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: $0), repeats: false) }
        return await Mitteilungsdienst.add(UNNotificationRequest(identifier: id(kind, day), content: content, trigger: trigger), turn)
    }
}
