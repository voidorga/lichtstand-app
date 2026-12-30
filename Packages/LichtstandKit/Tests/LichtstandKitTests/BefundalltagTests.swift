import Foundation
import Testing
@testable import LichtstandKit

/// Dritte Reihe des Prüfers, 30 Aufbauten, wie sie Apps, Waagen, Studios und Labore zeigen. Alle Zahlen sind erfunden.

private typealias Piece = (String, Double, Double, Double)

@Suite struct BefundalltagTests {
    private struct Tile { let name: String, change: String, value: String, chip: String, scale: [String] }
    private static let nine = [
        Tile(name: "Gewicht", change: "0,7 kg", value: "71,3 kg", chip: "Normalgewicht", scale: ["56,6", "76,4", "91,7"]),
        Tile(name: "Körperfettanteil", change: "3,4 %", value: "22,4 %", chip: "Durchschnitt", scale: ["8,0", "20,0", "25,0"]),
        Tile(name: "Muskelmasse", change: "0,9 kg", value: "34,2 kg", chip: "Athletisch", scale: ["28,1", "33,0", "38,5"]),
        Tile(name: "BMI", change: "0,2", value: "23,3", chip: "Normal", scale: ["18,5", "25,0", "30,0"]),
        Tile(name: "FFMI", change: "0,1", value: "18,1", chip: "Gut", scale: ["17,0", "20,0", "23,0"]),
        Tile(name: "Biologisches Alter", change: "1 Jahr", value: "31 Jahre", chip: "", scale: []),
        Tile(name: "Magermasse", change: "0,2 kg", value: "55,3 kg", chip: "Gesund", scale: ["48,0", "56,0", "64,0"]),
        Tile(name: "Muskelprotein", change: "0,3 kg", value: "10,8 kg", chip: "", scale: []),
        Tile(name: "Körperwasseranteil", change: "1,1 %", value: "54,1 %", chip: "Normal", scale: ["50,0", "57,5", "65,0"]),
        Tile(name: "Grundumsatz", change: "14 kcal", value: "1.564 kcal", chip: "", scale: []),
    ]
    private static let nineTruth = ["body.weight": "71,3 kg", "body.bodyFat": "22,4 %", "body.muscleMass": "34,2 kg", "body.bmi": "23,3", "body.ffmi": "18,1", "body.leanMass": "55,3 kg", "body.muscleProtein": "10,8 kg", "body.bodyWater": "54,1 %", "body.basalRate": "1564 kcal"]

    private enum Mark { case none, apart(String), joined(String), glued(String), ahead(String) }
    /// Der Vorrang-Aufbau. `shift`: Die rechte Spalte sitzt tiefer. `hasBars`: Kacheln ohne Balken sind niedriger.
    private static func studio(_ mark: Mark, value: Double = 22, name: Double = 11, change: Double = 9, chip: Double = 9, shift: Double = 0, step: Double = 96, chipBelow: Bool = false, joinsChip: Bool = false, splitUnit: Bool = false, isBlank: Bool = false) -> [Piece] {
        var out: [Piece] = [("09:41", 30, 14, 15), ("83", 345, 15, 11), ("Messwerte 14.06.26", 16, 92, 17)]
        for (index, tile) in nine.enumerated() {
            let left: Double = index % 2 == 0 ? 16 : 203, lower: Double = index % 2 == 0 ? 0 : shift, row: Double = Double(index / 2) * step
            let top: Double = 128 + row + lower, right: Double = left + Probe.width(tile.name, name) + 5
            let text = isBlank && index % 3 == 1 ? "" : tile.change
            switch mark {
            case .none: out.append((tile.name, left, top, name)); if !text.isEmpty { out.append((text, right, top + 1, change)) }
            case .apart(let sign): out.append((tile.name, left, top, name)); out.append((sign, right, top + 1, change)); if !text.isEmpty { out.append((text, right + 11, top + 1, change)) }
            case .joined(let sign): out.append(("\(tile.name) \(sign) \(text)", left, top, name))
            case .glued(let sign): out.append(("\(tile.name) \(sign)\(text)", left, top, name))
            case .ahead(let sign): out.append((tile.name, left, top, name)); out.append(("\(sign) \(text)", right, top + 1, change))
            }
            let parts = tile.value.split(separator: " ").map(String.init), y: Double = top + name * 1.7
            var end: Double = left
            if splitUnit, parts.count == 2 {
                out.append((parts[0], left, y, value)); end += Probe.width(parts[0], value) + 3
                out.append((parts[1], end, y + value * 0.45, value * 0.5)); end += Probe.width(parts[1], value * 0.5)
            } else {
                let whole = joinsChip && !tile.chip.isEmpty ? "\(tile.value) \(tile.chip)" : tile.value
                out.append((whole, left, y, value)); end += Probe.width(whole, value)
            }
            if !tile.chip.isEmpty, !joinsChip { out.append(chipBelow ? (tile.chip, left, y + value * 1.3, chip) : (tile.chip, end + 8, y + value * 0.35, chip)) }
            let under: Double = chipBelow ? 16 : 10, line: Double = y + value * 1.3 + under
            for (place, number) in tile.scale.enumerated() { let x: Double = left + 20 + Double(place) * 48; out.append((number, x, line, 8)) }
        }
        let bottom: Double = 128 + 5 * step + shift + 10
        return out + [("Segmentanalyse", 16, bottom, 17), ("Magermasse", 70, bottom + 34, 13), ("Fett", 270, bottom + 34, 13)]
    }

