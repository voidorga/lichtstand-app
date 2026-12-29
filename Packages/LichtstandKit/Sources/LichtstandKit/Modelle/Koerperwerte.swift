import Foundation

/// Werte vom Körper, die man selbst einträgt. Laborwerte aus dem Blut stehen getrennt davon in `LabCatalog`.
public enum BodyKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case weight, bodyFat, leanMass, muscleMass, bodyWater, boneMass, visceralFat, waist, bmi, bloodPressure, bloodGlucose
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .weight: "Gewicht"
        case .bodyFat: "Körperfett"
        case .leanMass: "Magermasse"
        case .muscleMass: "Muskelmasse"
        case .bodyWater: "Körperwasser"
        case .boneMass: "Knochenmasse"
        case .visceralFat: "Viszeralfett"
        case .waist: "Bauchumfang"
        case .bmi: "BMI"
        case .bloodPressure: "Blutdruck"
        case .bloodGlucose: "Blutzucker"
        }
    }

    /// Einheiten zur Wahl. In der ersten nimmt Apple Health den Wert an.
    public var units: [String] {
        switch self {
        case .weight, .leanMass, .boneMass: ["kg"]
        case .bodyFat: ["%"]
        case .muscleMass: ["kg", "%"]
        case .bodyWater: ["%", "l"]
        case .visceralFat: ["Stufe", "cm²"]
        case .waist: ["cm"]
        case .bmi: [""]
        case .bloodPressure: ["mmHg"]
        case .bloodGlucose: ["mg/dl", "mmol/l"]
        }
    }

    /// Welche Werte Apple Health kennt und zusammen erfragt. Für die übrigen hat es keine Datenart, sie bleiben in Lichtstand.
    public enum HealthGroup: Sendable, CaseIterable { case body, bloodPressure, bloodGlucose }
    public var healthGroup: HealthGroup? {
        switch self {
        case .weight, .bodyFat, .leanMass, .waist, .bmi: .body
        case .bloodPressure: .bloodPressure
        case .bloodGlucose: .bloodGlucose
        case .muscleMass, .bodyWater, .boneMass, .visceralFat: nil
        }
    }

    /// Schwankt am selben Tag und wird oft mehrmals gemessen. Dann gehört die Uhrzeit dazu, und in den Verlauf geht der Schnitt.
    public var isMomentary: Bool { self == .bloodPressure || self == .bloodGlucose }

    /// Was bei Menschen vorkommt. Außerhalb liegt fast immer ein Tippfehler vor.
    public func limits(in unit: String) -> ClosedRange<Double> {
        switch self {
        case .weight: 20...350
        case .bodyFat: 2...75
        case .leanMass: 15...200
        case .muscleMass: unit == "%" ? 10...90 : 5...150
        case .bodyWater: unit == "l" ? 10...120 : 20...85
        case .boneMass: 0.5...10
        case .visceralFat: unit == "cm²" ? 1...600 : 1...60
        case .waist: 30...250
        case .bmi: 8...100
        case .bloodPressure: 50...280
        case .bloodGlucose: unit == "mmol/l" ? 1.1...33.3 : 20...600
        }
    }
    /// Unterer Blutdruckwert.
    public static let lowerPressure = 20.0...180.0

    /// Milligramm je Deziliter in einem Millimol je Liter.
    static let glucoseFactor = 18.0156
}

/// Ein selbst eingetragener Wert. Beim Blutdruck ist `value` der obere und `lower` der untere.
public struct BodyResult: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID, kind: BodyKind, value: Double, lower: Double?, unit: String, date: Date
    /// Steigt mit jeder Änderung. In Apple Health gewinnt so immer die neuere Fassung, auch nach einem zweiten Versuch.
    public var changed: Date

    public init(id: UUID = UUID(), kind: BodyKind, value: Double, lower: Double? = nil, unit: String? = nil, date: Date, changed: Date = Date()) {
        self.id = id; self.kind = kind; self.value = value; self.lower = lower; self.unit = unit ?? kind.units[0]; self.date = date; self.changed = changed
    }

    public var day: DayKey { DayKey(date) }

    /// In der Einheit, die Apple Health und die Verläufe benutzen.
    public var standard: BodyResult {
        guard kind == .bloodGlucose, unit == "mmol/l" else { return self }
        var copy = self
        copy.value = (value * BodyKind.glucoseFactor).rounded(); copy.unit = "mg/dl"
        return copy
    }

    /// Dieselbe Messung, nur noch einmal eingetragen oder eingelesen. Blutdruck und Blutzucker können sich am selben Tag gleichen, ohne dieselbe Messung zu sein.
    public func isSameMeasurement(as other: BodyResult) -> Bool {
        let one = standard, two = other.standard
        guard one.kind == two.kind, one.unit == two.unit, one.day == two.day, abs(one.value - two.value) < 0.05, abs((one.lower ?? 0) - (two.lower ?? 0)) < 0.05 else { return false }
        return !kind.isMomentary || abs(one.date.timeIntervalSince(two.date)) < 60
    }
}

/// Ein Eintrag in der Liste der eigenen Werte.
public struct BodyEntry: Sendable, Identifiable, Hashable {
    /// `phone`: nur in Lichtstand. `health`: in Apple Health, dort liegt der einzige Stand.
    public enum Place: Sendable { case phone, health }
    public var result: BodyResult, place: Place
    public var id: UUID { result.id }
    public init(_ result: BodyResult, _ place: Place) { self.result = result; self.place = place }
}

