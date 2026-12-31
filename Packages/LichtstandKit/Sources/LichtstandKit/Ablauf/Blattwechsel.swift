/// Welches Blatt offen ist und welches danach kommt. Nie liegen zwei übereinander, und keins geht verloren oder doppelt auf.
public struct SheetFlow<Page> {
    public var sheet: Page?
    /// Kommt, sobald das offene Blatt zu ist.
    public private(set) var next: Page?
    /// Kommt wieder, wenn das nächste Blatt zu ist.
    private var origin: Page?
    public init() {}

    /// Schließt das offene Blatt und zeigt erst danach das gewünschte. Ein zweiter Tipp während des Schließens vergisst nicht, wohin es zurückgeht.
    public mutating func openAlone(_ wanted: Page, returningTo origin: Page?) {
        if next == nil { self.origin = origin }
        next = wanted; sheet = nil
    }
    /// Öffnet ein Blatt. Schließt gerade eines, tritt es an die Stelle des wartenden: Mitten im Schließen nähme iOS es nicht an.
    public mutating func show(_ wanted: Page) {
        origin = nil
        if next == nil { sheet = wanted } else { next = wanted }
    }
    /// Wie `show`, aber ein offenes Blatt schließt vorher ganz und kommt nicht wieder. Für ein Blatt mit eigenen Blättern darüber, etwa das laufende
    /// Training: Tauschte iOS es an Ort und Stelle aus, gingen die darüber verloren oder blieben stehen.
    public mutating func replace(with wanted: Page) {
        origin = nil
        guard sheet != nil else { show(wanted); return }
        next = wanted; sheet = nil
    }
    /// Ein Blatt ist ganz zu.
    public mutating func closed() {
        // Etwas anderes ist schon offen.
        guard sheet == nil else { next = nil; origin = nil; return }
        if let next { self.next = nil; sheet = next } else if let origin { self.origin = nil; sheet = origin }
    }
}
