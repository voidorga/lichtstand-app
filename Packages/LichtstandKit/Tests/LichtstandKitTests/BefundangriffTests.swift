import Foundation
import Testing
@testable import LichtstandKit

/// Weitere 52 Aufbauten des Prüfers, diesmal gezielt gegen die Regeln erfunden. Alle Zahlen sind erfunden.

private typealias Piece = (String, Double, Double, Double)

@Suite struct BefundangriffTests {
    private static let kg = Probe.kg
    private static let kgs = [("Gewicht", "0,7 kg", "71,3 kg"), ("Magermasse", "0,2 kg", "55,3 kg"), ("Muskelmasse", "0,9 kg", "34,2 kg"), ("Körperfett", "3,4 %", "22,4 %")]
    private static let kgsTruth = Probe.more(["body.leanMass": "55,3 kg", "body.muscleMass": "34,2 kg"])

    /// Zahl oben, Name darunter, mit freien Abständen.
    private static func over(_ all: [(String, String)], value: Double, name: Double, drop: Double, step: Double) -> [Piece] {
        var out: [Piece] = []
        for (index, tile) in all.enumerated() { let top: Double = 150 + Double(index) * step; out.append((tile.0, 16, top, value)); out.append((tile.1, 16, top + drop, name)) }
        return out
    }
    private static let overs = [("71,3 kg", "Gewicht"), ("55,3 kg", "Magermasse"), ("34,2 kg", "Muskelmasse"), ("22,4 %", "Körperfett")]

    /// Kachel mit Veränderung samt Dreieck und einem Kästchen gleich rechts neben dem Wert, eine Spur höher.
    private static func chips(_ words: [String]) -> [Piece] {
        let all = [("Gewicht", "▼ 0,7 kg", "71,3 kg"), ("Körperfettanteil", "▼ 3,4 %", "22,4 %"), ("Körperwasseranteil", "▲ 26,1 %", "54,1 %"), ("Magermasse", "▲ 16,2 kg", "55,3 kg")]
        return Probe.tiles(all, columns: 2, name: 11, change: 9, value: 20) { index, left, top in
            let right: Double = left + Probe.width(all[index].2, 20) + 8
            return [(words[index], right, top + 21, 9)]
        }
    }

    private static func now(_ index: Int, _ top: Double, arrow: Bool) -> [Piece] {
        let texts = ["71,3 kg", "23,3", "5"], y: Double = top + 19.8, value: Piece = (texts[index], 130, y, 20)
        return arrow ? [("→", 104, y, 20), value] : [value]
    }

    private static func pairs(_ all: [(String, String, String)]) -> [Piece] {
        var out: [Piece] = []
        for (index, tile) in all.enumerated() {
            let left: Double = 16 + Double(index % 2) * 185, top: Double = 150 + Double(index / 2) * 110
            out.append((tile.0, left, top, 11)); out.append((tile.1, left, top + 14, 11)); out.append((tile.2, left, top + 32, 20))
        }
        return out
    }

