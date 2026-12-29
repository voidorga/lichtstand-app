#if DEBUG
/// Erfundene Befunde zum Testen. Namen, Anschrift und Werte gibt es nicht. Die App zeichnet sie, der Rechenkern prüft dieselben Zeilen.
public enum ReportSample: String, CaseIterable, Sendable {
    /// Zwei Seiten als PDF, Tabelle mit Linien.
    case linien
    /// Eine Seite wie `linien`, aber nur mit Eingang und Ausdruck.
    case eingang
    /// Foto ohne Linien, das Blatt liegt schief. Oben steht der Wert mit der längsten Einheit.
    case schief
    /// Foto eines Ausdrucks: Perspektive, Schatten, Falten, Unschärfe, Rauschen.
    case papier
    /// Körperscan mit verlorenem Komma und Blutdruck.
    case scan
    /// Brief ohne Werte, aber mit Anschrift, Telefon und Aktenzeichen.
    case leer

    public var pages: Int { self == .linien ? 2 : 1 }

    private static let head = ["Untersuchung", "Ergebnis", "Einheit", "Referenzbereich"]
    private static let blood = [head, ["Leukozyten", "6,2", "Tsd/µl", "4,0 - 10,0"], ["Hämoglobin", "15,1", "g/dl", "13,5 - 17,5"], ["Ferritin", "88", "µg/l", "30 - 400"],
                                ["CRP", "<0,6", "mg/l", "< 5,0"], ["LDL-Cholesterin", "128 +", "mg/dl", "< 116"], ["TSH", "1,84", "mU/l", "0,40 - 4,00"]]

    /// Kopf jeder Seite.
    public var lines: [String] {
        switch self {
        case .linien, .schief, .papier: ["Musterlabor, Musterweg 12, 01234 Musterstadt", "Telefon 01234 567890   Befundnummer 4711-0815", "Entnahme: 14.11.2025 08:15   Eingang: 14.11.2025   Ausdruck: 17.11.2025"]
        case .eingang: ["Musterlabor, Musterweg 12, 01234 Musterstadt", "Eingang: 14.11.2025   Ausdruck: 17.11.2025"]
        case .scan: ["Musterstudio, Musterweg 12, 01234 Musterstadt", "Messung: 14.11.2025 09:41"]
        case .leer: ["Musterpraxis, Musterweg 12, 01234 Musterstadt", "Telefon 01234 567890   Aktenzeichen 4711", "17.11.2025"]
        }
    }

    /// Zeilen einer Seite, ab 0.
    public func rows(_ page: Int) -> [[String]] {
        switch self {
        case .linien where page == 1: [Self.head, ["Vitamin D", "24", "ng/ml", "30 - 60"], ["Mustermarker", "34", "U/l", "13 - 60"]]
        case .schief: [Self.head, ["eGFR", "98", "ml/min/1,73 m²", "> 60"]] + Self.blood.dropFirst()
        case .linien, .eingang, .papier: Self.blood
        case .scan: [["Messung", "Ergebnis", "Einheit", "Normbereich"], ["Gewicht", "82,4", "kg", "62 - 84"], ["Körperfettanteil", "185", "%", "10 - 20"], ["Muskelmasse", "38,9", "kg", "31 - 40"], ["Blutdruck", "128/82", "mmHg", ""]]
        case .leer: [["Guten Tag,"], ["Ihre Kontrolle war ohne Auffälligkeiten."], ["Kommen Sie in 6 Monaten wieder."]]
        }
    }
}
#endif
