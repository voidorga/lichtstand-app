import Foundation

// Die drei Ringe Belastung, Erholung und Schlaf. Jeder hat genau einen von drei Zuständen: sicher, geschätzt oder leer mit Grund.
// Den Ring zeichnet `RingTile` und schreibt „geschätzt“ dazu. Verlauf, Widgets und Uhr lesen `ScoreReading`, dort steht `isEstimated` neben der Zahl.
// `DayReport.recovery`, `.load` und `SleepReport.score` kennen allein sichere Werte. So bleibt Geschätztes von selbst aus Assistent, Export und Mitteilungen.

public enum RingKind: String, Sendable, CaseIterable, Identifiable {
    case load, recovery, sleep
    public var id: String { rawValue }
    public var name: String { switch self { case .load: "Belastung"; case .recovery: "Erholung"; case .sleep: "Schlaf" } }
}

/// Warum ein Wert nur geschätzt ist.
public enum EstimateReason: Codable, Sendable, Equatable {
    /// So viele Nächte zum Vergleich fehlen noch bis zum sicheren Wert.
    case nights(Int)
    /// Wie `nights`, aber ohne Versprechen: an einem früheren Tag oder wenn auch die Wachzeit fehlt. Dann macht die nächste Nacht den Wert nicht sicher.
    case fewNights(Int), nightsAndWake(Int)
    /// Die Quelle nennt nur die Schlafdauer. Das gilt für den Schlaf und für die Erholung, in der er mitzählt.
    case wakeUnknown
    /// Vom Tag sind nur Trainings bekannt.
    case trainingOnly

    public var text: String {
        switch self {
        case .nights(1): "Geschätzt aus wenigen Nächten. Mit einer weiteren Nacht mit HRV und Puls ist der Wert sicher."
        case .nights(let count): "Geschätzt aus wenigen Nächten. Nach \(count) weiteren Nächten mit HRV und Puls ist der Wert sicher."
        case .fewNights: "Geschätzt aus wenigen Nächten. Für einen sicheren Wert gab es noch zu wenige zum Vergleich."
        case .nightsAndWake: "Geschätzt aus wenigen Nächten. Für diese Nacht ist außerdem nur die Schlafdauer bekannt."
        case .wakeUnknown: "Geschätzt, weil für diese Nacht nur die Schlafdauer bekannt ist. Wie lange du wach warst, ist nicht gemessen."
        case .trainingOnly: "Geschätzt nur aus deinem Training. Puls und Schritte vom Rest des Tages fehlen."
        }
    }
}

/// Ein Bericht aus wenigen Messwerten. Öffentlich ist nur der Grund.
public struct Estimated<Report: Codable & Sendable>: Codable, Sendable {
    package let report: Report
    public let reason: EstimateReason
    package init(_ report: Report, _ reason: EstimateReason) { self.report = report; self.reason = reason }
}

/// Ein Bericht mit seinem Zustand.
public enum Rated<Report: Codable & Sendable>: Codable, Sendable {
    case sure(Report), estimated(Estimated<Report>), missing(RingGap)
    public var sureReport: Report? { if case .sure(let report) = self { report } else { nil } }
}

/// Warum ein Ring leer ist.
public enum RingGap: Codable, Sendable, Equatable {
    case night
    case recovery(RecoveryGap)
    /// Vom Tag gibt es weder Puls noch Schritte noch ein Training.
    case movement
    /// Es gibt nur ein Training ohne Puls und ohne Anstrengung.
    case effort

    /// Für VoiceOver am Ring.
    public var short: String {
        switch self { case .night, .movement: "keine Daten"; case .effort: "Anstrengung fehlt"; case .recovery(let gap): gap.short }
    }
    public var text: String {
        switch self {
        case .night: RecoveryGap.night.text
        case .recovery(let gap): gap.text
        case .movement: "Für diesen Tag fehlen Schritte, Trainings und Puls außerhalb des Schlafs."
        case .effort: "Für dein Training fehlt die Anstrengung. Trag sie ein, dann füllt sich der Ring."
        }
    }
    /// Ohne Apple Health hilft kein Rat zur Uhr.
    public func text(_ source: HealthSource) -> String {
        guard source == .unavailable else { return text }
        return switch self {
        case .night, .recovery: "Schlaf und Erholung brauchen Apple Health. Auf diesem Gerät gibt es das nicht."
        case .movement: "Für diesen Tag ist kein Training eingetragen."
        case .effort: text
        }
    }
}