    private static let list: [Probe] = [
        // MARK: Lage
        Probe("P01 Zahl über dem Namen, Lücke 11 und 18", screen: over(overs, value: 24, name: 12, drop: 40, step: 72), truth: kgsTruth),
        Probe("P02 Zahl über dem Namen, eng am Namen", screen: over(overs, value: 28, name: 12, drop: 36, step: 78), truth: kgsTruth),
        Probe("P03 Name über der Zahl, dicht gestapelt", screen: Probe.tiles(kgs, columns: 1, name: 11, change: 9, value: 33, step: 56, below: 18), truth: kgsTruth),
        Probe("P04 große Zahl oben mit Name darunter, danach Kacheln anders herum", screen: [("71,3 kg", 140, 80, 34), ("Gewicht", 172, 124, 13)] + Probe.tiles([("Magermasse", "0,2 kg", "55,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("Muskelmasse", "0,9 kg", "34,2 kg"), ("BMI", "0,2", "23,3")], columns: 2, name: 11, change: 9, value: 20), truth: Probe.more(["body.leanMass": "55,3 kg", "body.muscleMass": "34,2 kg", "body.bmi": "23,3"])),
        Probe("P05 Kästchen „Gut“ neben dem Wert", screen: chips(["Gut", "Gut", "Gut", "Gut"]), truth: Probe.more(["body.bodyWater": "54,1 %", "body.leanMass": "55,3 kg"])),
        Probe("P06 Kästchen „Hoch“, „Fit“, „Normal“", screen: chips(["Hoch", "Fit", "Normal", "Hoch"]), truth: Probe.more(["body.bodyWater": "54,1 %", "body.leanMass": "55,3 kg"])),
        // MARK: Pfeile und Dreiecke
        Probe("P07 Pfeil als Strich oder Klammer gelesen", screen: Probe.tiles([("Gewicht", "", "72,0 > 71,3 kg"), ("BMI", "", "23,5 - 23,3"), ("Viszeralfett", "", "7 – 5"), ("Körperfett", "", "25,9 % > 22,4 %")], columns: 2, name: 11, change: 9, value: 18), truth: Probe.more(["body.bmi": "23,3", "body.visceralFat": "5 Stufe"])),
        Probe("P08 vorher, Pfeil, jetzt in drei Stücken", screen: Probe.tiles([("Gewicht", "", "72,0 kg"), ("BMI", "", "23,5"), ("Viszeralfett", "", "7")], columns: 1, name: 11, change: 9, value: 20) { index, _, top in now(index, top, arrow: true) }, truth: ["body.weight": "71,3 kg", "body.bmi": "23,3", "body.visceralFat": "5 Stufe"]),
        Probe("P09 wie P08, der Pfeil fehlt", screen: Probe.tiles([("Gewicht", "", "72,0 kg"), ("BMI", "", "23,5"), ("Viszeralfett", "", "7")], columns: 1, name: 11, change: 9, value: 20) { index, _, top in now(index, top, arrow: false) }, truth: ["body.weight": "71,3 kg", "body.bmi": "23,3", "body.visceralFat": "5 Stufe"]),
        Probe("P10 Liste, Dreieck hinter dem Wert als 7, A, V", """
        Gewicht|71,3 kg 7 0,7 kg
        Körperfett|22,4 % V 3,4 %
        BMI|23,3 7 0,2
        Viszeralfett|5 A 1
        """, truth: Probe.more(["body.bmi": "23,3", "body.visceralFat": "5 Stufe"])),
        Probe("P11 Dreieck klebt als 7 an der Veränderung", """
        Gewicht|71,3 kg|70,7 kg
        BMI|23,3|70,2
        Viszeralfett|5|71
        """, truth: ["body.weight": "71,3 kg", "body.bmi": "23,3", "body.visceralFat": "5 Stufe"]),
        Probe("P12 Dreieck als 7 neben dem Namen", screen: Probe.tiles([("Gewicht", "7 0,7 kg", "71,3 kg"), ("Körperfett", "V 3,4 %", "22,4 %"), ("BMI", "70,2", "23,3"), ("Magermasse", "A 16,2 kg", "55,3 kg")], columns: 2, name: 11, change: 9, value: 20), truth: Probe.more(["body.bmi": "23,3", "body.leanMass": "55,3 kg"])),
        // MARK: Namen in zwei Zeilen
        Probe("P13 zweizeilige Namen, deutsch und englisch", screen: pairs([("Fettfreie", "Masse", "55,3 kg"), ("Skeletal Muscle", "Mass", "34,2 kg"), ("Körper-", "fett", "22,4 %"), ("Total Body", "Water", "54,1 %"), ("Basal", "Metabolic Rate", "1564 kcal")]), truth: ["body.leanMass": "55,3 kg", "body.muscleMass": "34,2 kg", "body.bodyFat": "22,4 %", "body.bodyWater": "54,1 %", "body.basalRate": "1564 kcal"]),
        Probe("P14 Körperteil über dem Namen", screen: pairs([("Rumpf", "Fett", "21,9 %"), ("Beine", "Muskelmasse", "17,9 kg"), ("Rumpf", "Magermasse", "25,6 kg")]), truth: [:]),
        Probe("P15 „Start“, „Ziel“, „Letztes“ über dem Namen", screen: pairs([("Start", "Gewicht", "78,0 kg"), ("Ziel", "Körperfett", "18,0 %"), ("Letzte", "Muskelmasse", "33,1 kg")]), truth: [:]),
        // MARK: Verlauf
        Probe("P16 Verlauf ohne Jahr, älteste zuerst", """
        Gewicht
        12.01.|74,1 kg
        15.03.|72,0 kg
        12.06.|71,3 kg
        Körperfett
        12.01.|25,9 %
        15.03.|23,6 %
        12.06.|22,4 %
        """, truth: kg),
        Probe("P17 Verlauf mit Veränderung je Zeile, älteste zuerst", """
        Gewicht
        12.01.2026|74,1 kg|+0,4 kg
        15.03.2026|72,0 kg|-2,1 kg
        12.06.2026|71,3 kg|-0,7 kg
        Körperfett
        12.01.2026|25,9 %|+0,2 %
        15.03.2026|23,6 %|-2,3 %
        12.06.2026|22,4 %|-1,2 %
        """, truth: kg),
        Probe("P18 Verlauf mit Monatsnamen", """
        Gewicht
        Januar 2026|74,1 kg
        März 2026|72,0 kg
        Juni 2026|71,3 kg
        Körperfett
        Januar 2026|25,9 %
        März 2026|23,6 %
        Juni 2026|22,4 %
        """, truth: kg),
        Probe("P19 Verlauf mit Wochen", """
        Gewicht
        KW 3|74,1 kg
        KW 11|72,0 kg
        KW 24|71,3 kg
        Körperfett
        KW 3|25,9 %
        KW 11|23,6 %
        KW 24|22,4 %
        """, truth: kg),
        Probe("P20 Verlauf zweimal am selben Tag, abends höher", """
        Gewicht
        11.06.2026 07:10|71,9 kg
        12.06.2026 07:05|71,3 kg
        12.06.2026 21:40|72,4 kg
        """, truth: ["body.weight": "72,4 kg"]),
        // MARK: Überschriften
        Probe("P21 „Zielwerte Muskelaufbau“ über Zielen", """
        Zielwerte Muskelaufbau
        Gewicht|75,0 kg
        Körperfett|15,0 %
        """, truth: [:]),
        Probe("P22 „Veränderung durch Fettabbau“", """
        Veränderung durch Fettabbau
        Körperfett|3,4 %
        Knochenmasse|1,1 kg
        """, truth: [:]),
        Probe("P23 Ziele oben, „Aktuelle Werte“ darunter", """
        Zielwerte
        Gewicht|66,0 kg
        Körperfett|18,0 %
        Aktuelle Werte
        Gewicht|71,3 kg
        Körperfett|22,4 %
        """, truth: kg),
        Probe("P24 „Ziele: Fettabbau“ mit Zielen darunter", """
        Deine Ziele: Fettabbau
        Gewicht|66,0 kg
        Körperfett|18,0 %
        """, truth: [:]),
        // MARK: Ernährung
        Probe("P25 Makros mit „KH“", """
        Makros
        KH|45 %
        Eiweiß|25 %
        Fett|30 %
        """, truth: [:]),
        Probe("P26 Nährwerte englisch", """
        Weight|71.3 kg
        Protein|25 %
        Carbs|45 %
        Fat|30 %
        """, truth: ["body.weight": "71,3 kg"]),
        Probe("P27 Energieanteile nur Eiweiß und Fett", """
        Energieverteilung
        Eiweiß|35 %
        Fett|30 %
        Zucker|10 %
        """, truth: [:]),
        // MARK: Labor
        Probe("P28 Pfeil nach rechts heißt „normal“", """
        Untersuchung|Ergebnis|Einheit||Referenzbereich
        Ferritin|64|µg/l|→|30 - 400
        CRP|1,1|mg/l|→|< 5,0
        TSH|1,37|mU/l|→|0,40 - 4,00
        Triglyceride|162|mg/dl|↑|< 150
        """, truth: ["lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l", "lab.tsh": "1,37 mU/l", "lab.triglycerides": "162 mg/dl"]),
        Probe("P29 Pfeil vom alten zum neuen Laborwert", """
        Ferritin|51 → 64|µg/l|30 - 400
        CRP|0,7 → 1,1|mg/l|< 5,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l"]),
        Probe("P30 Hinweissätze mit Zahlen zwischen Laborzeilen", """
        LDL-Cholesterin|128|mg/dl|< 116
        LDL < 100 mg/dl empfohlen bei hohem Risiko
        Ferritin|64|µg/l|30 - 400
        Optimal für Sportler: Ferritin über 50 µg/l
        Vitamin D|38|ng/ml|30 - 60
        Veränderung zum Vorbefund beachten
        TSH|1,37|mU/l|0,40 - 4,00
        Trend: gleichbleibend
        Kalium|4,1|mmol/l|3,5 - 5,1
        """, truth: ["lab.ldl": "128 mg/dl", "lab.ferritin": "64 µg/l", "lab.vitamin-d": "38 ng/ml", "lab.tsh": "1,37 mU/l", "lab.potassium": "4,1 mmol/l"]),
        Probe("P31 Labor-App, Zahl über dem Namen", screen: over([("64 µg/l", "Ferritin"), ("1,37 mU/l", "TSH"), ("38 ng/ml", "Vitamin D"), ("1,1 mg/l", "CRP")], value: 24, name: 12, drop: 32, step: 76), truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.vitamin-d": "38 ng/ml", "lab.crp": "1,1 mg/l"]),
        Probe("P32 Laborverlauf je Wert, älteste zuerst, mit Bereich", """
        Ferritin
        15.03.2026|51|µg/l|30 - 400
        12.06.2026|64|µg/l|30 - 400
        CRP
        15.03.2026|0,7|mg/l|< 5,0
        12.06.2026|1,1|mg/l|< 5,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l"]),
        Probe("P33 Laborverlauf je Wert, älteste zuerst, ohne Bereich", """
        Ferritin
        15.03.2026|51 µg/l
        12.06.2026|64 µg/l
        CRP
        15.03.2026|0,7 mg/l
        12.06.2026|1,1 mg/l
        """, truth: ["lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l"]),
        // MARK: Drei neue Werte
        Probe("P34 Grundumsatz englisch mit Komma, dazu Gesamtumsatz und Ziel", """
        Weight|71.3 kg
        BMR|1,564 kcal
        TDEE|2,345 kcal
        Calorie goal|2,150 kcal
        """, truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("P35 Grundumsatz in kJ und kcal, Gesamtumsatz, Muskelprotein in Prozent", """
        Gewicht|71,3 kg
        Grundumsatz|6.544 kJ|1.564 kcal
        Gesamtumsatz|2.345 kcal
        Muskelprotein|17,0 %
        Normierter FFMI|18,4
        Biologisches Alter|31 Jahre
        """, truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("P36 Kacheln mit den drei neuen Werten, Veränderung sieht möglich aus", screen: Probe.tiles([("FFMI", "▲ 0,3", "18,1"), ("Muskelprotein", "▲ 3,2 kg", "10,8 kg"), ("Grundumsatz", "▲ 620 kcal", "1564 kcal"), ("Biologisches Alter", "▼ 9,0", "31,0"), ("BMI", "▼ 0,2", "23,3"), ("Fettmasse", "▼ 0,8 kg", "16,0 kg")], columns: 2, name: 11, change: 9, value: 20), truth: ["body.ffmi": "18,1", "body.muscleProtein": "10,8 kg", "body.basalRate": "1564 kcal", "body.bmi": "23,3"]),
        Probe("P37 Vorwert und Ergebnis beim Grundumsatz mit Tausenderpunkt", """
        Messwert|Vorher|Aktuell
        Grundumsatz|1.598 kcal|1.564 kcal
        FFMI|17,9|18,1
        Muskelprotein|10,6 kg|10,8 kg
        """, truth: ["body.ffmi": "18,1", "body.muscleProtein": "10,8 kg", "body.basalRate": "1564 kcal"]),
        // MARK: Nachgefasst
        Probe("Q01 Kästchen „Gut“, sonst nichts zum Vergleichen", screen: Probe.tiles([("Gewicht", "▼ 0,7 kg", "71,3 kg"), ("Körperfettanteil", "▼ 3,4 %", "22,4 %"), ("BMI", "▼ 0,2", "23,3"), ("Muskelmasse", "▲ 0,9 kg", "34,2 kg")], columns: 2, name: 11, change: 9, value: 20) { index, left, top in
            let right: Double = left + Probe.width(["71,3 kg", "22,4 %", "23,3", "34,2 kg"][index], 20) + 8
            return [("Gut", right, top + 21, 9)]
        }, truth: Probe.more(["body.bmi": "23,3", "body.muscleMass": "34,2 kg"])),
        Probe("Q02 Verlauf ohne Jahr, neueste zuerst", """
        Gewicht
        12.06.|71,3 kg
        15.03.|72,0 kg
        12.01.|74,1 kg
        Körperfett
        12.06.|22,4 %
        15.03.|23,6 %
        12.01.|25,9 %
        """, truth: kg),
        Probe("Q03 Laborverlauf ohne Jahr, neueste zuerst", """
        Ferritin
        12.06.|51 µg/l
        15.03.|64 µg/l
        TSH
        12.06.|1,37 mU/l
        15.03.|1,92 mU/l
        """, truth: ["lab.ferritin": "51 µg/l", "lab.tsh": "1,37 mU/l"]),
        Probe("Q04 Labor-App: vorher, Pfeil, jetzt in drei Stücken", screen: Probe.tiles([("Ferritin", "", "51 µg/l"), ("TSH", "", "1,92 mU/l"), ("CRP", "", "0,7 mg/l")], columns: 1, name: 11, change: 9, value: 20) { index, _, top in
            let y: Double = top + 19.8
            return [("→", 125, y, 20), (["64 µg/l", "1,37 mU/l", "1,1 mg/l"][index], 155, y, 20)]
        }, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l"]),
        Probe("Q05 „Start“ über dem Namen, ohne „Ziel“ daneben", screen: pairs([("Start", "Gewicht", "78,0 kg"), ("Letzte", "Muskelmasse", "33,1 kg")]), truth: [:]),
        Probe("Q06 nur Schranken hinter dem Pfeil", """
        CRP|1,1|mg/l|→|< 5,0
        LDL-Cholesterin|108|mg/dl|→|< 116
        """, truth: ["lab.crp": "1,1 mg/l", "lab.ldl": "108 mg/dl"]),
        Probe("Q07 großer Wert mit Bereich dahinter", screen: Probe.tiles([("Gewicht", "", "71,3 kg (60 - 80)"), ("FFMI", "", "18,1 (17 - 20)"), ("Muskelprotein", "", "10,8 kg (10,1 - 12,4)")], columns: 1, name: 11, change: 9, value: 18), truth: ["body.weight": "71,3 kg", "body.ffmi": "18,1", "body.muscleProtein": "10,8 kg"]),
        Probe("Q08 biologisches Alter in einer Liste", """
        Gewicht|71,3 kg
        Biologisches Alter|31
        Stoffwechselalter|33 Jahre
        Biological age|31 years
        """, truth: ["body.weight": "71,3 kg"]),
        Probe("Q09 Grundumsatz ohne Einheit", "Gewicht|71,3 kg\nGrundumsatz|1564", truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("Q10 Grundumsatz, Einheit am Namen", "Gewicht (kg)|71,3\nGrundumsatz (kcal)|1.564", truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("Q11 Grundumsatz mit Leerzeichen als Tausender", "Gewicht|71,3 kg\nGrundumsatz|1 564 kcal", truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("Q12 BMR in kcal/day und Ziel daneben", "Weight|71.3 kg\nBMR|1564 kcal/day\nBMR goal|1700 kcal\nActive|520 kcal", truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("Q13 Kacheln Grundumsatz mit Punkt, Komma, Leerzeichen", screen: Probe.tiles([("Grundumsatz", "▲ 620 kcal", "1.564 kcal"), ("Gewicht", "", "71,3 kg")], columns: 2, name: 11, change: 9, value: 20), truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("Q14 Kachel Grundumsatz mit Leerzeichen", screen: Probe.tiles([("Grundumsatz", "▲ 620 kcal", "1 564 kcal"), ("Gewicht", "", "71,3 kg")], columns: 2, name: 11, change: 9, value: 20), truth: ["body.weight": "71,3 kg", "body.basalRate": "1564 kcal"]),
        Probe("Q15 Bereiche hinter den neuen Werten", """
        Messwert|Ergebnis|Einheit|Normbereich
        FFMI|18,1|kg/m²|17,0 - 20,0
        Muskelprotein|10,8|kg|10,1 - 12,4
        Grundumsatz|1564|kcal|1450 - 1700
        """, truth: ["body.ffmi": "18,1", "body.muscleProtein": "10,8 kg", "body.basalRate": "1564 kcal"]),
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
            for (place, value) in [right, picked, wrong, open.count, bad].enumerated() { sum[place] += value }
            print("KORPUS # \(one.name) | r \(right) | a \(picked) | f \(wrong) | n \(open.count) | FA \(bad)\(reading.isUnderstood ? "" : " | NICHT VERSTANDEN")")
            for note in notes { print("KORPUS    \(note)") }
            for line in reading.unknown { print("KORPUS    - \(line.reason): „\(line.source)“") }
            for (key, value) in open.sorted(by: { $0.key < $1.key }) { print("KORPUS    fehlt \(key) \(value)") }
        }
        print("KORPUS SUMME aus \(Self.list.count): r \(sum[0]), a \(sum[1]), f \(sum[2]), n \(sum[3]), FA \(sum[4])")
    }
}