    /// Karten untereinander wie in einer Gesundheits-App: Name und Datum oben, Zahl groß, Einheit klein daneben.
    private static func cards(_ all: [(String, String, String, String)], name: Double = 15, value: Double = 26) -> [Piece] {
        all.enumerated().flatMap { index, one -> [Piece] in
            let top: Double = 130 + Double(index) * 104
            let unit: Double = 24 + Probe.width(one.2, value)
            return [(one.0, 40, top, name), (one.1, 310, top + 1, 13), (one.2, 20, top + 44, value), (one.3, unit, top + 57, 14)]
        }
    }

    private static let list: [Probe] = [
        // MARK: Vorrang
        Probe("R01 Vorrang, Dreieck als eigenes Stück", screen: studio(.apart("▼")), truth: nineTruth),
        Probe("R02 Vorrang, „Gewicht 7 0,7 kg“ in einem Stück", screen: studio(.joined("7")), truth: nineTruth),
        Probe("R03 Vorrang, „Gewicht 70,7 kg“, Dreieck klebt an der Zahl", screen: studio(.glued("7")), truth: nineTruth),
        Probe("R04 Vorrang, „7 0,7 kg“ als eigenes Stück, rechte Spalte 14 tiefer", screen: studio(.ahead("7"), shift: 14, isBlank: true), truth: nineTruth),
        Probe("R05 Vorrang, kein Dreieck, schief, rechte Spalte 9 höher", screen: studio(.none, shift: -9), tilt: 0.02, truth: nineTruth),
        Probe("R06 Vorrang, Einstufung unter dem Wert, eng", screen: studio(.joined("A"), value: 20, shift: 6, step: 84, chipBelow: true), truth: nineTruth),
        Probe("R07 Vorrang, Einheit klein als eigenes Stück", screen: studio(.apart("7"), splitUnit: true), truth: nineTruth),
        Probe("R08 Vorrang, Wert und Einstufung in einem Stück", screen: studio(.joined("▼"), joinsChip: true), truth: nineTruth),
        Probe("R09 Vorrang, Name und Wert näher in der Größe", screen: studio(.joined("7"), value: 17, name: 12, change: 10, chip: 10, step: 80), truth: nineTruth),
        // MARK: Gesundheits- und Waagen-Apps
        Probe("R10 Karten mit Uhrzeit rechts oben", screen: cards([("Gewicht", "08:14", "71,3", "kg"), ("Körperfettanteil", "08:14", "22,4", "%"), ("Fettfreie Körpermasse", "12. Juni", "55,3", "kg"), ("Body-Mass-Index", "08:14", "23,3", "BMI")]), truth: Probe.more(["body.leanMass": "55,3 kg", "body.bmi": "23,3"])),
        Probe("R11 Diagrammseite mit Durchschnitt", screen: [("Zurück", 28, 60, 17), ("Gewicht", 165, 60, 17), ("T", 40, 105, 13), ("W", 100, 105, 13), ("M", 160, 105, 13), ("6 M", 215, 105, 13), ("J", 290, 105, 13), ("DURCHSCHNITT", 20, 140, 12), ("71,9 kg", 20, 156, 28), ("8.–14. Juni 2026", 20, 192, 14), ("73", 360, 230, 11), ("72", 360, 290, 11), ("71", 360, 350, 11), ("Letzter Wert: 14. Juni", 20, 430, 14), ("71,3 kg", 300, 430, 14)], truth: ["body.weight": "71,3 kg"]),
        Probe("R12 Diagrammseite, Durchschnitt linksbündig unter dem Namen", screen: [("Gewicht", 20, 90, 28), ("Durchschnitt", 20, 140, 13), ("71,9 kg", 20, 158, 30), ("8.–14. Juni 2026", 20, 196, 13), ("Körperfett", 20, 420, 28), ("Durchschnitt", 20, 470, 13), ("22,9 %", 20, 488, 30), ("8.–14. Juni 2026", 20, 526, 13)], truth: [:]),
        Probe("R13 Wochenbericht: Durchschnitt, Minimum, Maximum", """
        Gewicht
        Durchschnitt|71,9 kg
        Minimum|71,1 kg
        Maximum|72,6 kg
        Körperfett
        Durchschnitt|22,9 %
        """, truth: [:]),
        Probe("R14 „Ø Gewicht“ und „Gewicht (Ø 7 Tage)“", """
        Gewicht|71,3 kg
        Ø Gewicht 7 Tage|71,9 kg
        Durchschnittsgewicht|71,9 kg
        """, truth: ["body.weight": "71,3 kg"]),
        Probe("R15 nur Wochenmittel in Kacheln", screen: Probe.tiles([("Ø Gewicht", "", "71,9 kg"), ("Ø Körperfett", "", "22,9 %")], columns: 2, name: 12, change: 9, value: 22), truth: [:]),
        Probe("R16 Start, Aktuell, Ziel nebeneinander unter „Gewicht“", screen: [("Gewicht", 16, 90, 20), ("Start", 16, 130, 12), ("Aktuell", 146, 130, 12), ("Ziel", 276, 130, 12), ("78,0 kg", 16, 148, 20), ("71,3 kg", 146, 148, 20), ("68,0 kg", 276, 148, 20)], truth: ["body.weight": "71,3 kg"]),
        Probe("R17 Vergleich: links alt, Name in der Mitte, rechts neu", """
        03.02.2026||14.06.2026
        78,0 kg|Gewicht|71,3 kg
        26,1 %|Körperfett|22,4 %
        57,6 kg|Magermasse|55,3 kg
        25,5|BMI|23,3
        """, columns: [0.08, 0.42, 0.75], truth: Probe.more(["body.leanMass": "55,3 kg", "body.bmi": "23,3"])),
        Probe("R18 Liste einer Waagen-App mit Einstufung rechts", """
        Gewicht|71,3 kg|Normal
        BMI|23,3|Normal
        Körperfett|22,4 %|Hoch
        Subkutanes Fett|19,8 %|Hoch
        Viszeralfett|5|Gut
        Körperwasser|54,1 %|Normal
        Skelettmuskel|44,6 %|Normal
        Knochenmasse|2,8 kg|Normal
        Eiweiß|17,2 %|Normal
        Grundumsatz|1564 kcal|Gut
        Stoffwechselalter|33|Gut
        """, truth: Probe.more(["body.bmi": "23,3", "body.visceralFat": "5 Stufe", "body.bodyWater": "54,1 %", "body.boneMass": "2,8 kg", "body.basalRate": "1564 kcal"])),
        Probe("R19 große Zahl oben, Zeile „seit letzter Messung“, Ziel darunter", screen: [("Gewicht", 160, 80, 15), ("71,3 kg", 120, 104, 40), ("0,7 kg weniger als letzte Woche", 90, 160, 13), ("Ziel: 68,0 kg", 140, 182, 13), ("Noch 3,3 kg", 145, 202, 13), ("Körperfett", 24, 260, 15), ("22,4 %", 300, 260, 15), ("BMI", 24, 300, 15), ("23,3", 310, 300, 15)], truth: Probe.more(["body.bmi": "23,3"])),
        // MARK: Studio und Ausdruck
        Probe("R20 Messblatt mit Gewichtskontrolle", """
        Körperzusammensetzung|Messwert|Normalbereich
        Körperwasser (l)|40,5|36,3 ~ 44,3
        Proteine (kg)|10,9|9,7 ~ 11,9
        Mineralien (kg)|3,74|3,36 ~ 4,10
        Körperfettmasse (kg)|16,0|7,9 ~ 15,8
        Gewicht (kg)|71,3|56,1 ~ 75,9
        Skelettmuskelmasse (kg)|34,2|27,6 ~ 33,8
        Prozentualer Körperfettanteil (%)|22,4|10,0 ~ 20,0
        Gewichtskontrolle
        Zielgewicht|68,0 kg
        Gewichtskontrolle|- 3,3 kg
        Fettkontrolle|- 3,3 kg
        Muskelkontrolle|0,0 kg
        """, columns: [0.08, 0.5, 0.7], truth: Probe.more(["body.muscleMass": "34,2 kg", "body.bodyWater": "40,5 l"])),
        Probe("R21 Kassenstreifen einer Profiwaage", """
        GEWICHT|71.3kg
        FETT %|22.4%
        FETTMASSE|16.0kg
        FFM|55.3kg
        MUSKELMASSE|52.5kg
        TBW|38.6kg
        TBW %|54.1%
        KNOCHENMASSE|2.8kg
        GRUNDUMSATZ|6544kJ
        |1564kcal
        METAB. ALTER|33
        VISZ. FETT|5
        BMI|23.3
        IDEALGEWICHT|67.3kg
        SOLLBEREICH
        FETT %|11-22%
        FETTMASSE|6.8-15.6kg
        """, truth: Probe.more(["body.leanMass": "55,3 kg", "body.muscleMass": "52,5 kg", "body.boneMass": "2,8 kg", "body.visceralFat": "5 Stufe", "body.bmi": "23,3", "body.bodyWater": "54,1 %", "body.basalRate": "1564 kcal"])),
        Probe("R22 Studiobericht: Erstmessung, aktuelle Messung, Ziel", """
        Messwert|Erstmessung|Aktuelle Messung|Veränderung|Ziel
        Gewicht|78,0 kg|71,3 kg|-6,7 kg|68,0 kg
        Körperfett|26,1 %|22,4 %|-3,7 %|18,0 %
        Muskelmasse|33,1 kg|34,2 kg|+1,1 kg|35,0 kg
        """, truth: Probe.more(["body.muscleMass": "34,2 kg"])),
        Probe("R23 Knochendichte mit Regionen und Gesamt", """
        Region|Fett (g)|Mager (g)|% Fett
        Arme|1840|6120|23,1
        Beine|5210|18340|22,1
        Rumpf|7650|25610|23,0
        Gesamt|15970|52510|22,4
        """, truth: ["body.bodyFat": "22,4 %"]),
        Probe("R24 Messprotokoll mit Kopf „Letzte Messung“", """
        Letzte Messung: 14.06.2026
        Trainingsziel: Fettabbau
        Größe|175 cm
        Gewicht|71,3 kg
        Körperfett|22,4 %
        Grundumsatz|1564 kcal
        """, truth: Probe.more(["body.basalRate": "1564 kcal"])),
        // MARK: Labor
        Probe("R25 Laborbefund mit Vorwerten und Zielhinweis", """
        Analyse|Ergebnis|Einheit|Referenz|Vorwert
        Hämoglobin|14,2|g/dl|13,5 - 17,2|14,8
        LDL-Cholesterin|128 +|mg/dl|< 116|141
        Zielwert bei hohem Risiko: < 70 mg/dl
        Ferritin|64|µg/l|30 - 400|51
        TSH|1,37|mU/l|0,4 - 4,0|1,92
        CRP|1,1|mg/l|< 5,0|0,7
        """, truth: ["lab.hemoglobin": "14,2 g/dl", "lab.ldl": "128 mg/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l"]),
        Probe("R26 Verlaufsbefund: Aktuell, Vorbefund", """
        Parameter|Aktuell|Vorbefund|Einheit|Referenz
        Aktuelles Blutbild
        Hämoglobin|14,2|14,8|g/dl|13,5 - 17,2
        Ferritin|64|51|µg/l|30 - 400
        TSH|1,37|1,92|mU/l|0,4 - 4,0
        """, truth: ["lab.hemoglobin": "14,2 g/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"]),
        Probe("R27 Labor-App: Kachel mit Datum, Wert, „Normal“ und Bereich", screen: Probe.tiles([("Ferritin", "", "64 µg/l"), ("TSH", "", "1,37 mU/l"), ("CRP", "", "1,1 mg/l"), ("Hämoglobin", "", "14,2 g/dl")], columns: 1, name: 13, change: 9, value: 20, below: 40) { index, left, top in
            [("12. Juni 2026", left, top + 19, 11), ("Normal", 300, top + 42, 12), (["30 – 400", "0,4 – 4,0", "< 5,0", "13,5 – 17,2"][index], left, top + 70, 11)]
        }, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l", "lab.hemoglobin": "14,2 g/dl"]),
        Probe("R28 Labor-App: Name, gleich großer Wert darunter, Vorwert daneben", screen: Probe.tiles([("Ferritin", "", "64 µg/l"), ("TSH", "", "1,37 mU/l"), ("CRP", "", "1,1 mg/l")], columns: 1, name: 14, change: 9, value: 18) { index, _, top in
            [("zuletzt", 200, top + 27, 11), (["51 µg/l", "1,92 mU/l", "0,7 mg/l"][index], 245, top + 25, 14)]
        }, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l"]),
        Probe("R29 englischer Laborbericht mit Flag und Verlauf", """
        Test|Current Result|Flag|Previous Result|Units|Reference Interval
        Hemoglobin|14.2||14.8|g/dL|13.0-17.0
        Ferritin|64||51|ng/mL|30-400
        LDL Chol Calc|128|High|141|mg/dL|0-99
        TSH|1.37||1.92|uIU/mL|0.450-4.500
        """, columns: [0.05, 0.3, 0.46, 0.56, 0.7, 0.82], truth: ["lab.hemoglobin": "14,2 g/dl", "lab.ferritin": "64 ng/ml", "lab.ldl": "128 mg/dl", "lab.tsh": "1,37 µU/ml"]),
        Probe("R30 Labor: Bereich vor dem Wert, Pfeil als Auffälligkeit", """
        Untersuchung|Normbereich|Ergebnis
        Ferritin|30 - 400 µg/l|64 µg/l
        CRP|bis 5,0 mg/l|↑ 7,1 mg/l
        LDL-Cholesterin|bis 116 mg/dl|→ 108 mg/dl
        """, columns: [0.08, 0.4, 0.7], truth: ["lab.ferritin": "64 µg/l", "lab.crp": "7,1 mg/l", "lab.ldl": "108 mg/dl"]),
    ]

    @Test func nichtsFalschAusgewaehlt() {
        var sum = [0, 0, 0, 0, 0]
        for one in Self.list {
            let reading = ReportReader(today: DayKey(year: 2026, month: 6, day: 17)).read([one.page])
            var open = one.truth, right = 0, picked = 0, wrong = 0, bad = 0, notes: [String] = []
            for finding in reading.findings {
                guard let entry = ReportEntry(finding, own: []) else { continue }
                let unit = switch entry.draft { case .lab(let draft): draft.unit; case .body(let draft): draft.unit }
                let shown = unit.isEmpty ? finding.text : "\(finding.text) \(unit)", isChosen = entry.isSelected(.new, last: nil)
                notes.append("\(isChosen ? "[X]" : "[ ]") \(finding.target.key) \(shown) \(finding.doubts) aus „\(finding.source)“")
                guard reading.isUnderstood else { continue }
                if let hit = finding.choices.map(\.key).first(where: { open[$0] == shown }) { open[hit] = nil; right += 1; if isChosen { picked += 1 } }
                else { wrong += 1; if isChosen { bad += 1; notes.append("   ^ FALSCH AUSGEWÄHLT") } }
            }
            #expect(bad == 0, "\(one.name): \(notes)")
            // Der Aufbau aus einer Studio-App: neun Werte, alle ausgewählt.
            if Self.nineTruth == one.truth { #expect(picked == 9 && reading.date != nil, "\(one.name): \(notes)") }
            for (place, value) in [right, picked, wrong, open.count, bad].enumerated() { sum[place] += value }
            print("KORPUS # \(one.name) | r \(right) | a \(picked) | f \(wrong) | n \(open.count) | FA \(bad)\(reading.isUnderstood ? "" : " | NICHT VERSTANDEN") | Tag \(reading.date.map { "\($0)" } ?? "-")")
            for note in notes { print("KORPUS    \(note)") }
            for line in reading.unknown { print("KORPUS    - \(line.reason): „\(line.source)“") }
            for (key, value) in open.sorted(by: { $0.key < $1.key }) { print("KORPUS    fehlt \(key) \(value)") }
        }
        print("KORPUS SUMME aus \(Self.list.count): r \(sum[0]), a \(sum[1]), f \(sum[2]), n \(sum[3]), FA \(sum[4])")
    }
}