/// Eine geschätzte Zahl, 0…100.
public struct EstimatedScore: Sendable, Equatable {
    package let value: Double
    package init(_ value: Double) { self.value = value }
}

/// Zustand eines Rings.
public enum Ring: Sendable, Equatable {
    case sure(Double), estimated(EstimatedScore, EstimateReason), missing(RingGap)

    /// Steht unter jedem geschätzten Ring.
    public static let mark = "geschätzt"
    public var isEstimated: Bool { if case .estimated = self { true } else { false } }
    public var gap: RingGap? { if case .missing(let gap) = self { gap } else { nil } }
    /// Zum Zeichnen in `RingTile`, dort steht „geschätzt“ dabei.
    package var shown: Double? {
        switch self { case .sure(let value): value; case .estimated(let score, _): score.value; case .missing: nil }
    }
    /// Für VoiceOver.
    public var spoken: String {
        switch self {
        case .sure(let value): "\(Text.number(value)) Prozent"
        case .estimated(let score, _): "\(Text.number(score.value)) Prozent, \(Self.mark)"
        case .missing(let gap): gap.short
        }
    }
}

/// Woher Messwerte kommen können.
public enum HealthSource: Sendable, Equatable {
    case connected
    /// Apple Health gibt es, die App wurde noch nicht damit verbunden.
    case notConnected
    /// Dieses Gerät hat kein Apple Health.
    case unavailable

    /// Steht ohne Apple Health dort, wo sonst ein Rat zur Uhr steht.
    public static let noHealth = "Dafür braucht Lichtstand Apple Health. Auf diesem Gerät gibt es das nicht."
}

/// Die drei Ringe eines Tages samt den Sätzen dazu, für die Übersicht und das Ende der Einrichtung.
public struct RingSet: Sendable, Equatable {
    public let load: Ring, recovery: Ring, sleep: Ring, source: HealthSource
    private let isToday: Bool, hasValues: Bool, hasTrained: Bool

    /// Für die Übersicht: Die Sätze wissen dann, ob es an anderen Tagen Werte gibt. Kurz nach Mitternacht ist der neue Tag leer, aber nicht der erste.
    public init(_ output: EngineOutput, on day: DayKey, today: DayKey, source: HealthSource) {
        let report = output.days[day], own = RingSet(report, source: source)
        self.init(load: own.load, recovery: own.recovery, sleep: own.sleep, source: source, isToday: day == today,
                  hasValues: output.days.values.contains { $0.isMeasured }, hasTrained: output.days.values.contains { $0.loadRing.gap != .movement })
    }
    /// Nur dieser Tag, etwa solange noch nichts gerechnet ist.
    public init(_ report: DayReport?, source: HealthSource) {
        self.init(load: report?.loadRing ?? .missing(.movement), recovery: report?.recoveryRing ?? .missing(.recovery(.night)), sleep: report?.sleepRing ?? .missing(.night), source: source)
    }
    init(load: Ring, recovery: Ring, sleep: Ring, source: HealthSource, isToday: Bool = true, hasValues: Bool = false, hasTrained: Bool = false) {
        self.load = load; self.recovery = recovery; self.sleep = sleep; self.source = source; self.isToday = isToday; self.hasValues = hasValues; self.hasTrained = hasTrained
    }

    public subscript(kind: RingKind) -> Ring { switch kind { case .load: load; case .recovery: recovery; case .sleep: sleep } }
    private var all: [Ring] { [load, recovery, sleep] }
    public var isEmpty: Bool { all.allSatisfy { $0.gap != nil } }

    /// Satz unter „Alles bereit“ am Ende der Einrichtung.
    public var intro: String {
        if source == .unavailable { return "Auf diesem Gerät gibt es kein Apple Health. Schlaf und Erholung bleiben leer, Belastung zählt ab deinem ersten Training." }
        if isEmpty, hasValues { return "Für heute gibt es noch keine Werte. Sobald Apple Health welche liefert, füllen sich deine Ringe." }
        if isEmpty { return "Noch fehlen Messwerte. Sobald Apple Health welche liefert, füllen sich deine Ringe." }
        let nightsAreSure = [recovery, sleep].allSatisfy { if case .sure = $0 { true } else { false } }
        return nightsAreSure ? "Deine ersten Werte sind da." : "Deine ersten Werte sind da. Nach ein paar Nächten werden sie genauer."
    }

