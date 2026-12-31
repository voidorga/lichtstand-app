/// Der quadratische Ausschnitt eines Fotos, den der Kreis zeigt. Alle Maße in Pixeln des Fotos.
public struct PhotoCrop: Sendable, Equatable {
    public let width: Double, height: Double
    /// 1: Die kürzere Seite füllt den Kreis.
    public private(set) var zoom = 1.0
    private var centerX: Double, centerY: Double

    /// Stärker vergrößert wäre auf dem Bild nichts mehr zu erkennen. Ein sehr kleines Foto lässt sich gar nicht vergrößern.
    public var largestZoom: Double { max(1, min(5, min(width, height) / 160)) }
    public var side: Double { min(width, height) / zoom }
    public var left: Double { centerX - side / 2 }
    public var top: Double { centerY - side / 2 }

    /// `nil`: Das Foto hat keine Fläche.
    public init?(width: Double, height: Double) {
        guard width >= 1, height >= 1, width.isFinite, height.isFinite else { return nil }
        self.width = width; self.height = height
        centerX = width / 2; centerY = height / 2
    }

    /// Schiebt das Foto unter dem Kreis, als Anteil von dessen Breite. Der Kreis bleibt immer ganz gefüllt.
    public mutating func move(right: Double, down: Double) {
        guard right.isFinite, down.isFinite else { return }
        centerX -= right * side; centerY -= down * side
        settle()
    }

    /// Vergrößert um die Mitte des Kreises.
    public mutating func magnify(by factor: Double) {
        guard factor.isFinite, factor > 0 else { return }
        zoom = min(max(zoom * factor, 1), largestZoom)
        settle()
    }

    public func moved(right: Double, down: Double) -> PhotoCrop { var new = self; new.move(right: right, down: down); return new }
    public func magnified(by factor: Double) -> PhotoCrop { var new = self; new.magnify(by: factor); return new }

    private mutating func settle() {
        centerX = min(max(centerX, side / 2), width - side / 2)
        centerY = min(max(centerY, side / 2), height - side / 2)
    }

    /// Längere Kante, auf die ein Foto vor dem Zuschneiden verkleinert wird. Große Fotos füllen so nicht den Speicher, und von einem sehr
    /// breiten bleibt die kurze Seite scharf genug für ein Bild mit `target` Pixeln.
    public static func workingSide(width: Double, height: Double, target: Double) -> Double {
        let long = max(width, height), short = min(width, height)
        guard short >= 1, long.isFinite else { return target }
        return min(long, 8 * target, max(3 * target, target * long / short)).rounded()
    }
}
