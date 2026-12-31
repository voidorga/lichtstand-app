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
    /// Waagen-App: Kacheln mit dem Namen über der Zahl und der Veränderung darunter, dann Werte je Körperteil. Beim Gewicht unten steht nur „0,6 kg“.
    case kacheln
    /// Bildschirmfoto einer Waagen-App: zwei Spalten Kacheln, neben dem Namen klein die Veränderung, darunter groß der Wert und eine Skala.
    /// Dunkel, hell, mit versetzten Kacheln und ohne Dreiecke.
    case studio, studioHell, studioVersetzt, studioOhne
    /// Körperfett, Fettmasse und Gewicht passen nicht zusammen.
    case widerspruch
    /// Namen und Zahlen ohne erkennbaren Zusammenhang.
    case wirr
    /// Brief ohne Werte, aber mit Anschrift, Telefon und Aktenzeichen.
    case leer

    public var pages: Int { self == .linien ? 2 : 1 }

    private static let head = ["Untersuchung", "Ergebnis", "Einheit", "Referenzbereich"]
    private static let blood = [head, ["Leukozyten", "6,2", "Tsd/µl", "4,0 - 10,0"], ["Hämoglobin", "15,1", "g/dl", "13,5 - 17,5"], ["Ferritin", "88", "µg/l", "30 - 400"],
                                ["CRP", "<0,6", "mg/l", "< 5,0"], ["LDL-Cholesterin", "128 +", "mg/dl", "< 116"], ["TSH", "1,84", "mU/l", "0,40 - 4,00"]]

    /// Ein Stück Text auf einem Bildschirm, der 390 Punkte breit ist. `x` und `y`: linke obere Ecke.
    public struct ScreenText: Sendable { public let text: String, x: Double, y: Double, size: Double, isBold: Bool }
    /// Nur bei den Bildschirmfotos. Dort steht statt eines Dreiecks „▲“ oder „▼“.
    public var screen: [ScreenText] {
        guard isScreen else { return [] }
        var all: [ScreenText] = []
        func put(_ text: String, _ x: Double, _ y: Double, _ size: Double, isBold: Bool = false) { if !text.isEmpty { all.append(ScreenText(text: text, x: x, y: y, size: size, isBold: isBold)) } }
        put("09:41", 36, 20, 15, isBold: true); put("72", 336, 22, 11, isBold: true); put("Körperdaten", 152, 74, 14, isBold: true)
        put("Messwerte", 16, 130, 16, isBold: true); put("14.11.25", 118, 132, 13)
        let tiles: [(name: String, sign: String, change: String, value: String, status: String, scale: [String])] = [
            ("Gewicht", "▼", "0,7 kg", "78,6 kg", "Normalgewicht", ["58", "79", "126"]), ("Körperfettanteil", "▼", "3,4 %", "15,2 %", "Athletisch", ["2,5", "9,0", "28"]),
            ("Muskelmasse", "▲", "0,9 kg", "37,9 kg", "Athletisch", ["25", "34", "46"]), ("BMI", "▼", "0,2", "24,3", "Normalgewicht", ["17", "26", "38"]),
            ("FFMI", "▲", "0,5", "20,6", "Gesund", ["14", "17", "21", "24"]), ("Biologisches Alter", "▲", "", "29,0", "", []),
            ("Magermasse", "▲", "1,6 kg", "66,7 kg", "Gesund", ["49", "57", "71", "80"]), ("Muskelprotein", "▲", "0,2 kg", "12,1 kg", "", []),
            ("Körperwasseranteil", "▲", "1,1 %", "61,3 %", "Athletisch", ["42", "55", "68"]), ("Grundumsatz", "▲", "", "1840,0 kcal", "", []),
        ]
        for (index, tile) in tiles.enumerated() {
            // Ohne Skala steht der Text in der Mitte der Kachel. Versetzt liegt die rechte Spalte noch einmal tiefer.
            let isRight = index % 2 == 1, x = isRight ? 207.0 : 24, y = 176 + Double(index / 2) * 107 + (tile.scale.isEmpty ? 17 : 0) + (self == .studioVersetzt && isRight ? 9 : 0)
            let end = x + Double(tile.name.count) * 5.9 + 7
            put(tile.name, x, y, 10.5)
            if self != .studioOhne { put(tile.sign, end, y, 10.5) }
            put(tile.change, end + 17, y + 1, 8.5); put(tile.value, x, y + 20, 20, isBold: true); put(tile.status, x + 90, y + 27, 10.5)
            for (place, mark) in tile.scale.enumerated() { put(mark, x + 5 + Double(place) * 140 / Double(tile.scale.count - 1), y + 68, 8.5) }
        }
        put("Segmentanalyse", 16, 746, 16, isBold: true); put("Magermasse", 33, 794, 11, isBold: true); put("Fett", 144, 794, 11, isBold: true)
        return all
    }
    public var isScreen: Bool { [.studio, .studioHell, .studioVersetzt, .studioOhne].contains(self) }

    /// Kopf jeder Seite.
    public var lines: [String] {
        switch self {
        case .linien, .schief, .papier: ["Musterlabor, Musterweg 12, 01234 Musterstadt", "Telefon 01234 567890   Befundnummer 4711-0815", "Entnahme: 14.11.2025 08:15   Eingang: 14.11.2025   Ausdruck: 17.11.2025"]
        case .eingang: ["Musterlabor, Musterweg 12, 01234 Musterstadt", "Eingang: 14.11.2025   Ausdruck: 17.11.2025"]
        case .scan, .kacheln, .widerspruch, .wirr: ["Musterstudio, Musterweg 12, 01234 Musterstadt", "Messung: 14.11.2025 09:41"]
        case .studio, .studioHell, .studioVersetzt, .studioOhne: []
        case .leer: ["Musterpraxis, Musterweg 12, 01234 Musterstadt", "Telefon 01234 567890   Aktenzeichen 4711", "17.11.2025"]
        }
    }

    /// Zeilen einer Seite, ab 0.
    public func rows(_ page: Int) -> [[String]] {
        switch self {
        case .linien where page == 1: [Self.head, ["Vitamin D", "24", "ng/ml", "30 - 60"], ["Mustermarker", "34", "U/l", "13 - 60"]]
        case .schief: [Self.head, ["eGFR", "98", "ml/min/1,73 m²", "> 60"]] + Self.blood.dropFirst()
        case .linien, .eingang, .papier: Self.blood
        case .scan: [["Messung", "Ergebnis", "Einheit", "Normbereich"], ["Gewicht", "76,2", "kg", "62 - 84"], ["Körperfettanteil", "185", "%", "10 - 20"], ["Muskelmasse", "38,9", "kg", "31 - 40"], ["Blutdruck", "128/82", "mmHg", ""]]
        case .kacheln: [["Gewicht", "Körperfett", "Muskelmasse"], ["76,2 kg", "18,4 %", "38,1 kg"], ["+0,6 kg", "-0,4 %", "+0,3 kg"], ["Knochenmasse", "Viszeralfett", "Körperwasser"], ["3,4 kg", "6", "59,7 %"], ["+0,1 kg", "0", "+0,2 %"],
                         ["Segmentanalyse"], ["Muskelmasse Rumpf", "21,4 kg"], ["Muskelmasse rechter Arm", "2,7 kg"], ["Veränderung seit der letzten Messung"], ["Gewicht", "0,6 kg"]]
        case .widerspruch: [["Messung", "Ergebnis", "Einheit", "Normbereich"], ["Gewicht", "76,2", "kg", "62 - 84"], ["Körperfettanteil", "48,1", "%", "10 - 36"], ["Fettmasse", "14,0", "kg", "8 - 16"], ["Knochenmasse", "3,4", "kg", "2 - 4"]]
        case .wirr: [["Gewicht", "Muskelmasse", "Körperfett"], ["0,6", "1,2", "7"], ["12", "40", "3,1 kg"], ["88", "0,3 kg", "2"], ["Gewicht", "0,6 kg"], ["Muskelmasse", "0,3 kg"], ["Knochenmasse", "0,1 kg"]]
        case .studio, .studioHell, .studioVersetzt, .studioOhne: []
        case .leer: [["Guten Tag,"], ["Ihre Kontrolle war ohne Auffälligkeiten."], ["Kommen Sie in 6 Monaten wieder."]]
        }
    }
}
#endif
