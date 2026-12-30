import Foundation

/// Messwerte im Speicher. Laden dauert, währenddessen trägt der Nutzer weiter ein, schaltet den Demo-Modus um oder löscht alles.
/// Ein Ladeergebnis zählt deshalb nur, wenn nichts davon passiert ist; der Beleg dafür ist ein `Ticket` vom Beginn.
public struct RecordCache: Sendable {
    public struct Ticket: Sendable { fileprivate let source: Int, writes: Int }
    public enum Outcome: Sendable {
        case taken
        /// Es kam ein Eintrag dazu, den das Ergebnis noch nicht kennen muss: neu laden.
        case outdated
        /// Demo-Modus umgeschaltet oder alles gelöscht: Ergebnis wegwerfen.
        case foreign
    }

    public private(set) var records: [DayKey: DayRecord] = [:]
    /// Beleg, dass seit dem letzten `reset` ein Laden geklappt hat. Nur `take` stellt ihn aus, und ohne ihn lässt sich nichts
    /// veröffentlichen: Vorher sind es nur eigene Einträge, und Widgets und Uhr behalten ihren letzten Stand.
    public struct Loaded: Sendable { fileprivate init() {} }
    public private(set) var loaded: Loaded?
    /// Das letzte gelungene Laden geschah mit Zugriff auf Apple Health. Ohne ihn gelingt es auch, aber leer.
    private var hadAccess = false
    /// So viele Tage hat das letzte gelungene Laden gelesen. Scheitert eins mit mehr Tagen, bleibt es dabei.
    public private(set) var readDays = 0
    /// Trainings aus Apple Health kennt die App noch nicht: Kein Laden hat geklappt, oder nur eins ohne Zugriff. Einzige Quelle dafür,
    /// ob Planänderungen auf ein Lesen warten und ob nach einem gescheiterten ein Haken fehlen kann.
    public var lacksValues: Bool { loaded == nil || !hadAccess }
    private var source = 0, writes = 0, openWrites = 0

    public init() {}

    public var ticket: Ticket { Ticket(source: source, writes: writes) }
    public func isCurrent(_ ticket: Ticket) -> Bool { ticket.source == source }
    /// Seit dem Ticket weder andere Herkunft noch ein Schreiben.
    public func isUnchanged(_ ticket: Ticket) -> Bool { isCurrent(ticket) && ticket.writes == writes && openWrites == 0 }

    /// `hasAccess`: Apple Health war beim Beginn des Ladens schon nach Zugriff gefragt. `days`: so viele Tage hat es gelesen. Beide haben absichtlich keinen Vorgabewert.
    public mutating func take(_ loaded: [DayKey: DayRecord], hasAccess: Bool, days: Int, for ticket: Ticket) -> Outcome {
        guard isCurrent(ticket) else { return .foreign }
        guard ticket.writes == writes, openWrites == 0 else { return .outdated }
        records = loaded; self.loaded = Loaded(); hadAccess = hasAccess; readDays = days
        return .taken
    }

    /// Ein Tag samt der Einträge, die nur in der App liegen, ohne auf die Berichte zu warten.
    public func day(_ day: DayKey, with own: [LocalValue], body: [BodyResult] = []) -> DayRecord? {
        var result: [DayKey: DayRecord] = [:]
        result[day] = records[day]
        for value in own where DayKey(value.date) == day { result.add(value) }
        result.add(body.filter { $0.day == day })
        return result[day]
    }

    /// Andere Herkunft der Daten: Alles Bisherige und alles, was noch lädt, gilt nicht mehr.
    public mutating func reset() { source += 1; openWrites = 0; records = [:]; loaded = nil; hadAccess = false; readDays = 0 }

    /// Vor dem Schreiben nach Apple Health; jedes `beginWrite` braucht ein `endWrite`.
    public mutating func beginWrite() -> Ticket { openWrites += 1; return ticket }

    /// Nach dem Schreiben. `change` trägt den Wert sofort hier ein, `nil` heißt: nicht angenommen.
    public mutating func endWrite(_ ticket: Ticket, _ change: ((inout [DayKey: DayRecord]) -> Void)?) {
        guard isCurrent(ticket) else { return }
        openWrites -= 1
        guard let change else { return }
        writes += 1
        change(&records)
    }
}
