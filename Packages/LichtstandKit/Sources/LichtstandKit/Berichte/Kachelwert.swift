import Foundation

/// Zahl und Einheit eines fertigen Werts, damit die Kachel die Zahl groß und die Einheit klein schreibt: „62 ms“, „14,2/min“.
public struct TileValue: Equatable, Sendable {
    public let number: String, unit: String?

    /// Eine Dauer wird kurz („6 Std. 25 Min.“ → „6:25“ und „Std.“), sonst bricht sie in der halben Kachel um. Steht sonst nach der ersten Zahl noch eine zweite, bleibt der Text ganz.
    public init(_ text: String) {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.count == 2, words[1] == "Std.", Int(words[0]) != nil {
            number = "\(words[0]):00"
            unit = "Std."
            return
        }
        if words.count >= 4, words[1] == "Std.", words[3] == "Min.", let hours = Int(words[0]), let minutes = Int(words[2]) {
            number = minutes < 10 ? "\(hours):0\(minutes)" : "\(hours):\(minutes)"
            unit = (["Std."] + words.dropFirst(4)).joined(separator: " ")
            return
        }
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
