import Foundation
import Testing
@testable import LichtstandKit

/// Ein erfundener Ausdruck, aufgebaut wie die öffentlich beschriebenen Bögen gängiger Geräte. Personen und Werte gibt es nicht.
struct ReportCase: Sendable, CustomTestStringConvertible {
    let name: String
    /// Je Zeile die Zellen, getrennt mit „|“. Eine leere Zelle steht für nichts.
    let lines: [String]
    /// Linke Kante der Spalten in Seitenbreiten.
    var columns: [Double] = [0.08, 0.36, 0.52, 0.66, 0.8]
    /// Was richtig ist: Kennung und „Zahl Einheit“.
    let truth: [String: String]
    /// Vision erkennt auch eine Tabelle.
    var hasTable = false
    var testDescription: String { name }

    init(_ name: String, _ lines: String, columns: [Double]? = nil, truth: [String: String], hasTable: Bool = false) {
        self.name = name; self.lines = lines.split(separator: "\n").map(String.init); self.truth = truth; self.hasTable = hasTable
        if let columns { self.columns = columns }
    }

    var page: ReportPage {
        let rows = lines.map { $0.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }
        var pieces: [ReportPiece] = []
        for (index, row) in rows.enumerated() {
            for (column, text) in row.enumerated() where !text.isEmpty {
                let left = columns[min(column, columns.count - 1)], y = 0.06 + Double(index) * 0.03
                pieces.append(ReportPiece(text, left: left, leftY: y, right: left + Double(text.count) * 0.009, rightY: y, height: 0.014))
            }
        }
        return ReportPage(tables: hasTable ? [rows] : [], pieces: pieces)
    }

    struct Score: Sendable { var right = 0, wrong = 0, missing = 0, wrongAndChosen = 0, notes: [String] = [] }

    /// Was die Prüfseite zeigt, verglichen mit der Wahrheit. Ein richtiger Vorschlag fürs Komma zählt als richtig.
    var score: Score {
        let reading = ReportReader(today: DayKey(year: 2026, month: 6, day: 17)).read([page])
        var score = Score(), open = truth
        for finding in reading.findings {
            guard let entry = ReportEntry(finding, own: []) else { continue }
            let unit = switch entry.draft { case .lab(let draft): draft.unit; case .body(let draft): draft.unit }
            let number = finding.lower.isEmpty ? finding.text : "\(finding.text)/\(finding.lower)"
            let all = [number, entry.suggestion].compactMap { $0 }.map { unit.isEmpty ? $0 : "\($0) \(unit)" }
            let isChosen = entry.isSelected(.new, last: nil)
            let hit = finding.choices.map(\.key).first { key in open[key].map { all.contains($0) } == true }
            // Ausgewählt wird die gelesene Zahl, nicht der Vorschlag.
            if let hit, !isChosen || open[hit] == all[0] { open[hit] = nil; score.right += 1; continue }
            score.wrong += 1
            if isChosen { score.wrongAndChosen += 1 }
            score.notes.append("\(isChosen ? "FALSCH AUSGEWÄHLT" : "falsch") \(finding.target.key) \(all[0]) aus „\(finding.source)“")
        }
        score.missing = open.count
        score.notes += open.sorted { $0.key < $1.key }.map { "fehlt \($0.key) \($0.value)" }
        return score
    }

    /// Dieselbe erfundene Person: 82,4 kg, 181 cm.
    private static let whole = ["body.weight": "82,4 kg", "body.bodyFat": "18,4 %"]
    private static func whole(_ more: [String: String]) -> [String: String] { whole.merging(more) { $1 } }

