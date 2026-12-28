import Foundation

/// Ob die App nach der letzten Nacht fragt: einmal je Kalendertag, frühestens am Morgen.
public enum NightQuestion {
    /// Vorher steht die Nacht noch bevor. So ein Öffnen zählt nicht als erstes am Tag.
    public static let firstHour = 4
    /// Eine vergessene Krafteinheit hält die Frage nicht länger auf.
    static let longestTraining: TimeInterval = 12 * 3600

    /// Was gerade in der App los ist.
    public struct Situation: Sendable {
        /// Einrichtung fertig und eigene Daten vollständig gelesen.
        public var isReady: Bool
        public var isDemo: Bool
        /// Ein anderes Blatt ist offen oder unterwegs.
        public var isCovered: Bool
        /// Eine angetippte Mitteilung wartet darauf, geöffnet zu werden.
        public var hasTappedNotice: Bool
        /// Beginn des laufenden Krafttrainings.
        public var trainingStart: Date?
        /// Das Blatt mit der Frage ist schon offen, für die Antworten dieses Tages.
        public var open: DayKey?
        public init(isReady: Bool, isDemo: Bool, isCovered: Bool, hasTappedNotice: Bool, trainingStart: Date? = nil, open: DayKey? = nil) {
            self.isReady = isReady; self.isDemo = isDemo; self.isCovered = isCovered; self.hasTappedNotice = hasTappedNotice
            self.trainingStart = trainingStart; self.open = open
        }
    }

    /// `ask`: das Blatt für die Antworten dieses Tages zeigen, auch anstelle eines älteren. `close`: Das offene meint eine vergangene Nacht, und zu fragen ist nichts.
    public enum Step: Equatable, Sendable { case ask(DayKey), close, nothing }

    /// `asked`: der Kalendertag, an dem zuletzt gefragt wurde. Der Tag der Einrichtung zählt dazu.
    public static func step(at now: Date, in situation: Situation, asked: DayKey?, tags: [JournalTag], journal: [JournalEntry], calendar: Calendar = .current) -> Step {
        guard !situation.hasTappedNotice else { return .nothing }
        let isTraining = situation.trainingStart.map { now.timeIntervalSince($0) < longestTraining } ?? false
        let isAllowed = situation.isReady && !situation.isDemo && !situation.isCovered && !isTraining
        let due = isAllowed ? day(at: now, asked: asked, tags: tags, journal: journal, calendar: calendar) : nil
        if let open = situation.open {
            let isOver = open < DayKey(now, calendar: calendar).adding(-1, calendar: calendar) && calendar.component(.hour, from: now) >= firstHour
            guard isOver else { return .nothing }
            return due.map { .ask($0) } ?? .close
        }
        return due.map { .ask($0) } ?? .nothing
    }

    /// Der Tag, zu dem die Antworten gehören, also der vor dem Öffnen. `nil`: Es ist nichts zu fragen.
    static func day(at now: Date, asked: DayKey?, tags: [JournalTag], journal: [JournalEntry], calendar: Calendar) -> DayKey? {
        let today = DayKey(now, calendar: calendar), answers = today.adding(-1, calendar: calendar)
        guard calendar.component(.hour, from: now) >= firstHour else { return nil }
        // Weiter westlich ist es noch einmal gestern. Liegt der Merker weiter voraus, war die Uhr verstellt, und er zählt nicht.
        if let asked, asked >= today, asked <= today.adding(2, calendar: calendar) { return nil }
        let answered = Set(journal.filter { $0.day == answers }.map(\.tagID))
        return tags.shown(in: .night).contains { !answered.contains($0.id) } ? answers : nil
    }
}

/// Eine Menge mit Plus und Minus: nicht beantwortet, 0, ein Schritt, zwei Schritte. So lässt sich jede Antwort wieder löschen.
public enum JournalAmount {
    public static let most = 100_000.0
    public static func raised(_ value: Double?, by step: Double) -> Double? { value.map { min(rounded($0 + step), most) } ?? 0 }
    public static func lowered(_ value: Double?, by step: Double) -> Double? { value.flatMap { $0 > 0 ? max(rounded($0 - step), 0) : nil } }
    /// Auf Tausendstel, damit sich Schritte wie 0,1 nicht zu krummen Zahlen aufsummieren.
    private static func rounded(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }
}
