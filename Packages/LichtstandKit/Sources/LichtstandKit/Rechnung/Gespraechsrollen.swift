/// Regeln, nach denen das Gespräch von selbst rollt.
public enum ChatScroll {
    /// Was von einem zusammengehörenden Stück zu sehen sein muss, etwa einem Satz mit seinen Knöpfen.
    public enum Piece: Equatable, Sendable {
        /// Die Frage steht oben, alles darunter passt.
        case everything
        /// Das ganze Stück, dafür rutscht weg, was davor steht.
        case whole
        /// Selbst das Stück ist höher als der Platz, dann zählt sein Anfang.
        case start
    }

    /// `above`: alles zwischen dem oberen Rand und dem Stück, mit Abständen.
    public static func piece(visible: Double, above: Double, height: Double) -> Piece {
        if height > visible { return .start }
        return above + height > visible ? .whole : .everything
    }

    /// Welcher Punkt des Feldes (0 oben, 1 unten) auf denselben Punkt des sichtbaren Bereichs gehört, damit die Zeile mit der Schreibmarke ganz zu sehen ist.
    /// `nil`: Das ganze Feld passt. `lineEnd`: untere Kante der Zeile im Feld, `edge`: Abstand darunter.
    public static func anchor(visible: Double, field: Double, lineEnd: Double, edge: Double) -> Double? {
        guard visible > 0, field > visible else { return nil }
        return min(max(lineEnd + edge - visible, 0) / (field - visible), 1)
    }

    /// Gemessene Höhe in ganzen Punkten. Schwankt sie um weniger als einen Punkt, bleibt die alte, sonst gälte 411,99 nach 412 als neue Lage.
    public static func height(_ measured: Double, after old: Double) -> Double {
        abs(measured - old) < 1 ? old : measured.rounded()
    }

    /// Wie oft in einer Runde (Frage mit Antwort) gerollt wird. Danach bleibt das Gespräch stehen, auch wenn sich die Lage immer weiter ändert.
    /// Nur Vorsicht: Beobachtet wurde ein endloses Rollen nie, gemessen wurde immer genau ein Mal.
    public struct Round: Equatable, Sendable {
        public static let limit = 10
        public private(set) var count = 0
        private var turn = "", isSettled = false
        public init() {}

        public func isOpen(_ turn: String) -> Bool { turn != self.turn || (!isSettled && count < Self.limit) }
        /// Zählt mit. `false`: nicht mehr rollen.
        public mutating func roll(_ turn: String) -> Bool {
            guard isOpen(turn) else { return false }
            if turn != self.turn { self = Round(); self.turn = turn }
            count += 1
            return true
        }
        /// Zur Ruhe gekommen, oder der Nutzer rollt selbst.
        public mutating func settle(_ turn: String) {
            if turn != self.turn { self = Round(); self.turn = turn }
            isSettled = true
        }
    }
}
