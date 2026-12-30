import Foundation

/// Bewegung einer Zahl auf Walzen: Alle Ziffern laufen schnell an, werden langsamer und bleiben von links nach rechts stehen.
/// Die Zeit läuft gleichmäßig von 0 bis 1. Am Ende steht genau der übergebene Text da.
public struct DigitReel: Sendable, Equatable {
    public struct Wheel: Sendable, Equatable {
        public let target: Int
        /// Ziffern bis zum Stillstand, die letzte ist `target`.
        let total: Double
        let end: Double

        private func progress(_ time: Double) -> Double { min(max(time / end, 0), 1) }
        /// Gelaufene Ziffern. Der Nachkommateil ist der Weg zur nächsten.
        public func position(at time: Double) -> Double { total * (1 - pow(1 - progress(time), 3)) }
        /// 1 beim Start, 0 im Stillstand.
        public func speed(at time: Double) -> Double { pow(1 - progress(time), 2) }
    }
    public enum Sign: Sendable, Equatable {
        case digit(Wheel), mark(String)
        var wheel: Wheel? { if case .digit(let wheel) = self { wheel } else { nil } }
    }

    public let signs: [Sign]
    /// Wann es zu spüren ist: erst gleichmäßig, dann bei jeder der letzten Ziffern und dadurch immer langsamer.
    let ticks: [Double]
    private let last: Wheel?

    public init(_ text: String) {
        let count = text.filter { $0.wholeNumberValue != nil }.count
        var place = 0
        signs = text.map { sign in
            guard let digit = sign.wholeNumberValue else { return .mark(String(sign)) }
            defer { place += 1 }
            let end = count > 1 ? 0.6 + 0.4 * Double(place) / Double(count - 1) : 1
            return .digit(Wheel(target: digit, total: Double(digit + 10 * (2 + place)), end: end))
        }
        last = signs.compactMap(\.wheel).last
        guard let last else { ticks = []; return }
        // Zeitpunkt, an dem der letzten Walze noch so viele Ziffern fehlen.
        func time(left: Double) -> Double { 1 - cbrt(left / last.total) }
        let slow = stride(from: 10.0, through: 1, by: -1).map(time), step = slow[1] - slow[0]
        ticks = stride(from: (slow[0] / step).rounded(.down), through: 1, by: -1).map { slow[0] - $0 * step } + slow
    }

    /// Weg der letzten Walze von 0 bis 1. Was mitläuft, kommt mit ihr an.
    public func progress(at time: Double) -> Double { last.map { $0.position(at: time) / $0.total } ?? 1 }
    public func tickCount(at time: Double) -> Int { ticks.count { $0 <= time } }
}
