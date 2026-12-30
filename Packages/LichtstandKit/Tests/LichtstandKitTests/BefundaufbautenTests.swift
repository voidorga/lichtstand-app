import Foundation
import Testing
@testable import LichtstandKit

/// 64 Aufbauten, die sich ein unabhängiger Prüfer ausgedacht hat, ohne die Regeln darauf abzustimmen. Alle Zahlen sind erfunden.

struct Probe: Sendable {
    let name: String, page: ReportPage, truth: [String: String]
    var isLab = false

    /// Zeilen mit Zellen, getrennt mit „|“.
    init(_ name: String, _ lines: String, columns: [Double] = [0.08, 0.36, 0.52, 0.66, 0.8], hasTable: Bool = false, truth: [String: String]) {
        let rows = lines.split(separator: "\n").map { $0.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }
        var pieces: [ReportPiece] = []
        for (index, row) in rows.enumerated() {
            for (column, text) in row.enumerated() where !text.isEmpty {
                let left = columns[min(column, columns.count - 1)], y = 0.06 + Double(index) * 0.03
                pieces.append(ReportPiece(text, left: left, leftY: y, right: left + Double(text.count) * 0.009, rightY: y, height: 0.014))
            }
        }
        self.name = name; self.truth = truth; page = ReportPage(tables: hasTable ? [rows] : [], pieces: pieces)
    }

    /// Text auf einem Bildschirm, 390 Punkte breit: linke obere Ecke und Schriftgröße.
    init(_ name: String, screen: [(String, Double, Double, Double)], tilt: Double = 0, truth: [String: String]) {
        self.name = name; self.truth = truth
        page = ReportPage(pieces: screen.map { text, x, top, size in
            let left = x / 390, y = (top + size * 0.6) / 390, right = left + Self.width(text, size) / 390
            return ReportPiece(text, left: left * cos(tilt) - y * sin(tilt), leftY: left * sin(tilt) + y * cos(tilt), right: right * cos(tilt) - y * sin(tilt), rightY: right * sin(tilt) + y * cos(tilt), height: size * 1.1 / 390)
        })
    }

    static func width(_ text: String, _ size: Double) -> Double { Double(text.count) * size * 0.55 }

    static let kg = ["body.weight": "71,3 kg", "body.bodyFat": "22,4 %"]
    static func more(_ new: [String: String]) -> [String: String] { kg.merging(new) { $1 } }

    /// Kacheln: Name, Veränderung, Wert. `place`: Lage der Teile in einer Kachel.
    static func tiles(_ all: [(String, String, String)], columns: Int, name: Double, change: Double, value: Double, step: Double = 100, gap: Double = 6, below: Double? = nil, centered: Bool = false, extra: (Int, Double, Double) -> [(String, Double, Double, Double)] = { _, _, _ in [] }) -> [(String, Double, Double, Double)] {
        var out: [(String, Double, Double, Double)] = []
        let width = 370.0 / Double(columns)
        for (index, tile) in all.enumerated() {
            let left = 16 + Double(index % columns) * width, top = 150 + Double(index / columns) * step
            if centered {
                let middle = left + width / 2, line = Self.width(tile.0, name) + (tile.1.isEmpty ? 0 : gap + Self.width(tile.1, change))
                out.append((tile.0, middle - line / 2, top, name))
                if !tile.1.isEmpty { out.append((tile.1, middle - line / 2 + Self.width(tile.0, name) + gap, top + 1, change)) }
                out.append((tile.2, middle - Self.width(tile.2, value) / 2, top + name * 1.8, value))
            } else {
                out.append((tile.0, left, top, name))
                if !tile.1.isEmpty { out.append((tile.1, left + Self.width(tile.0, name) + gap, top + 1, change)) }
                out.append((tile.2, left, top + (below ?? name * 1.8), value))
            }
            out += extra(index, left, top)
        }
        return out
    }

