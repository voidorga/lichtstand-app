import Foundation

/// Glatte Linien für eine Diagrammachse, dazu so viele Nachkommastellen, dass an jeder Linie eine andere Zahl steht.
public struct AxisScale: Sendable, Equatable {
    public let values: [Double], digits: Int

    /// `wholeSteps`: nur ganze Schritte, z. B. bei Minuten. `maximum`: höchstens so viele Linien.
    public init(_ bounds: ClosedRange<Double>, maximum: Int = 5, wholeSteps: Bool = false) {
        let low = bounds.lowerBound, high = bounds.upperBound, height = high - low
        guard height.isFinite, height > 0, maximum > 1 else { values = []; digits = 0; return }
        var power = Int(floor(log10(height / Double(maximum)))) - 1
        if wholeSteps { power = max(power, 0) }
        while true {
            let unit = pow(10, Double(power))
            for factor in [1.0, 2.0, 5.0] {
                let step = factor * unit
                // Der kleine Zuschlag fängt Rundungsfehler ab, damit eine Linie genau am Rand nicht fehlt.
                let first = (low / step - 1e-9).rounded(.up), last = (high / step + 1e-9).rounded(.down)
                if last - first + 1 <= Double(maximum) {
                    // „+ 0“ macht aus der −0, die beim Aufrunden entsteht, eine 0. Sonst stünde „-0“ an der Linie.
                    values = last < first ? [] : stride(from: first, through: last, by: 1).map { $0 * step + 0 }
                    digits = max(0, -power)
                    return
                }
            }
            power += 1
        }
    }
}
