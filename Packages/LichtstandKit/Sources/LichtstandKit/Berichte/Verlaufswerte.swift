import Foundation

/// Ein Wert von Belastung, Erholung oder Schlaf für Verlauf, Widgets und Uhr. Wer die Zahl zeigt, zeigt auch `isEstimated`: mit Wort, in kleinen Formaten mit „~“.
/// Assistent, eigene KI, Export für die KI und Mitteilungen lesen diesen Typ nie (`Scripts/pruefe.sh`).
public struct ScoreReading: Codable, Sendable, Hashable {
    public let value: Double, isEstimated: Bool
    public init(_ value: Double, isEstimated: Bool = false) { self.value = value; self.isEstimated = isEstimated }

    /// „62“ oder „~62“, wo für das Wort kein Platz ist.
    public func short(_ text: String) -> String { isEstimated ? "~" + text : text }
    /// Für VoiceOver und überall, wo Platz ist: „62 %, geschätzt“.
    public func full(_ text: String) -> String { isEstimated ? "\(text), \(Ring.mark)" : text }

    /// So viele sichere Werte genügen für ein Mittel ohne Schätzungen.
    static let enough = 3
    /// Mittel eines Zeitraums. Ab drei sicheren Werten zählen nur sie. Sind es weniger, zählen geschätzte mit, und das Mittel heißt selbst geschätzt.
    public static func mean(_ all: [ScoreReading]) -> ScoreReading? {
        let sure = all.filter { !$0.isEstimated }, counted = sure.count >= enough ? sure : all
        return Maths.mean(counted.map(\.value)).map { ScoreReading($0, isEstimated: counted.contains(where: \.isEstimated)) }
    }

    /// Ein Stück der Linie von Punkt `first` bis Punkt `last`. Berührt ein Strich einen geschätzten Tag, ist auch er geschätzt.
    public struct Stretch: Sendable, Equatable, Identifiable {
        public let first: Int, last: Int, isEstimated: Bool
        public var id: Int { first }
        public var range: ClosedRange<Int> { first...last }
    }
    /// Die Stücke hängen aneinander: Das nächste beginnt an dem Punkt, an dem das vorige endet.
    public static func stretches(_ isEstimated: [Bool]) -> [Stretch] {
        var result: [Stretch] = []
        for index in isEstimated.indices.dropFirst() {
            let kind = isEstimated[index - 1] || isEstimated[index]
            if let open = result.last, open.isEstimated == kind { result[result.count - 1] = Stretch(first: open.first, last: index, isEstimated: kind) }
            else { result.append(Stretch(first: index - 1, last: index, isEstimated: kind)) }
        }
        return result
    }
}

public extension DayReport {
    /// Sicherer oder geschätzter Wert, `nil` bei leerem Ring.
    func reading(_ kind: RingKind) -> ScoreReading? { RingSet(self, source: .connected)[kind].reading }
    /// Welche der drei Werte nur geschätzt sind, ohne Zahl. Das darf auch der eigene Assistent wissen.
    var onlyEstimated: Set<RingKind> {
        let rings = RingSet(self, source: .connected)
        return Set(RingKind.allCases.filter { rings[$0].isEstimated })
    }
    /// Bitte um die Anstrengung, solange ein Training weder Puls noch Anstrengung hat.
    var openEffort: String? {
        briefings.first { if case .unrated? = $0.facts?.kind { true } else { false } }?.text
    }
}

extension Ring {
    var reading: ScoreReading? {
        switch self {
        case .sure(let value): ScoreReading(value)
        case .estimated(let score, _): ScoreReading(score.value, isEstimated: true)
        case .missing: nil
        }
    }
}

public extension Snapshot {
    /// Wert für Widgets und Uhr. `sleep`, `recovery` und `load` selbst bleiben den sicheren Werten vorbehalten: Eine ältere Uhr-App, die von Schätzungen
    /// nichts weiß, zeigt so „keine Daten“ statt einer Zahl ohne „geschätzt“.
    func reading(_ kind: RingKind) -> ScoreReading? {
        let (sure, estimate): (Double?, Double?) = switch kind {
        case .load: (load, estimates.load)
        case .recovery: (recovery, estimates.recovery)
        case .sleep: (sleep, estimates.sleep)
        }
        return sure.map { ScoreReading($0) } ?? estimate.map { ScoreReading($0, isEstimated: true) }
    }

    #if DEBUG
    /// Für Bilder von Widgets und Uhr: derselbe Stand, alle drei Werte nur geschätzt.
    var withEverythingEstimated: Snapshot {
        var copy = self
        copy.estimates = Estimates(load: load, recovery: recovery, sleep: sleep)
        copy.load = nil; copy.recovery = nil; copy.sleep = nil; copy.targetLow = nil; copy.targetHigh = nil
        return copy
    }
    #endif
}
