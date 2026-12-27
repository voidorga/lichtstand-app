import Foundation

/// Stelle eines Werts auf der senkrechten Skala der Wertekachel. Der übliche Bereich nimmt immer denselben Teil ein, so sind alle Kacheln vergleichbar.
public enum UsualRange {
    /// Teil der Skala, den der übliche Bereich einnimmt, 0 ist unten.
    public static let shown = 0.2...0.8

    /// 0…1. Weit außerhalb bleibt der Punkt am Ende der Skala stehen.
    public static func place(_ value: Double, in usual: ClosedRange<Double>) -> Double {
        let width = usual.upperBound - usual.lowerBound
        guard value.isFinite, width.isFinite, width > 0 else { return value < usual.lowerBound ? 0 : value > usual.upperBound ? 1 : 0.5 }
        let place = shown.lowerBound + (value - usual.lowerBound) / width * (shown.upperBound - shown.lowerBound)
        return min(max(place, 0), 1)
    }
}