    private static let four = [("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("Muskelmasse", "0,9 kg", "34,2 kg"), ("Knochenmasse", "1,1 kg", "2,8 kg")]
    private static let fourTruth = more(["body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg"])

    private static var beside: [(String, Double, Double, Double)] {
        var out: [(String, Double, Double, Double)] = []
        for (index, tile) in four.enumerated() {
            let y: Double = 150 + Double(index) * 60
            out.append((tile.0, 16, y, 14)); out.append((tile.2, 130, y, 14)); out.append((tile.1, 16, y + 20, 11))
        }
        return out
    }

    static let all: [Probe] = [
        // MARK: Kacheln
        Probe("K01 zwei Spalten, Text mittig", screen: tiles(four, columns: 2, name: 11, change: 9, value: 20, centered: true), truth: fourTruth),
        Probe("K02 eine Spalte, Text mittig", screen: tiles(four, columns: 1, name: 13, change: 10, value: 28, centered: true), truth: fourTruth),
        Probe("K03 eine Spalte, links, Verhältnis 1 zu 3", screen: tiles(four, columns: 1, name: 11, change: 10, value: 33, below: 18), truth: fourTruth),
        Probe("K04 drei Spalten, schmal", screen: tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("BMI", "0,2", "23,3"), ("Muskelmasse", "0,9 kg", "34,2 kg"), ("Knochenmasse", "1,1 kg", "2,8 kg"), ("Viszeralfett", "1", "5")], columns: 3, name: 9, change: 7, value: 16), truth: more(["body.bmi": "23,3", "body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.visceralFat": "5 Stufe"])),
        Probe("K05 drei Spalten, schief fotografiert", screen: tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("BMI", "0,2", "23,3"), ("Muskelmasse", "0,9 kg", "34,2 kg"), ("Knochenmasse", "1,1 kg", "2,8 kg"), ("Viszeralfett", "1", "5")], columns: 3, name: 9, change: 7, value: 16), tilt: 0.04, truth: more(["body.bmi": "23,3", "body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.visceralFat": "5 Stufe"])),
        Probe("K06 Wert nur wenig größer als der Name", screen: tiles(four, columns: 2, name: 12, change: 11, value: 14, below: 20), truth: fourTruth),
        Probe("K07 Wert kleiner als der Name, weiter Abstand", screen: tiles(four, columns: 2, name: 16, change: 13, value: 15, step: 130, below: 56), truth: fourTruth),
        Probe("K08 große Zahl über dem Namen, eine Spalte", screen: stacked([("71,3 kg", "Gewicht"), ("55,3 kg", "Magermasse"), ("34,2 kg", "Muskelmasse"), ("22,4 %", "Körperfett")], columns: 1), truth: more(["body.leanMass": "55,3 kg", "body.muscleMass": "34,2 kg"])),
        Probe("K09 große Zahl über dem Namen, zwei Spalten", screen: stacked([("71,3 kg", "Gewicht"), ("23,3", "BMI"), ("55,3 kg", "Magermasse"), ("22,4 %", "Körperfett"), ("34,2 kg", "Muskelmasse"), ("54,1 %", "Körperwasser")], columns: 2), truth: more(["body.bmi": "23,3", "body.leanMass": "55,3 kg", "body.muscleMass": "34,2 kg", "body.bodyWater": "54,1 %"])),
        Probe("K10 BMI in zwei Stücke zerteilt", screen: [("Gewicht", 16, 150, 11), ("71,3 kg", 16, 170, 20), ("BMI", 201, 150, 11), ("23", 201, 170, 20), (",3", 224, 175, 13)], truth: ["body.weight": "71,3 kg", "body.bmi": "23,3"]),
        Probe("K11 vorher und jetzt mit Pfeil im großen Wert", screen: [("Gewicht", 16, 150, 11), ("72,0 → 71,3 kg", 16, 170, 20), ("BMI", 201, 150, 11), ("23,5 → 23,3", 201, 170, 20), ("Viszeralfett", 16, 250, 11), ("7 → 5", 16, 270, 20)], truth: ["body.weight": "71,3 kg", "body.bmi": "23,3", "body.visceralFat": "5 Stufe"]),
        Probe("K12 Blutdruck als Kachel", screen: tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Blutdruck", "", "124/79 mmHg")], columns: 2, name: 11, change: 9, value: 20), truth: ["body.weight": "71,3 kg", "body.bloodPressure": "124/79 mmHg"]),
        Probe("K13 umbrochener Name, Idealgewicht", screen: [("71,3 kg", 130, 90, 34), ("Ideales", 16, 170, 11), ("Gewicht", 16, 184, 11), ("66,8 kg", 16, 202, 20), ("Körperfett", 201, 184, 11), ("22,4 %", 201, 202, 20)], truth: ["body.bodyFat": "22,4 %"]),
        Probe("K14 Ziel und voriger Wert klein darunter", screen: tiles([("Gewicht", "", "71,3 kg"), ("Körperfett", "", "22,4 %")], columns: 2, name: 11, change: 9, value: 20) { index, left, top in
            let goal: String = index == 0 ? "Ziel 66,0 kg" : "Ziel 18,0 %", last: String = index == 0 ? "zuletzt 72,0 kg" : "zuletzt 25,8 %"
            return [(goal, left, top + 48, 9), (last, left, top + 62, 9)]
        }, truth: kg),
        Probe("K15 Veränderung rechts neben dem Wert", screen: tiles(four.map { ($0.0, "", $0.2) }, columns: 2, name: 11, change: 9, value: 20) { index, left, top in [(four[index].1, left + 95, top + 25, 10)] }, truth: fourTruth),
        Probe("K16 Wert neben dem Namen, Veränderung darunter", screen: beside, truth: fourTruth),
        Probe("K17 Symbol vor dem Namen als Buchstabe gelesen", screen: tiles(four.map { ("O " + $0.0, $0.1, $0.2) }, columns: 2, name: 11, change: 9, value: 20), truth: fourTruth),
        Probe("K18 zwei Kacheln je Zeile in einem Stück", screen: [("Gewicht ▼ 0,7 kg Körperfett ▼ 3,4 %", 16, 150, 11), ("71,3 kg 22,4 %", 16, 170, 20), ("Muskelmasse ▲ 0,9 kg Knochenmasse ▲ 1,1 kg", 16, 250, 11), ("34,2 kg 2,8 kg", 16, 270, 20)], truth: fourTruth),
        Probe("K19 Kacheln je Körperteil ohne Überschrift", screen: tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Muskelmasse", "0,9 kg", "34,2 kg"), ("Arm links", "0,1 kg", "3,1 kg"), ("Arm rechts", "0,1 kg", "3,2 kg"), ("Rumpf", "0,4 kg", "24,6 kg"), ("Bein links", "0,2 kg", "9,1 kg")], columns: 2, name: 11, change: 9, value: 20), truth: ["body.weight": "71,3 kg", "body.muscleMass": "34,2 kg"]),
        Probe("K20 zwei Verlaufskurven mit Achse", screen: [("Gewicht (kg)", 16, 150, 14), ("76", 16, 180, 9), ("74", 16, 220, 9), ("72", 16, 260, 9), ("Jan", 60, 285, 9), ("Mär", 160, 285, 9), ("Körperfett (%)", 16, 330, 14), ("30", 16, 360, 9), ("25", 16, 400, 9), ("20", 16, 440, 9), ("Jan", 60, 465, 9), ("Mär", 160, 465, 9)], truth: [:]),
        Probe("K21 englische Studio-App", screen: tiles([("Weight", "1.4 kg", "71.3 kg"), ("Body Fat", "3.4 %", "22.4 %"), ("Skeletal Muscle Mass", "0.9 kg", "34.2 kg"), ("Body Water", "26.1 %", "54.1 %"), ("FFMI", "0.2", "18.1"), ("Metabolic Age", "", "31")], columns: 2, name: 11, change: 9, value: 20), truth: more(["body.muscleMass": "34,2 kg", "body.bodyWater": "54,1 %", "body.ffmi": "18,1"])),
        // MARK: Listen und Berichte vom Körper
        Probe("B01 Liste einer Waage, englisch", """
        Weight|71.3kg|Normal
        BMI|23.3|Normal
        Body Fat|22.4%|High
        Fat-free Body Weight|55.3kg
        Subcutaneous Fat|19.1%|High
        Visceral Fat|5|Normal
        Body Water|54.1%|Normal
        Skeletal Muscle|48.6%|Normal
        Muscle Mass|52.5kg|Normal
        Bone Mass|2.8kg|Normal
        Protein|17.2%|Normal
        BMR|1564kcal|Normal
        Metabolic Age|31
        """, truth: more(["body.bmi": "23,3", "body.visceralFat": "5 Stufe", "body.bodyWater": "54,1 %", "body.muscleMass": "52,5 kg", "body.boneMass": "2,8 kg", "body.basalRate": "1564 kcal"])),
        Probe("B02 Pfund statt Kilogramm", """
        Weight|157.2|lb
        Body Fat|35.2 lb|22.4 %
        Lean Mass|122.0|lb
        """, truth: ["body.bodyFat": "22,4 %"]),
        Probe("B03 Ernährungsplan unter der Messung", """
        Gewicht|71,3 kg
        Muskelmasse|34,2 kg
        Empfohlene Verteilung der Nährstoffe
        Kohlenhydrate|45 %
        Eiweiß|25 %
        Fett|30 %
        """, truth: ["body.weight": "71,3 kg", "body.muscleMass": "34,2 kg"]),
        Probe("B04 Nährstoffe ohne Hinweis darüber", """
        Gewicht|71,3 kg
        Muskelmasse|34,2 kg
        Tagesbedarf|2150 kcal
        Kohlenhydrate|45 %
        Eiweiß|25 %
        Fett|30 %
        """, truth: ["body.weight": "71,3 kg", "body.muscleMass": "34,2 kg"]),
        Probe("B05 Trainingsziel steht oben", """
        Dein Ziel: Muskelaufbau
        Gewicht|71,3 kg
        Körperfett|22,4 %
        Muskelmasse|34,2 kg
        """, truth: more(["body.muscleMass": "34,2 kg"])),
        Probe("B06 Einstufung in eigener Zeile", """
        Gewicht|71,3 kg
        Normalgewicht
        Körperfett|22,4 %
        Leicht erhöht
        Muskelmasse|34,2 kg
        Gut
        """, truth: more(["body.muscleMass": "34,2 kg"])),
        Probe("B07 Verlauf je Wert, älteste zuerst", """
        Gewicht
        12.01.2026|74,1 kg
        15.03.2026|72,0 kg
        12.06.2026|71,3 kg
        Körperfett
        12.01.2026|25,9 %
        15.03.2026|23,6 %
        12.06.2026|22,4 %
        """, truth: kg),
        Probe("B08 Verlauf je Wert, neueste zuerst", """
        Gewicht
        12.06.2026|71,3 kg
        15.03.2026|72,0 kg
        Körperfett
        12.06.2026|22,4 %
        15.03.2026|23,6 %
        """, truth: kg),
        Probe("B09 Erste und letzte Messung", """
        |Erste Messung|Letzte Messung|Unterschied
        Gewicht|74,1 kg|71,3 kg|-2,8 kg
        Körperfett|25,9 %|22,4 %|-3,5 %
        Muskelmasse|33,1 kg|34,2 kg|+1,1 kg
        """, truth: more(["body.muscleMass": "34,2 kg"])),
        Probe("B10 Start, Aktuell, Ziel ohne Einheiten in den Zellen", """
        Messwert|Start|Aktuell|Ziel
        Gewicht (kg)|74,1|71,3|66,0
        Körperfett (%)|25,9|22,4|18,0
        Knochenmasse (kg)|2,7|2,8|2,8
        """, hasTable: true, truth: more(["body.boneMass": "2,8 kg"])),
        Probe("B11 Durchschnitt daneben", """
        Gewicht|71,3 kg|Ø 7 Tage|71,9 kg
        Körperfett|22,4 %|Ø 7 Tage|22,9 %
        """, truth: kg),
        Probe("B12 Scanbogen mit aufsteigenden Summen", """
        Body Composition Analysis
        |Values|Total Body Water|Soft Lean Mass|Fat Free Mass|Weight
        Total Body Water (L)|38.6|38.6|49.4|52.3|71.3
        Protein (kg)|10.8
        Minerals (kg)|2.9
        Body Fat Mass (kg)|16.0
        """, columns: [0.06, 0.28, 0.42, 0.56, 0.7, 0.84], truth: ["body.bodyWater": "38,6 l"]),
        Probe("B13 DEXA deutsch", """
        DXA-Ganzkörpermessung vom 12.06.2026
        Körperfettanteil gesamt|22,4 %
        Fettmasse gesamt|16,0 kg
        Magermasse gesamt|52,5 kg
        Knochenmineralgehalt|2,8 kg
        Viszerales Fett (VAT)|412 g
        Fettanteil android|24,8 %
        Fettanteil gynoid|27,1 %
        T-Score|-0,4
        """, truth: ["body.bodyFat": "22,4 %", "body.leanMass": "52,5 kg"]),
        Probe("B14 DEXA englisch, Summe mit Perzentile", """
        Region|Fat (kg)|Lean (kg)|BMC (kg)|Total Mass (kg)|Region % Fat|YN %ile
        Arms|1.6|5.6|0.4|7.6|21.1|41
        Legs|5.9|17.9|1.0|24.8|23.8|38
        Trunk|7.4|25.6|0.8|33.8|21.9|44
        Total|16.0|52.5|2.8|71.3|22.4|42
        """, columns: [0.05, 0.18, 0.31, 0.44, 0.57, 0.72, 0.88], hasTable: true, truth: ["body.bodyFat": "22,4 %"]),
        Probe("B15 zwei Messreihen, Datum nur in einer Spalte links", """
        Datum|Gewicht|Fett|Muskeln|Wasser
        12.06.2026|71,3 kg|22,4 %|34,2 kg|54,1 %
        15.03.2026|72,0 kg|23,6 %|33,8 kg|53,2 %
        """, columns: [0.06, 0.28, 0.46, 0.64, 0.82], hasTable: true, truth: kg),
        Probe("B16 Skala mit vier Zahlen in der Zeile", """
        Gewicht|50 60 70 80|71,3 kg
        Körperfett|10 20 30 40|22,4 %
        BMI|18,5 25 30 35|23,3
        """, truth: more(["body.bmi": "23,3"])),
        // MARK: Labor
        Probe("L01 Vorwert ohne Kopfzeile", """
        Ferritin|64|51|µg/l|30 - 400
        Hämoglobin|14,2|13,9|g/dl|12,0 - 16,0
        TSH|1,37|1,92|mU/l|0,40 - 4,00
        CRP|1,1|0,7|mg/l|< 5,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.hemoglobin": "14,2 g/dl", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l"]),
        Probe("L02 Spalte mit Einheiten abgeschnitten", """
        Untersuchung|Ergebnis||Referenzbereich
        Ferritin|64||30 - 400
        Hämoglobin|14,2||12,0 - 16,0
        TSH|1,37||0,40 - 4,00
        """, truth: ["lab.ferritin": "64 µg/l", "lab.hemoglobin": "14,2 g/dl", "lab.tsh": "1,37 mU/l"]),
        Probe("L03 Kommentar zwischen den Zeilen", """
        Untersuchung|Ergebnis|Einheit|Referenzbereich
        Ferritin|64|µg/l|30 - 400
        Keine Änderung der Medikation nötig
        Hämoglobin|14,2|g/dl|12,0 - 16,0
        TSH|1,37|mU/l|0,40 - 4,00
        """, truth: ["lab.ferritin": "64 µg/l", "lab.hemoglobin": "14,2 g/dl", "lab.tsh": "1,37 mU/l"]),
        Probe("L04 neueste Spalte leer", """
        Untersuchung|12.06.2026|15.03.2026|Einheit|Referenzbereich
        Ferritin|64|51|µg/l|30 - 400
        Vitamin D||27|ng/ml|30 - 60
        TSH|1,37|1,92|mU/l|0,40 - 4,00
        """, hasTable: true, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"]),
        Probe("L05 Vorwert vor dem Ergebnis", """
        Untersuchung|Vorwert|Ergebnis|Einheit|Normbereich
        Ferritin|51|64|µg/l|30 - 400
        LDL-Cholesterin|131|108 |mg/dl|< 116
        Kalium|4,4|4,1|mmol/l|3,5 - 5,1
        """, truth: ["lab.ferritin": "64 µg/l", "lab.ldl": "108 mg/dl", "lab.potassium": "4,1 mmol/l"]),
        Probe("L06 englisch, Current und Previous mit Datum", """
        Tests|Current Result|Flag|Previous Result and Date|Units|Reference Interval
        Ferritin|64||51 03/15/2026|ng/mL|30-400
        LDL Cholesterol|128|High|131 03/15/2026|mg/dL|0-99
        Hemoglobin|14.2||13.9 03/15/2026|g/dL|12.0-16.0
        """, columns: [0.05, 0.24, 0.38, 0.48, 0.7, 0.82], truth: ["lab.ferritin": "64 ng/ml", "lab.ldl": "128 mg/dl", "lab.hemoglobin": "14,2 g/dl"]),
        Probe("L07 Zielwert statt Bereich", """
        Untersuchung|Ergebnis|Einheit|Referenzbereich
        LDL-Cholesterin|128 +|mg/dl|Zielwert < 100
        Vitamin D|38|ng/ml|optimal 40 - 60
        Triglyceride|112|mg/dl|< 150
        """, truth: ["lab.ldl": "128 mg/dl", "lab.vitamin-d": "38 ng/ml", "lab.triglycerides": "112 mg/dl"]),
        Probe("L08 zwei Labortage untereinander", """
        Entnahme 12.06.2026
        Ferritin|64|µg/l|30 - 400
        CRP|1,1|mg/l|< 5,0
        Vorbefund 15.03.2026
        Ferritin|51|µg/l|30 - 400
        CRP|0,7|mg/l|< 5,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l"]),
        Probe("L09 Hinweis mit Ziel über der Tabelle", """
        Empfohlene Kontrolle in drei Monaten
        Untersuchung|Ergebnis|Einheit|Referenzbereich
        Ferritin|64|µg/l|30 - 400
        Kreatinin|0,82|mg/dl|0,50 - 0,90
        """, truth: ["lab.ferritin": "64 µg/l", "lab.creatinine": "0,82 mg/dl"]),
        // MARK: Zweiter Durchgang
        Probe("K22 Zeile „vor 3 Tagen“ zwischen Name und Wert", screen: tiles(four, columns: 2, name: 11, change: 9, value: 20, below: 34) { _, left, top in [("vor 3 Tagen", left, top + 16, 9)] }, truth: fourTruth),
        Probe("K23 Veränderung in eigener Zeile unter dem Namen", screen: tiles(four.map { ($0.0, "", $0.2) }, columns: 2, name: 11, change: 9, value: 20, below: 34) { index, left, top in [(four[index].1, left, top + 16, 9)] }, truth: fourTruth),
        Probe("K24 Einheit klein in eigenem Stück", screen: tiles(four.map { ($0.0, $0.1, String($0.2.prefix { $0 != " " })) }, columns: 2, name: 11, change: 9, value: 24) { index, left, top in [(String(four[index].2.suffix(2)).trimmingCharacters(in: .whitespaces), left + 58, top + 29, 11)] }, truth: fourTruth),
        Probe("K25 Nachkommastelle klein mit Einheit", screen: [("Gewicht", 16, 150, 11), ("71", 16, 170, 26), (",3 kg", 46, 180, 13), ("Körperfett", 201, 150, 11), ("22", 201, 170, 26), (",4 %", 231, 180, 13), ("Knochenmasse", 16, 250, 11), ("2", 16, 270, 26), (",8 kg", 32, 280, 13)], truth: more(["body.boneMass": "2,8 kg"])),
        Probe("K26 Gewicht mit Zusatz in Klammern", screen: tiles([("Gewicht (Ziel)", "", "66,0 kg"), ("Körperfett (Start)", "", "25,9 %")], columns: 2, name: 11, change: 9, value: 20), truth: [:]),
        Probe("K27 Startgewicht, Aktuelles Gewicht, Zielgewicht", screen: tiles([("Startgewicht", "", "78,0 kg"), ("Aktuelles Gewicht", "", "71,3 kg"), ("Zielgewicht", "", "66,0 kg")], columns: 3, name: 10, change: 9, value: 18), truth: ["body.weight": "71,3 kg"]),
        Probe("K28 Name in zwei Zeilen", screen: [("Gewicht", 16, 164, 11), ("71,3 kg", 16, 182, 20), ("Subkutanes", 201, 150, 11), ("Fett", 201, 164, 11), ("19,1 %", 201, 182, 20), ("Viszerales", 16, 250, 11), ("Fett", 16, 264, 11), ("5", 16, 282, 20)], truth: ["body.weight": "71,3 kg", "body.visceralFat": "5 Stufe"]),
        Probe("K30 Wert rechts am Rand, Veränderung unter dem Namen", screen: four.enumerated().flatMap { index, tile -> [(String, Double, Double, Double)] in
            let y: Double = 150 + Double(index) * 60
            return [(tile.0, 16, y, 14), (tile.2, 374 - width(tile.2, 18), y + 4, 18), (tile.1, 16, y + 20, 11)]
        }, truth: fourTruth),
        Probe("K31 nur zwei Karten, Zahl über dem Namen", screen: stacked([("71,3 kg", "Gewicht"), ("22,4 %", "Körperfett")], columns: 1), truth: kg),
        Probe("K32 Körperteile unter eigener Überschrift", screen: tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Magermasse", "0,2 kg", "55,3 kg")], columns: 2, name: 11, change: 9, value: 20) + [("Verteilung", 16, 300, 16), ("Muskelmasse", 60, 330, 12), ("Fett", 260, 330, 12), ("3,1 kg", 60, 370, 18), ("24,6 kg", 60, 420, 18), ("9,1 kg", 60, 470, 18)], truth: ["body.weight": "71,3 kg", "body.leanMass": "55,3 kg"]),
        Probe("K33 Kurve mit aktuellem Wert daneben", screen: [("Gewicht", 16, 150, 14), ("71,3 kg", 290, 148, 18), ("76", 16, 190, 9), ("74", 16, 230, 9), ("72", 16, 270, 9), ("Jan", 60, 295, 9), ("Mär", 160, 295, 9)], truth: ["body.weight": "71,3 kg"]),
        Probe("B17 Verlauf unter einer Überschrift, älteste zuerst, drei Werte", """
        Gewicht
        12.01.2026|74,1 kg
        15.03.2026|72,0 kg
        12.06.2026|71,3 kg
        """, truth: ["body.weight": "71,3 kg"]),
        Probe("B18 Stufen als Beschriftung einer Skala", """
        Gewicht|71,3 kg
        Untergewicht|Normalgewicht|Übergewicht
        Körperfett|22,4 %
        Muskelmasse|34,2 kg
        """, truth: more(["body.muscleMass": "34,2 kg"])),
        Probe("L10 Entnahme am rechten Arm", """
        Blutentnahme rechter Arm
        Ferritin|64|µg/l|30 - 400
        Hämoglobin|14,2|g/dl|12,0 - 16,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.hemoglobin": "14,2 g/dl"]),
        Probe("L11 Zwischenüberschrift Diff. Blutbild", """
        Hämoglobin|14,2|g/dl|12,0 - 16,0
        Diff. Blutbild
        Ferritin|64|µg/l|30 - 400
        TSH|1,37|mU/l|0,40 - 4,00
        """, truth: ["lab.ferritin": "64 µg/l", "lab.hemoglobin": "14,2 g/dl", "lab.tsh": "1,37 mU/l"]),
        Probe("L12 Hinweis „Idealerweise nüchtern“", """
        Idealerweise nüchtern abnehmen
        Triglyceride|112|mg/dl|< 150
        Kalium|4,1|mmol/l|3,5 - 5,1
        """, truth: ["lab.triglycerides": "112 mg/dl", "lab.potassium": "4,1 mmol/l"]),
        Probe("L13 Zielwerte als Zwischenzeile", """
        LDL-Cholesterin|128|mg/dl|< 116
        Zielwerte richten sich nach dem Risiko
        Triglyceride|112|mg/dl|< 150
        Kalium|4,1|mmol/l|3,5 - 5,1
        """, truth: ["lab.ldl": "128 mg/dl", "lab.triglycerides": "112 mg/dl", "lab.potassium": "4,1 mmol/l"]),
        Probe("L14 Labor-App mit Kacheln", screen: tiles([("Ferritin", "12 µg/l", "64 µg/l"), ("TSH", "0,55 mU/l", "1,37 mU/l"), ("Vitamin D", "11 ng/ml", "38 ng/ml"), ("CRP", "0,4 mg/l", "1,1 mg/l")], columns: 2, name: 11, change: 9, value: 20), truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.vitamin-d": "38 ng/ml", "lab.crp": "1,1 mg/l"]),
    ]

    /// Zahl groß oben, Name klein darunter.
    static func stacked(_ all: [(String, String)], columns: Int) -> [(String, Double, Double, Double)] {
        all.enumerated().flatMap { index, tile -> [(String, Double, Double, Double)] in
            let left = 16 + Double(index % columns) * 185, top = 150 + Double(index / columns) * 72
            return [(tile.0, left, top, 24), (tile.1, left, top + 32, 12)]
        }
    }
}

@Suite struct BefundaufbautenTests {
    @Test func nichtsFalschAusgewaehlt() {
        var sum = [0, 0, 0, 0, 0]
        for one in Probe.all {
            let reading = ReportReader(today: DayKey(year: 2026, month: 6, day: 17)).read([one.page])
            let isShown = Self.isShown(reading)
            var open = one.truth, right = 0, picked = 0, wrong = 0, bad = 0, notes: [String] = []
            for finding in reading.findings {
                guard let entry = ReportEntry(finding, own: []) else { continue }
                let unit = switch entry.draft { case .lab(let draft): draft.unit; case .body(let draft): draft.unit }
                let number = finding.lower.isEmpty ? finding.text : "\(finding.text)/\(finding.lower)"
                let shown = unit.isEmpty ? number : "\(number) \(unit)", isChosen = entry.isSelected(.new, last: nil)
                notes.append("\(isChosen ? "[X]" : "[ ]") \(finding.target.key) \(shown) \(finding.doubts) aus „\(finding.source)“")
                guard isShown else { continue }
                if let hit = finding.choices.map(\.key).first(where: { open[$0] == shown }) { open[hit] = nil; right += 1; if isChosen { picked += 1 } }
                else { wrong += 1; if isChosen { bad += 1; notes.append("   ^ FALSCH AUSGEWÄHLT") } }
            }
            #expect(bad == 0, "\(one.name): \(notes)")
            for (place, value) in [right, picked, wrong, open.count, bad].enumerated() { sum[place] += value }
            print("KORPUS # \(one.name) | richtig \(right) | davon ausgewählt \(picked) | falsch \(wrong) | nicht übernommen \(open.count) | falsch ausgewählt \(bad)\(isShown ? "" : " | NICHT VERSTANDEN")")
            for note in notes { print("KORPUS    \(note)") }
            for line in Self.skipped(reading) { print("KORPUS    - \(line)") }
            for (key, value) in open.sorted(by: { $0.key < $1.key }) { print("KORPUS    fehlt \(key) \(value)") }
        }
        // Stand nach der Prüfung. Wer eine Regel ändert, darf keinen Aufbau verlieren.
        #expect(sum[0] >= 172 && sum[2] <= 2)
        print("KORPUS SUMME aus \(Probe.all.count): richtig \(sum[0]), davon ausgewählt \(sum[1]), falsch \(sum[2]), nicht übernommen \(sum[3]), falsch ausgewählt \(sum[4])")
    }

    private static func isShown(_ reading: ReportReading) -> Bool { reading.isUnderstood }
    private static func skipped(_ reading: ReportReading) -> [String] { reading.unknown.map { "\($0.reason): „\($0.source)“" } }
}