public extension [DayKey: DayRecord] {
    /// Rechnet Werte ein, die Apple Health noch fehlen. Was es für den Tagesverlauf nicht gibt, bleibt in der Liste.
    mutating func add(_ results: [BodyResult]) {
        for (day, all) in [DayKey: [BodyResult]](grouping: results, by: \.day) {
            for (kind, same) in [BodyKind: [BodyResult]](grouping: all.map(\.standard), by: \.kind) {
                guard let last = same.max(by: { $0.date < $1.date }) else { continue }
                let mean = same.reduce(0) { $0 + $1.value } / Double(same.count)
                switch kind {
                case .weight: self[day, default: DayRecord(day: day)].weightKg = last.value
                case .bodyFat: self[day, default: DayRecord(day: day)].bodyFat = last.value / 100
                case .leanMass: self[day, default: DayRecord(day: day)].leanMassKg = last.value
                case .bloodGlucose: self[day, default: DayRecord(day: day)].bloodGlucose = mean
                case .bloodPressure:
                    self[day, default: DayRecord(day: day)].systolic = mean
                    self[day, default: DayRecord(day: day)].diastolic = same.reduce(0) { $0 + ($1.lower ?? 0) } / Double(same.count)
                case .muscleMass, .bodyWater, .boneMass, .visceralFat, .waist, .bmi: break
                }
            }
        }
    }
}

// MARK: Eintragen

/// Was an einer Eingabe nicht stimmt.
public enum BodyIssue: Equatable, Sendable {
    case notANumber
    /// Außerhalb des Möglichen. `maybe`: dieselben Ziffern mit Komma, wenn das passen würde.
    case implausible(maybe: String?)
    /// Beim Blutdruck fehlt der obere oder der untere Wert.
    case incomplete
    /// Der untere Wert muss kleiner sein als der obere.
    case reversed
}

/// Eine Zeile beim Eintragen.
public struct BodyDraft: Sendable, Equatable, Identifiable {
    public let kind: BodyKind
    public var unit: String, text = "", lowerText = ""
    public var id: String { kind.id }

    public init(_ kind: BodyKind) { self.kind = kind; unit = kind.units[0] }
    public init(_ result: BodyResult) {
        kind = result.kind; unit = result.unit; text = BodyText.input(result.value, kind, unit); lowerText = result.lower.map { BodyText.input($0, kind, unit) } ?? ""
    }

    public var isEmpty: Bool { Self.isBlank(text) && (kind != .bloodPressure || Self.isBlank(lowerText)) }

    /// `nil` auch bei einem leeren Feld.
    public var issue: BodyIssue? {
        guard !isEmpty else { return nil }
        guard kind == .bloodPressure else { return Self.issue(text, limits: kind.limits(in: unit)) }
        if Self.isBlank(text) || Self.isBlank(lowerText) { return .incomplete }
        if let issue = Self.issue(text, limits: kind.limits(in: unit)) ?? Self.issue(lowerText, limits: BodyKind.lowerPressure) { return issue }
        guard let upper = Self.number(text), let lower = Self.number(lowerText) else { return .notANumber }
        return lower < upper ? nil : .reversed
    }

    public func result(id: UUID = UUID(), at date: Date, now: Date = Date()) -> BodyResult? {
        guard !isEmpty, issue == nil, let value = Self.number(text) else { return nil }
        return BodyResult(id: id, kind: kind, value: value, lower: kind == .bloodPressure ? Self.number(lowerText) : nil, unit: unit, date: date, changed: now)
    }

    private static func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }

    private static func issue(_ text: String, limits: ClosedRange<Double>) -> BodyIssue? {
        guard let value = number(text) else { return .notANumber }
        guard !limits.contains(value) else { return nil }
        // 185 statt 18,5: So sieht ein vergessenes Komma aus.
        let isWhole = text.allSatisfy { $0.isWhitespace || $0.isNumber }
        return .implausible(maybe: isWhole && value >= 100 && limits.contains(value / 10) ? BodyText.number(value / 10, digits: 1) : nil)
    }

    /// Genau eine Zahl, mit Komma oder Punkt. „1.850“ ist mehrdeutig und wird nie geraten.
    private static func number(_ text: String) -> Double? {
        guard case .success(let number) = LabNumber.parse(text), number.bound == .exact, number.digits <= 2 else { return nil }
        return number.value
    }
}

public enum BodyText {
    /// „82,4 kg“, „128/82 mmHg“, „Stufe 6“.
    public static func value(_ result: BodyResult) -> String {
        let number = figure(result)
        switch result.unit {
        case "": return number
        case "Stufe": return "Stufe\u{a0}\(number)"
        default: return "\(number)\u{a0}\(result.unit)"
        }
    }

    /// Nur die Zahl, beim Blutdruck beide.
    public static func figure(_ result: BodyResult) -> String {
        [result.value, result.lower].compactMap { $0 }.map { number($0, digits: digits(result.kind, result.unit)) }.joined(separator: "/")
    }

    /// Für das Eingabefeld: ohne unnötige Null, ohne Tausenderpunkt.
    static func input(_ value: Double, _ kind: BodyKind, _ unit: String) -> String {
        let text = number(value, digits: max(1, digits(kind, unit)))
        return text.hasSuffix(",0") ? String(text.dropLast(2)) : text
    }

    static func number(_ value: Double, digits: Int) -> String { String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",") }

    private static func digits(_ kind: BodyKind, _ unit: String) -> Int {
        switch kind {
        case .bloodPressure, .visceralFat: 0
        case .bloodGlucose: unit == "mmol/l" ? 1 : 0
        default: 1
        }
    }
}
