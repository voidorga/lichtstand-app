// Angefangene Notizen im laufenden Krafttraining. Bewusst nicht `Codable`: Sie stehen nur im Speicher und gehen nirgends hin.

/// Die Texte eines Notizblatts. `other`: der zweite, der schon an anderer Stelle steht, etwa in der Routine.
public struct NoteTexts: Equatable, Sendable {
    public var main: String, other: String
    public init(main: String = "", other: String = "") { self.main = main; self.other = other }
}

/// Schließt etwas anderes das Blatt, etwa eine angetippte Mitteilung, steht der Text beim nächsten Öffnen wieder da. Leer wird es erst mit `drop`.
public struct NoteDrafts<Topic: Hashable> {
    private struct Draft { let before: NoteTexts, now: NoteTexts }
    private var kept: [Topic: Draft] = [:]
    public init() {}

    /// `before`: was beim Öffnen des Blatts dastand. Ohne Unterschied gibt es keinen Entwurf.
    public mutating func keep(_ now: NoteTexts, before: NoteTexts, for topic: Topic) { kept[topic] = now == before ? nil : Draft(before: before, now: now) }
    public mutating func drop(_ topic: Topic) { kept[topic] = nil }

    /// Was im Blatt steht. Nur selbst Geändertes geht dem Gespeicherten vor, sonst überschriebe „Sichern“ eine inzwischen geänderte Notiz der Routine.
    /// Gibt es den zweiten Text nicht mehr, fehlt auch sein Feld.
    public func texts(for topic: Topic, stored: NoteTexts) -> NoteTexts {
        guard let draft = kept[topic] else { return stored }
        return NoteTexts(main: draft.now.main == draft.before.main ? stored.main : draft.now.main,
                         other: stored.other.isEmpty || draft.now.other == draft.before.other ? stored.other : draft.now.other)
    }
}