    static let all: [ReportCase] = [
        ReportCase("InBody deutsch", """
        Körperzusammensetzung
        Körperwasser (L)|49,2 (41,0 ~ 50,2)
        Proteine (kg)|13,4 (11,0 ~ 13,4)
        Mineralien (kg)|4,58 (3,79 ~ 4,63)
        Körperfettmasse (kg)|15,2 (8,7 ~ 17,4)
        Gewicht (kg)|82,4 (61,3 ~ 82,9)
        Muskel-Fett-Analyse
        |55 70 85 100 115 130 145 160 175 190 205
        Gewicht (kg)|82,4
        |70 80 90 100 110 120 130 140 150 160 170
        Skelettmuskelmasse (kg)|38,1
        |40 60 80 100 160 220 280 340 400 460 520
        Körperfettmasse (kg)|15,2
        Adipositas-Analyse
        BMI (kg/m²)|25,2
        Prozentualer Körperfettanteil (%)|18,4
        Segmentale Magermasse-Analyse
        Rechter Arm|3,92 kg|112,4 %|Normal
        Rumpf|30,1 kg|104,2 %|Normal
        Gewichtskontrolle
        Zielgewicht|78,6 kg
        Gewichtskontrolle|-3,8 kg
        Fettkontrolle|-3,8 kg
        Muskelkontrolle|0,0 kg
        """, truth: whole(["body.bodyWater": "49,2 l", "body.muscleMass": "38,1 kg", "body.bmi": "25,2"])),
        ReportCase("InBody englisch", """
        Body Composition Analysis
        Total Body Water (L)|49.2 (41.0 ~ 50.2)
        Body Fat Mass (kg)|15.2 (8.7 ~ 17.4)
        Weight (kg)|82.4 (61.3 ~ 82.9)
        Muscle-Fat Analysis
        SMM (kg)|70 80 90 100 110 120 130 140 150|38.1
        Obesity Analysis
        BMI (kg/m²)|10.0 15.0 18.5 22.0 25.0 30.0 35.0 40.0|25.2
        PBF (%)|0.0 5.0 10.0 15.0 20.0 25.0 30.0 35.0|18.4
        Weight Control
        Target Weight|78.6 kg
        Weight Control|-3.8 kg
        Fat Control|-3.8 kg
        Body Composition History
        Weight (kg)|84.1|83.0|82.4
        SMM (kg)|37.6|37.9|38.1
        PBF (%)|20.1|19.2|18.4
        """, columns: [0.08, 0.3, 0.75, 0.88], truth: whole(["body.bodyWater": "49,2 l", "body.muscleMass": "38,1 kg", "body.bmi": "25,2"])),
        ReportCase("Tanita", """
        Körperanalyse
        Größe|181 cm
        Gewicht|82,4 kg
        Fett %|18,4 %
        Fettmasse|15,2 kg
        FFM|67,2 kg
        Muskelmasse|63,8 kg
        TBW|49,2 kg
        TBW %|59,7 %
        Knochenmasse|3,4 kg
        Grundumsatz|1890 kcal
        Metabolisches Alter|32
        Viszeralfett|6
        BMI|25,2
        Idealgewicht|72,1 kg
        Segmentanalyse
        Fett % rechter Arm|16,2 %|0,7 kg
        Muskelmasse rechter Arm|3,7 kg
        Fett % Rumpf|19,8 %|8,6 kg
        Muskelmasse Rumpf|33,4 kg
        """, truth: whole(["body.leanMass": "67,2 kg", "body.muscleMass": "63,8 kg", "body.bodyWater": "59,7 %", "body.boneMass": "3,4 kg", "body.visceralFat": "6 Stufe", "body.bmi": "25,2", "body.basalRate": "1890 kcal"])),
        ReportCase("Segmente mit Überschrift je Körperteil", """
        Gewicht|82,4 kg
        Körperfett|18,4 %
        Muskelmasse|63,8 kg
        Segmentanalyse
        Linker Arm
        Muskelmasse|3,6 kg
        Körperfett|16,9 %
        Rechtes Bein
        Muskelmasse|10,9 kg
        Körperfett|15,1 %
        Rumpf
        Muskelmasse|33,4 kg
        Körperfett|19,8 %
        """, truth: whole(["body.muscleMass": "63,8 kg"])),
        ReportCase("Segmente als Tabelle", """
        Messwert|Ergebnis|Einheit
        Gewicht|82,4|kg
        Körperfett|18,4|%
        Region|Muskelmasse|Fettmasse
        Rechter Arm|3,7 kg|0,7 kg
        Linker Arm|3,6 kg|0,8 kg
        Rechtes Bein|10,9 kg|2,3 kg
        Rumpf|33,4 kg|8,6 kg
        """, truth: whole, hasTable: true),
        ReportCase("Name über der Zahl", """
        Gewicht|BMI
        82,4 kg|25,2 kg/m²
        Fettfreie Masse (FFM)|Fettmasse (FM)
        67,2 kg|15,2 kg
        Skelettmuskelmasse (SMM)|Körperfett
        38,1 kg|18,4 %
        Bauchumfang|Phasenwinkel
        88 cm|5,6 °
        """, columns: [0.1, 0.55], truth: whole(["body.bmi": "25,2", "body.leanMass": "67,2 kg", "body.muscleMass": "38,1 kg", "body.waist": "88 cm"])),
        ReportCase("Kacheln, Zahl über dem Namen", """
        Messung vom 12.06.2026
        82,4 kg|25,2
        Gewicht|BMI
        18,4 %|63,8 kg
        Körperfett|Muskelmasse
        59,7 %|3,4 kg
        Körperwasser|Knochenmasse
        """, columns: [0.1, 0.55], truth: whole(["body.bmi": "25,2", "body.muscleMass": "63,8 kg", "body.bodyWater": "59,7 %", "body.boneMass": "3,4 kg"])),
        ReportCase("Kacheln mit Veränderung darunter", """
        Gewicht|Körperfett
        82,4 kg|18,4 %
        +0,6 kg|-0,4 %
        Muskelmasse|Körperwasser
        63,8 kg|59,7 %
        +0,3 kg|+0,2 %
        Knochenmasse|Viszeralfett
        3,4 kg|6
        +0,1 kg|0
        """, columns: [0.1, 0.55], truth: whole(["body.muscleMass": "63,8 kg", "body.bodyWater": "59,7 %", "body.boneMass": "3,4 kg", "body.visceralFat": "6 Stufe"])),
        ReportCase("Kacheln in einer Spalte, Zahl und Einheit getrennt", """
        Gewicht
        82,4|kg
        Körperfett
        18,4|%
        Muskelmasse
        63,8|kg
        """, columns: [0.1, 0.18], truth: whole(["body.muscleMass": "63,8 kg"])),
        ReportCase("Liste, Veränderung hinter dem Wert", """
        Gewicht|82,4 kg|+0,6 kg
        Körperfett|18,4 %|-0,4 %
        Muskelmasse|63,8 kg|↑ 0,3 kg
        Knochenmasse|3,4 kg|0,1 kg
        BMI|25,2|+0,2
        """, truth: whole(["body.muscleMass": "63,8 kg", "body.boneMass": "3,4 kg", "body.bmi": "25,2"])),
        ReportCase("Liste, Veränderung vor dem Wert", """
        Gewicht|+0,6 kg|82,4 kg
        Körperfett|-2,4 %|18,4 %
        Muskelmasse|+5,3 kg|63,8 kg
        Knochenmasse|0,1 kg|3,4 kg
        """, truth: whole(["body.muscleMass": "63,8 kg", "body.boneMass": "3,4 kg"])),
        ReportCase("Nur Veränderungen", """
        Gewicht|82,4 kg
        Veränderung seit der letzten Messung
        Gewicht|0,6 kg
        Körperfett|2,4 %
        Muskelmasse|5,3 kg
        Knochenmasse|0,5 kg
        """, truth: ["body.weight": "82,4 kg"]),
        ReportCase("0,6 kg als Gewicht", """
        Gewicht|0,6 kg
        Muskelmasse|0,3 kg
        Körperfett|18,4 %
        """, truth: ["body.bodyFat": "18,4 %"]),
        ReportCase("Spalten: vorher, aktuell, Veränderung, Ziel", """
        Messwert|Vorher|Aktuell|Veränderung|Ziel
        Gewicht|83,0 kg|82,4 kg|-0,6 kg|78,0 kg
        Körperfett|19,1 %|18,4 %|-0,7 %|15,0 %
        Muskelmasse|63,5 kg|63,8 kg|+0,3 kg|64,0 kg
        """, columns: [0.08, 0.3, 0.46, 0.62, 0.82], truth: whole(["body.muscleMass": "63,8 kg"])),
        ReportCase("Spalten: heute, Ziel, Differenz", """
        |Heute|Zielwert|Differenz
        Gewicht|82,4 kg|78,0 kg|4,4 kg
        Körperfett|18,4 %|15,0 %|3,4 %
        """, truth: whole),
        ReportCase("Mehrere Messungen, neueste rechts", """
        |12.01.2026|15.03.2026|12.06.2026
        Gewicht (kg)|84,1|83,0|82,4
        Körperfett (%)|20,1|19,2|18,4
        Muskelmasse (kg)|62,9|63,5|63,8
        """, truth: whole(["body.muscleMass": "63,8 kg"])),
        ReportCase("Mehrere Messungen, neueste links", """
        Messwert|12.06.2026|15.03.2026|12.01.2026
        Gewicht (kg)|82,4|83,0|84,1
        Körperfett (%)|18,4|19,2|20,1
        """, truth: whole, hasTable: true),
        ReportCase("Messungen untereinander", """
        Datum|Gewicht (kg)|Körperfett (%)|BMI
        12.01.2026|84,1|20,1|25,7
        15.03.2026|83,0|19,2|25,3
        12.06.2026|82,4|18,4|25,2
        """, truth: whole(["body.bmi": "25,2"]), hasTable: true),
        ReportCase("DEXA je Region", """
        Region|BMC (g)|Fat Mass (g)|Lean Mass (g)|Total Mass (g)|% Fat
        L Arm|212|812|3712|4736|17,1
        R Arm|221|790|3851|4862|16,2
        Trunk|905|7412|30112|38429|19,3
        Total|3120|15162|64118|82400|18,4
        """, columns: [0.06, 0.22, 0.36, 0.52, 0.68, 0.86], truth: ["body.bodyFat": "18,4 %"], hasTable: true),
        ReportCase("Ziele in eigenem Abschnitt", """
        Aktuelle Messung
        Gewicht|82,4 kg
        Körperfett|18,4 %
        Deine Ziele
        Gewicht|78,0 kg
        Körperfett|15,0 %
        """, truth: whole),
        ReportCase("Ziel in derselben Zeile", """
        Gewicht 82,4 kg (Ziel 78,0 kg)
        Körperfett 18,4 % Vorher 19,1 %
        Muskelmasse 63,8 kg Zielbereich 60,0 - 70,0 kg
        """, truth: whole(["body.muscleMass": "63,8 kg"])),
        ReportCase("Fett in kg und Prozent", """
        Gewicht|82,4 kg
        Körperfett|15,2 kg|18,4 %
        Muskelmasse|63,8 kg|77,4 %
        Körperwasser|49,2 kg|59,7 %
        """, truth: whole(["body.muscleMass": "63,8 kg", "body.bodyWater": "59,7 %"])),
        ReportCase("Muskeln und Skelettmuskeln", """
        Gewicht|82,4 kg
        Skelettmuskelmasse|38,1 kg
        Muskelmasse|63,8 kg
        """, truth: ["body.weight": "82,4 kg", "body.muscleMass": "63,8 kg"]),
        ReportCase("Widerspruch", """
        Gewicht|82,4 kg
        Körperfett|48,1 %
        Fettmasse|15,2 kg
        Muskelmasse|63,8 kg
        """, truth: ["body.weight": "82,4 kg", "body.bodyFat": "48,1 %", "body.muscleMass": "63,8 kg"]),
        ReportCase("Fehlendes Komma", """
        Gewicht|824 kg
        Körperfett|184 %
        Knochenmasse|34 kg
        """, truth: whole(["body.boneMass": "3,4 kg"])),
        ReportCase("Lose Zahlen", """
        Gewicht Muskelmasse Körperfett
        0,6|1,2|7
        12|40|3,1 kg
        88|0,3 kg|2
        """, truth: [:]),
        ReportCase("Labor mit Vorwert und Datum", """
        Untersuchung|12.06.2026|15.03.2026|Einheit|Referenzbereich
        Ferritin|88|61|µg/l|30 - 400
        Hämoglobin|15,1|14,6|g/dl|13,5 - 17,5
        TSH|1,84|2,31|mU/l|0,40 - 4,00
        """, truth: ["lab.ferritin": "88 µg/l", "lab.hemoglobin": "15,1 g/dl", "lab.tsh": "1,84 mU/l"], hasTable: true),
        ReportCase("Labor, ältester Wert zuerst", """
        Untersuchung|Einheit|Referenz|15.03.2026|12.06.2026
        Ferritin|µg/l|30 - 400|61|88
        LDL-Cholesterin|mg/dl|< 116|141|102
        """, truth: ["lab.ferritin": "88 µg/l", "lab.ldl": "102 mg/dl"], hasTable: true),
        ReportCase("Labor englisch mit Flag und Previous", """
        Test|Result|Flag|Units|Reference Range|Previous
        Ferritin|21|L|ng/mL|30-400|44
        Hemoglobin|15.1||g/dL|13.5-17.5|14.8
        Glucose fasting|91||mg/dL|70-99|95
        """, columns: [0.06, 0.26, 0.38, 0.48, 0.62, 0.84], truth: ["lab.ferritin": "21 ng/ml", "lab.hemoglobin": "15,1 g/dl", "lab.glucose": "91 mg/dl"], hasTable: true),
        ReportCase("Labor in einer Zeile", """
        Analyse Einheit Normwerte
        GOT 23 U/l <35
        Gesamteiweiß + 8,6 g/dl 6,0-8,0
        Leukozyten 6,2 Tsd/µl 4,0-10,0
        Lymphozyten 1,9 Tsd/µl 1,0-4,0
        Lymphozyten% 31 % 20-44
        """, truth: ["lab.ast": "23 U/l", "lab.total-protein": "8,6 g/dl", "lab.leukocytes": "6,2 Tsd./µl", "lab.lymphocytes": "31 %"]),
        ReportCase("Labor stark verändert", """
        Untersuchung|Ergebnis|Einheit|Referenzbereich
        Ferritin|1840 +|µg/l|30 - 400
        CRP|212 +|mg/l|< 5,0
        TSH|0,01 -|mU/l|0,40 - 4,00
        """, truth: ["lab.ferritin": "1840 µg/l", "lab.crp": "212 mg/l", "lab.tsh": "0,01 mU/l"], hasTable: true),
    ]
}

@Suite struct BefundkorpusTests {
    /// Über alle Beispiele. Falsch und trotzdem ausgewählt darf nie etwas sein.
    @Test func zaehlung() {
        var sum = ReportCase.Score()
        for one in ReportCase.all {
            let score = one.score
            sum.right += score.right; sum.wrong += score.wrong; sum.missing += score.missing; sum.wrongAndChosen += score.wrongAndChosen
            print("KORPUS \(one.name): richtig \(score.right), falsch \(score.wrong), nicht übernommen \(score.missing), falsch ausgewählt \(score.wrongAndChosen)")
            for note in score.notes { print("KORPUS   \(note)") }
        }
        print("KORPUS SUMME aus \(ReportCase.all.count): richtig \(sum.right), falsch \(sum.wrong), nicht übernommen \(sum.missing), falsch ausgewählt \(sum.wrongAndChosen)")
        #expect(sum.wrongAndChosen == 0)
    }

    @Test(arguments: ReportCase.all) func aufbau(one: ReportCase) {
        let score = one.score
        #expect(score.wrong == 0 && score.missing == 0, "\(score.notes)")
    }
}
