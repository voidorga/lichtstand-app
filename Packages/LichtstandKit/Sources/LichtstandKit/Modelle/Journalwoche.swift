import Foundation

/// Seiten der Wochenleiste im Journal: je sieben Tage, auf der laufenden steht heute in der Mitte.
public enum JournalWeek {
    /// Erster Tag der Seite, auf der dieser Tag steht.
    public static func start(containing day: DayKey, today: DayKey, calendar: Calendar = .current) -> DayKey {
        let back = max(0, today.days(since: day, calendar: calendar))
        return today.adding(-3 - 7 * ((back + 3) / 7), calendar: calendar)
    }

    /// Alle Seiten vom frühesten Tag bis heute, mindestens zwölf ältere, höchstens zwei Jahre.
    public static func starts(from earliest: DayKey, today: DayKey, calendar: Calendar = .current) -> [DayKey] {
        let current = start(containing: today, today: today, calendar: calendar)
        let pages = current.days(since: start(containing: earliest, today: today, calendar: calendar), calendar: calendar) / 7
        return (0...min(max(pages, 12), 104)).reversed().map { current.adding(-7 * $0, calendar: calendar) }
    }
}

/// Die Nacht nach einem Tag. Was am 27. für die Nacht eingetragen ist, gehört zur Nacht auf den 28., so rechnen auch die Einblicke.
public enum JournalNight {
    private static let months = ["Jan.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sept.", "Okt.", "Nov.", "Dez."]

    /// „27.–28. Dez.“, über den Monat hinweg „31. Dez.–1. Jan.“, mit festen Leerzeichen.
    public static func span(after day: DayKey, calendar: Calendar = .current) -> String {
        let next = day.adding(1, calendar: calendar)
        return (day.month == next.month ? "\(day.day)." : short(day)) + "–" + short(next)
    }
    /// Zum Vorlesen: „Nacht vom 27. Dezember auf den 28. Dezember“.
    public static func spoken(after day: DayKey, calendar: Calendar = .current) -> String {
        "Nacht vom \(WakeText.fullDate(day)) auf den \(WakeText.fullDate(day.adding(1, calendar: calendar)))"
    }
    private static func short(_ day: DayKey) -> String { "\(day.day).\u{A0}\(months[min(max(day.month, 1), 12) - 1])" }
}
