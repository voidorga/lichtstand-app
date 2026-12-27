import Foundation

/// Ob beim Öffnen nach der letzten Nacht gefragt wird: einmal je Kalendertag, frühestens am Morgen.
public enum NightQuestion {
    /// Vorher steht die Nacht noch bevor. So ein Öffnen zählt nicht als erstes am Tag.
    public static let firstHour = 4

    /// Der Tag, zu dem die Antworten gehören, also der vor dem Öffnen. `nil`: Es wird nicht gefragt.
    /// `asked`: der Kalendertag, an dem zuletzt gefragt wurde.
    public static func day(at now: Date, asked: DayKey?, tags: [JournalTag], journal: [JournalEntry], calendar: Calendar = .current) -> DayKey? {
        let today = DayKey(now, calendar: calendar), answers = today.adding(-1, calendar: calendar)
        guard calendar.component(.hour, from: now) >= firstHour else { return nil }
        // Weiter westlich ist es noch einmal gestern. Liegt der Merker weiter voraus, war die Uhr verstellt, und er zählt nicht.
        if let asked, asked >= today, asked <= today.adding(2, calendar: calendar) { return nil }
        let answered = Set(journal.filter { $0.day == answers }.map(\.tagID))
        return tags.shown(in: .night).contains { !answered.contains($0.id) } ? answers : nil
    }
}