    /// Karte, wenn für den Tag gar nichts da ist. Fehlt nur die Anstrengung zu einem Training, sagt es `reasons`.
    /// Frühere Tage bekommen sie nur ohne Apple Health, sonst sagt es dort die Übersicht.
    public var emptyNote: (title: String, text: String)? {
        guard isEmpty, load.gap == .movement else { return nil }
        if source == .unavailable {
            let needs = "Schlaf und Erholung brauchen Apple Health."
            if !isToday { return ("Keine Belastung an diesem Tag", "Für diesen Tag ist kein Training eingetragen. \(needs)") }
            return hasTrained ? ("Heute noch keine Belastung", "Trag ein Training ein, dann füllt sich der Ring. \(needs)")
                : ("Noch keine Belastung", "Trag ein Training ein, dann füllt sich der erste Ring. \(needs)")
        }
        guard isToday else { return nil }
        if hasValues { return ("Für heute gibt es noch keine Werte", "Sobald Apple Health welche liefert, füllen sich deine Ringe.") }
        return ("Noch keine Messwerte", "Sobald Apple Health Werte liefert, füllen sich deine Ringe. Den Zugriff erlaubst du in der App Health: Profilbild, dann „Apps“.")
    }

    /// Je Grund ein Satz, warum ein Ring leer ist. Fehlt die Nacht, gilt ein Satz für Schlaf und Erholung.
    public var reasons: [String] {
        var result: [String] = []
        if let gap = load.gap {
            if gap != .movement || source == .connected { result.append("Belastung: \(gap.text)") }
            else if hasTrained { result.append(isToday ? "Belastung: Für heute ist noch kein Training eingetragen." : "Belastung: Für diesen Tag ist kein Training eingetragen.") }
            else { result.append("Belastung zählt ab deinem ersten Training.") }
        }
        if source != .connected, sleep.gap != nil, recovery.gap != nil { return result + ["Schlaf und Erholung brauchen Apple Health."] }
        switch (sleep.gap, recovery.gap) {
        case (let night?, .recovery(.night)?): result.append("Schlaf und Erholung: \(night.text)")
        case (let night?, let other): result.append("Schlaf: \(night.text)"); if let other { result.append("Erholung: \(other.text)") }
        case (nil, let gap?): result.append("Erholung: \(gap.text)")
        case (nil, nil): break
        }
        return result
    }
}

public extension DayReport {
    var loadRing: Ring { Self.ring(ratedLoad, \.score) }
    var recoveryRing: Ring { Self.ring(ratedRecovery, \.score) }
    var sleepRing: Ring {
        guard let sleep else { return .missing(.night) }
        if let score = sleep.score { return .sure(score) }
        return sleep.estimate.map { .estimated(EstimatedScore($0.report.score), $0.reason) } ?? .missing(.night)
    }
    /// Ob etwas gemessen wurde. Selbst eingetragene Trainings zählen nicht: Wer nur die hat, soll weiter lesen, wie der Zugriff auf Apple Health geht.
    internal var isMeasured: Bool {
        if sleep != nil || vitals.contains(where: { $0.value != nil }) { return true }
        return switch ratedLoad {
        case .sure: true
        case .estimated(let estimate): estimate.zoneMinutes.contains { $0 > 0 }
        case .missing: false
        }
    }
    private static func ring<Report>(_ rated: Rated<Report>, _ score: (Report) -> Double) -> Ring {
        switch rated {
        case .sure(let report): .sure(score(report))
        case .estimated(let estimate): .estimated(EstimatedScore(score(estimate.report)), estimate.reason)
        case .missing(let gap): .missing(gap)
        }
    }
}

public extension Estimated where Report == RecoveryReport {
    /// Für die Seite „Erholung“, die „geschätzt“ darüber schreibt.
    var parts: [ScorePart] { report.parts }
}

public extension Estimated where Report == LoadReport {
    /// Im Training gemessen, daran ist nichts geschätzt.
    var zoneMinutes: [Double] { report.zoneMinutes }
}
