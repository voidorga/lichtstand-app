import Foundation

/// Karte „Im Netz suchen“ in einer Antwort. Was in `question` steht, steht im Feld, und nur das geht beim Antippen von „Suchen“ hinaus.
public struct ResearchCard: Codable, Sendable, Equatable {
    public enum State: Codable, Sendable, Equatable {
        case open, searching
        /// Angefangen, aber ohne Ergebnis geblieben. Warum, weiß die App nicht: Sie wurde beendet, oder etwa die Zustimmung fiel weg.
        case cut
        case declined
        /// Kennung des Fehlers, bei einem aufgebrauchten Kontingent mit dem Ende der Sperre.
        case failed(String, until: Date?)
        /// Gesucht, aber ohne eine Quelle, die sich zeigen lässt.
        case nothing
        /// Dasselbe, aber Claude verweist statt auf Quellen auf Hilfe. Die Karte führt dann ins Gespräch, damit die KI es dort selbst sagt.
        case nothingAskInChat
        case found(WebFindings)

        /// `needsHelp`: Der Server meldet `needs_help`. Neben einem Ergebnis ändert das nichts.
        public init(_ findings: WebFindings?, needsHelp: Bool) { self = findings.map { Self.found($0) } ?? (needsHelp ? .nothingAskInChat : .nothing) }
    }
    /// Was der Assistent vorgeschlagen hat.
    public let proposed: String
    public private(set) var question: String
    public private(set) var state = State.open

    public init(_ proposed: String) { self.proposed = proposed; question = proposed }

    public var isSearching: Bool { state == .searching }
    public var isEdited: Bool { question != proposed }
    /// Das Feld ist da. Während der Suche und danach steht fest, wonach gesucht wurde.
    public var isEditable: Bool { switch state { case .open, .cut, .failed, .nothing, .nothingAskInChat: true; case .searching, .declined, .found: false } }

    public mutating func type(_ text: String) { if isEditable { question = text } }
    /// Liefert `false`, wenn es gerade nichts zu suchen gibt, etwa beim zweiten Tipp auf „Suchen“.
    public mutating func begin(_ sent: String) -> Bool {
        guard isEditable else { return false }
        question = sent; state = .searching
        return true
    }
    public mutating func stop() { if isSearching { state = .open } }
    /// Nur, solange gesucht wird: Nach „Abbrechen“ kommt nichts mehr an.
    public mutating func end(_ new: State) { if isSearching { state = new } }
    public mutating func decline() { if isEditable { state = .declined } }
    public mutating func reopen() { if state == .declined { state = .open } }

    /// Der Satz, wenn keine Quelle dabei war. Mit Rat nur, solange das Gespräch weitergeht.
    public func noSourceText(canContinue: Bool) -> String? {
        let text = "Dazu gibt es keine Quelle, die sich hier zeigen lässt."
        switch state {
        case .nothing: return canContinue ? text + " Stell die Frage anders." : text
        case .nothingAskInChat: return canContinue ? text + " Frag mich das direkt im Gespräch." : text
        case .open, .searching, .cut, .declined, .failed, .found: return nil
        }
    }

    /// Wie sie nach dem Laden dasteht. Von selbst sucht niemand noch einmal.
    public var loaded: ResearchCard { var card = self; if isSearching { card.state = .cut }; return card }
}
