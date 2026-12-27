import Foundation

/// Zahl und Einheit eines fertigen Werts, damit die Kachel die Zahl groß und die Einheit klein schreibt: „62 ms“, „14,2/min“.
public struct TileValue: Equatable, Sendable {
    public let number: String, unit: String?

    /// Steht nach der ersten Zahl noch eine zweite („6 Std. 25 Min.“), bleibt der Text ganz.
    public init(_ text: String) {
        let end = text.firstIndex { $0.isWhitespace || $0 == "/" } ?? text.endIndex
        let rest = text[end...].trimmingCharacters(in: .whitespaces)
        let splits = !rest.isEmpty && !rest.contains(where: \.isNumber)
        number = splits ? String(text[..<end]) : text
        unit = splits ? rest : nil
    }
}

extension ScorePart {
    /// Vitalwert zu einem Teil der Erholung. Der Puls im Schlaf hat keinen, sein Vergleich ist ein anderer als beim Ruhepuls.
    public var vital: VitalReport.Kind? {
        switch id {
        case "hrv": .hrv
        case "heartRate": name == RecoveryReport.PartName.restingHeartRate.rawValue ? .restingHeartRate : nil
        case "respiration": .respiratoryRate
        case "temperature": .wristTemperature
        case "oxygen": .oxygenSaturation
        default: nil
        }
    }
}
