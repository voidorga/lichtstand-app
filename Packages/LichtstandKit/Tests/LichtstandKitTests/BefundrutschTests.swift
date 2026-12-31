import Foundation
import Testing
@testable import LichtstandKit

// Was die unabhängige Prüfung danach erfunden hat: verrutschte Seiten, Rauschen, Höhen, fehlende Werte. Alle Zahlen sind erfunden.

@Suite struct BefundrutschTests {
    private struct Case { let name: String, page: ReportPage, truth: [String: String] }
    /// Ein Stück Text: linke Kante, Höhe auf dem geraden Blatt, eigene Neigung zusätzlich zum Blatt.
    private struct Ink { let text: String, x: Double, y: Double, height: Double, own: Double, width: Double }

    private static func ink(_ text: String, _ x: Double, _ y: Double, height: Double = 0.014, own: Double = 0, width: Double? = nil) -> Ink {
        Ink(text: text, x: x, y: y, height: height, own: own, width: width ?? Double(text.count) * height * 0.62)
    }
    /// So wie gemessen: Unter `short` meldet iOS das Stück waagrecht durch seine Mitte.
    private static func page(_ all: [Ink], tilt: Double = 0, short: Double = 0.27, wave: Double = 0, tables: [[[String]]] = []) -> ReportPage {
        ReportPage(tables: tables, pieces: all.map { one in
            let angle: Double = tilt + wave * (one.y - 0.5) * 2
            let slope: Double = tan(angle + one.own)
            let left: Double = one.x * cos(tilt) - one.y * sin(tilt), top: Double = one.x * sin(angle) + one.y * cos(tilt)
            let right: Double = left + one.width * cos(tilt), low: Double = top + one.width * slope
            let middle: Double = (top + low) / 2, isShort: Bool = one.width < short
            return ReportPiece(one.text, left: left, leftY: isShort ? middle : top, right: right, rightY: isShort ? middle : low, height: one.height)
        })
    }

    private static let labs = [["GOT", "23", "U/l", "0 - 50"], ["GPT", "31", "U/l", "0 - 50"], ["GGT", "44", "U/l", "0 - 60"], ["LDH", "189", "U/l", "0 - 250"], ["Natrium", "139", "mmol/l", "135 - 145"], ["Chlorid", "102", "mmol/l", "98 - 107"], ["Kalium", "4,1", "mmol/l", "3,5 - 5,1"], ["HDL-Cholesterin", "57", "mg/dl", "40 - 90"], ["LDL-Cholesterin", "108", "mg/dl", "0 - 116"], ["Triglyceride", "112", "mg/dl", "0 - 150"]]
    private static let labTruth = ["lab.ast": "23 U/l", "lab.alt": "31 U/l", "lab.ggt": "44 U/l", "lab.ldh": "189 U/l", "lab.sodium": "139 mmol/l", "lab.chloride": "102 mmol/l", "lab.potassium": "4,1 mmol/l", "lab.hdl": "57 mg/dl", "lab.ldl": "108 mg/dl", "lab.triglycerides": "112 mg/dl"]
    private static func sheet(step: Double, height: Double = 0.014) -> [Ink] {
        labs.enumerated().flatMap { index, row -> [Ink] in
            let y: Double = 0.4 + Double(index) * step
            return zip(row, [0.08, 0.42, 0.55, 0.72]).map { ink($0, $1, y, height: height) }
        }
    }
    private static let foot = "Dieser Befund wurde maschinell erstellt und ist ohne Unterschrift gültig, bitte aufbewahren"
    private static let address = "Musterlabor, Musterweg 12, 01234 Musterstadt"
    private static func footer(_ own: Double, y: Double = 0.95) -> Ink { ink(foot, 0.07, y, own: own, width: 0.85) }
    private static func header(_ own: Double = 0) -> Ink { ink(address, 0.08, 0.1, own: own, width: 0.44) }

    /// Körperwerte: Namen in einer Reihe, Zahlen darunter, ohne Größenunterschied.
    private static func rows(_ all: [[(String, Double)]], step: Double = 0.045, height: Double = 0.026, top: Double = 0.3) -> [Ink] {
        all.enumerated().flatMap { index, row -> [Ink] in let y: Double = top + Double(index) * step; return row.map { ink($0.0, $0.1, y, height: height) } }
    }
    private static let body = [[("Gewicht", 0.12), ("Körperfett", 0.4), ("Muskelmasse", 0.6)], [("71,3 kg", 0.12), ("22,4 %", 0.4), ("34,2 kg", 0.6)], [("+0,6 kg", 0.12), ("-0,4 %", 0.4), ("+0,3 kg", 0.6)],
                               [("Knochenmasse", 0.12), ("Viszeralfett", 0.4), ("Körperwasser", 0.6)], [("2,8 kg", 0.12), ("6", 0.4), ("54,1 %", 0.6)], [("+0,1 kg", 0.12), ("0", 0.4), ("+0,2 %", 0.6)]]
    private static let bodyTruth = Probe.more(["body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.visceralFat": "6 Stufe", "body.bodyWater": "54,1 %"])

    private static func of(_ probe: Probe) -> Case { Case(name: probe.name, page: probe.page, truth: probe.truth) }
    private static func tile(_ name: String, _ lines: [(String, Double)], left: Double = 16, top: Double = 150) -> [(String, Double, Double, Double)] {
        var y: Double = top + 20, out: [(String, Double, Double, Double)] = [(name, left, top, 12)]
        for line in lines { out.append((line.0, left, y, line.1)); y += line.1 * 1.4 }
        return out
    }

    /// Mittelstücke tragen eine kleine falsche Neigung, wie auf dem Mac gemessen („Viszeralfett“: 0,0013 gegen die Neigung des Blatts).
    private static func noisy(_ page: ReportPage) -> ReportPage {
        let wobble = [0.0008, -0.0013, 0.0010, -0.0004, 0.0012, -0.0009]
        var next = page
        next.pieces = page.pieces.enumerated().map { index, one in
            guard one.right - one.left > 0.09, one.rightY == one.leftY else { return one }
            let half: Double = wobble[index % 6] / 2
            return ReportPiece(one.text, left: one.left, leftY: one.leftY - half, right: one.right, rightY: one.rightY + half, height: one.height)
        }
        return next
    }
    private static let more: [[String]] = [["Calcium", "2,35", "mmol/l", "2,20 - 2,65"], ["Magnesium", "0,85", "mmol/l", "0,70 - 1,05"], ["Kreatinin", "0,82", "mg/dl", "0,70 - 1,20"], ["Harnstoff", "31", "mg/dl", "17 - 43"], ["Ferritin", "64", "µg/l", "30 - 400"], ["TSH", "1,37", "mU/l", "0,4 - 4,0"], ["CRP", "1,1", "mg/l", "0 - 5,0"], ["Hämoglobin", "14,2", "g/dl", "13,5 - 17,2"], ["Cholesterin", "182", "mg/dl", "0 - 200"], ["Glucose", "91", "mg/dl", "70 - 99"]]
    /// Nur Name und Wert, der Wert weit rechts.
    private static func pair(_ rows: [[String]], step: Double, x: Double = 0.6, height: Double = 0.014, top: Double = 0.25) -> [Ink] {
        rows.enumerated().flatMap { index, row -> [Ink] in let y: Double = top + Double(index) * step; return [ink(row[0], 0.08, y, height: height), ink(row.count > 2 ? "\(row[1]) \(row[2])" : row[1], x, y, height: height)] }
    }
    private static let scale = [["Gewicht", "71,3 kg"], ["Magermasse", "55,3 kg"], ["Muskelmasse", "34,2 kg"], ["Knochenmasse", "2,8 kg"], ["Körperfett", "22,4 %"], ["Körperwasser", "54,1 %"], ["BMI", "23,3"], ["Viszeralfett", "5"]]
    private static let scaleTruth = Probe.more(["body.leanMass": "55,3 kg", "body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.bodyWater": "54,1 %", "body.bmi": "23,3", "body.visceralFat": "5 Stufe"])

    private static func slanted() -> [Case] {
        var all: [Case] = []
        for (step, tilt) in [(0.018, 0.02), (0.018, -0.035), (0.022, 0.04), (0.022, -0.035), (0.03, 0.06)] {
            all.append(Case(name: "T1 Labor Name und Wert, \(tilt) schief, Abstand \(step), nur kurze Stücke", page: page(pair(labs, step: step), tilt: tilt), truth: labTruth))
            all.append(Case(name: "T2 Waagenstreifen, \(tilt) schief, Abstand \(step), nur kurze Stücke", page: page(pair(scale, step: step), tilt: tilt), truth: scaleTruth))
        }
        all.append(Case(name: "T3 drei Laborzeilen, 0.02 schief", page: page(pair(Array(labs[0..<3]), step: 0.018), tilt: 0.02), truth: labTruth.filter { ["lab.ast", "lab.alt", "lab.ggt"].contains($0.key) }))
        for (step, tilt) in [(0.018, 0.03), (0.018, 0.04), (0.018, -0.05), (0.022, 0.04), (0.022, 0.06), (0.022, 0.18)] {
            all.append(Case(name: "T4 Labor vier Spalten, \(tilt) schief, Abstand \(step), genau waagrecht gemeldet", page: page(sheet(step: step), tilt: tilt), truth: labTruth))
            all.append(Case(name: "T5 wie T4, Mittelstücke mit gemessenem Rauschen", page: noisy(page(sheet(step: step), tilt: tilt)), truth: labTruth))
        }
        for (step, tilt) in [(0.022, 0.04), (0.03, 0.05)] { all.append(Case(name: "T6 Waagenstreifen \(tilt) schief, Abstand \(step), mit Rauschen", page: noisy(page(pair(scale, step: step), tilt: tilt)), truth: scaleTruth)) }
        for tilt in [0.03, 0.053, -0.04, 0.1] { all.append(Case(name: "T7 Labor \(tilt) schief, eine lange Zeile, mit Rauschen", page: noisy(page(sheet(step: 0.018) + [header()], tilt: tilt)), truth: labTruth)) }
        all.append(Case(name: "T8 zwanzig Zeilen Name und Wert, 0.053 schief, eine lange Zeile", page: page(pair(labs + more, step: 0.018, x: 0.42) + [header()], tilt: 0.053), truth: labTruth.merging(["lab.calcium": "2,35 mmol/l", "lab.creatinine": "0,82 mg/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l", "lab.hemoglobin": "14,2 g/dl", "lab.cholesterol": "182 mg/dl", "lab.magnesium": "0,85 mmol/l", "lab.urea": "31 mg/dl", "lab.glucose": "91 mg/dl"]) { $1 }))
        for (step, wave) in [(0.018, 0.015), (0.018, 0.03), (0.022, 0.03), (0.022, 0.045)] {
            all.append(Case(name: "T9 schräg von der Seite: oben -\(wave), unten +\(wave), Name und Wert, Abstand \(step)", page: page(pair(labs, step: step, top: 0.2) + [header(), footer(0)], wave: wave), truth: labTruth))
            all.append(Case(name: "T10 wie T9, vier Spalten", page: page(sheet(step: step) + [header(), footer(0)], wave: wave), truth: labTruth))
        }
        // Gerade Bildschirmfotos: Hier darf nichts als schief gelten.
        let left = [("Gewicht", 0.08, 0.2), ("71,3 kg", 0.3, 0.2), ("Körperfett", 0.08, 0.26), ("22,4 %", 0.3, 0.26), ("BMI", 0.08, 0.32), ("23,3", 0.3, 0.32)]
        let right = [("Magermasse", 0.55, 0.225), ("55,3 kg", 0.8, 0.225), ("Muskelmasse", 0.55, 0.285), ("34,2 kg", 0.8, 0.285), ("Körperwasser", 0.55, 0.345), ("54,1 %", 0.8, 0.345)]
        let truth = Probe.more(["body.bmi": "23,3", "body.leanMass": "55,3 kg", "body.muscleMass": "34,2 kg", "body.bodyWater": "54,1 %"])
        all.append(Case(name: "G1 gerade, zwei Listen nebeneinander, versetzt", page: page((left + right).map { ink($0.0, $0.1, $0.2, height: 0.026) }), truth: truth))
        var stairs: [Ink] = []
        for (row, all) in body.enumerated() {
            for (column, one) in all.enumerated() { let down: Double = Double(row) * 0.045, side: Double = Double(column) * 0.018; stairs.append(ink(one.0, one.1, 0.3 + down + side, height: 0.026)) }
        }
        all.append(Case(name: "G2 gerade, drei Spalten treppenartig versetzt", page: page(stairs), truth: bodyTruth))
        all.append(Case(name: "G3 gerade, Waagen-Liste", page: page(pair(scale, step: 0.05, height: 0.03)), truth: scaleTruth))
        return all
    }

    private static func gaps() -> [Case] {
        func odd(_ last: [(String, String, String)], shift: Double = 0) -> [(String, Double, Double, Double)] {
            let all = [("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("BMI", "0,2", "23,3"), ("Magermasse", "0,2 kg", "55,3 kg")] + last
            var out: [(String, Double, Double, Double)] = []
            for one in Probe.tiles(all, columns: 2, name: 11, change: 9, value: 20) where !one.0.isEmpty { let down: Double = one.1 > 200 ? shift : 0; out.append((one.0, one.1, one.2 + down, one.3)) }
            return out
        }
        let known = Probe.more(["body.bmi": "23,3", "body.leanMass": "55,3 kg"])
        func heights(_ all: [[(String, Double, Double)]]) -> [Ink] { all.enumerated().flatMap { index, row -> [Ink] in let y: Double = 0.3 + Double(index) * 0.045; return row.map { ink($0.0, $0.1, y, height: $0.2) } } }
        return [
            of(Probe("N1 letzte Kachel allein in der Reihe, großer Wert fehlt", screen: odd([("Viszeralfett", "1", "")]), truth: known)),
            of(Probe("N2 rechte Spalte 14 tiefer, großer Wert fehlt", screen: odd([("Muskelmasse", "0,9 kg", "34,2 kg"), ("Viszeralfett", "1", "")], shift: 14), truth: known.merging(["body.muscleMass": "34,2 kg"]) { $1 })),
            of(Probe("N3 „Viszeralfett 1“ in einem Stück, allein in der Reihe", screen: odd([("Viszeralfett 1", "", "")]), truth: known)),
            of(Probe("N4 Körperwasser mit Veränderung 26,1 %, allein, Wert fehlt", screen: odd([("Körperwasser", "26,1 %", "")]), truth: known)),
            of(Probe("N5 Viszeralfett ohne jede Zahl, allein in der Reihe", screen: odd([("Viszeralfett", "", "")]), truth: known)),
            Case(name: "H1 Höhen streuen um ein Viertel", page: page(heights([[("Gewicht", 0.12, 0.024), ("Körperfett", 0.4, 0.033), ("BMI", 0.66, 0.021)], [("71,3kg", 0.12, 0.022), ("22,4%", 0.4, 0.026), ("23,3", 0.66, 0.027)], [("Muskelmasse", 0.12, 0.031), ("Knochenmasse", 0.4, 0.024), ("Körperwasser", 0.66, 0.026)], [("34,2kg", 0.12, 0.024), ("2,8kg", 0.4, 0.025), ("54,1%", 0.66, 0.022)]])), truth: Probe.more(["body.bmi": "23,3", "body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.bodyWater": "54,1 %"])),
            Case(name: "H2 niedriger Name BMI, darunter Achsenzahl, Wert fehlt", page: page(heights([[("Gewicht", 0.12, 0.028), ("Körperfett", 0.4, 0.028), ("BMI", 0.66, 0.020)], [("71,3 kg", 0.12, 0.028), ("22,4 %", 0.4, 0.028), ("20", 0.66, 0.016)]])), truth: Probe.kg),
            Case(name: "H3 Achsenzahlen unter allen Namen", page: page(heights([[("Gewicht", 0.12, 0.026), ("Körperfett", 0.4, 0.026), ("BMI", 0.66, 0.026)], [("60", 0.12, 0.015), ("20", 0.4, 0.015), ("25", 0.66, 0.015)], [("71,3 kg", 0.12, 0.026), ("22,4 %", 0.4, 0.026), ("23,3", 0.66, 0.026)]])), truth: Probe.more(["body.bmi": "23,3"])),
            Case(name: "H4 Veränderung ohne Vorzeichen zwischen Name und Wert", page: page(heights([[("Gewicht", 0.12, 0.026), ("Körperfett", 0.4, 0.026), ("Viszeralfett", 0.66, 0.026)], [("0,7 kg", 0.12, 0.020), ("3,4 %", 0.4, 0.020), ("1", 0.66, 0.020)], [("71,3 kg", 0.12, 0.026), ("22,4 %", 0.4, 0.026), ("5", 0.66, 0.026)]])), truth: Probe.more(["body.visceralFat": "5 Stufe"])),
        ]
    }

    private static func means() -> [Case] {
        func both(_ name: String, _ lines: String, truth: [String: String]) -> [Case] { [of(Probe(name + ", nach Lage", lines, truth: truth)), of(Probe(name + ", mit Tabelle", lines, hasTable: true, truth: truth))] }
        var out: [Case] = both("L1 CRP fehlt, Schranke unter Referenz", """
        Analyse|Ergebnis|Einheit|Referenz
        Ferritin|64|µg/l|30 - 400
        CRP||mg/l|< 5,0
        LDL-Cholesterin||mg/dl|< 116
        TSH|1,37|mU/l|0,4 - 4,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"])
        out += both("L2 CRP fehlt, ohne Kopfzeile", """
        Ferritin|64|µg/l|30 - 400
        CRP||mg/l|< 5,0
        HbA1c||%|< 5,7
        TSH|1,37|mU/l|0,4 - 4,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"])
        out += both("L3 Ferritin fehlt, darüber „Zielwerte nach Leitlinie“", """
        LDL-Cholesterin|108|mg/dl|< 116
        Zielwerte nach Leitlinie
        Ferritin||µg/l|30 - 400
        TSH|1,37|mU/l|0,4 - 4,0
        """, truth: ["lab.ldl": "108 mg/dl", "lab.tsh": "1,37 mU/l"])
        out += both("L4 Ergebnis fehlt, Vorwert steht da", """
        Analyse|Ergebnis|Einheit|Referenz|Vorwert
        Ferritin|64|µg/l|30 - 400|51
        CRP||mg/l|< 5,0|2
        Kalium||mmol/l|3,5 - 5,1|4,4
        TSH|1,37|mU/l|0,4 - 4,0|1,92
        """, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"])
        out += both("L5 Ergebnis und Einheit fehlen", """
        Analyse|Ergebnis|Einheit|Referenz
        Ferritin|||30 - 400
        CRP|||< 5,0
        TSH|1,37|mU/l|0,4 - 4,0
        """, truth: ["lab.tsh": "1,37 mU/l"])
        out += both("L6 alles ohne Leerzeichen", """
        Ferritin|64µg/l|30-400
        CRP|1,1mg/l|<5,0
        Hämatokrit|43%|40-50
        TSH|1,37mU/l|0,4-4,0
        """, truth: ["lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l", "lab.tsh": "1,37 mU/l", "lab.hematocrit": "43 %"])
        out += [
            of(Probe("L7 Datum mit Uhrzeit über dem Wert", screen: tile("Gewicht", [("14.06.2026 08:12", 9), ("71,3 kg", 22)]) + tile("Körperfett", [("2026-06-14", 9), ("22,4%", 22)], left: 200), truth: Probe.kg)),
            of(Probe("L8 „Ø“ neben echtem Wert", screen: tile("Gewicht", [("71,3 kg", 22), ("Ø 71,9 kg", 9)]) + tile("Körperfett", [("22,4 %", 22), ("Ø 22,9 %", 9)], left: 200), truth: Probe.kg)),
        ]
        return out
    }

    @Test func verrutschtUndLuecken() {
        for (part, list) in [("Neigung", Self.slanted()), ("Lücken", Self.gaps()), ("Labor", Self.means())] {
            var sum = [0, 0, 0, 0, 0]
            for one in list {
                let reading = ReportReader(today: DayKey(year: 2026, month: 6, day: 17)).read([one.page])
                var open = one.truth, right = 0, picked = 0, wrong = 0, bad = 0, notes: [String] = []
                for finding in reading.findings {
                    guard let entry = ReportEntry(finding, own: []) else { continue }
                    let unit = switch entry.draft { case .lab(let draft): draft.unit; case .body(let draft): draft.unit }
                    let shown = unit.isEmpty ? finding.text : "\(finding.text) \(unit)", isChosen = entry.isSelected(.new, last: nil)
                    guard reading.isUnderstood else { continue }
                    if let hit = finding.choices.map(\.key).first(where: { open[$0] == shown }) { open[hit] = nil; right += 1; if isChosen { picked += 1 } else { notes.append("[ ] \(finding.target.key) \(shown) \(finding.doubts)") } }
                    else { wrong += 1; if isChosen { bad += 1 }; notes.append("\(isChosen ? "[X] FALSCH AUSGEWÄHLT" : "[ ] falsch") \(finding.target.key) \(shown) \(finding.doubts) aus „\(finding.source)“") }
                }
                for (place, value) in [right, picked, wrong, open.count, bad].enumerated() { sum[place] += value }
                let tilt = ReportRow.tilt(one.page.pieces)
                print("RUTSCH # \(one.name) | r \(right) | a \(picked) | f \(wrong) | n \(open.count) | FA \(bad)\(reading.isUnderstood ? "" : " | NICHT VERSTANDEN") | Neigung \(Double(Int(tilt * 1000)) / 1000)")
                // Mit einer langen Zeile oder auf einem geraden Bild steht alles richtig da. In T8 fragt die App bei „Glucose“ nach, ob es nüchtern war.
                let certain = one.name.hasPrefix("T8") ? right - 1 : right
                if ["T7", "T8", "G1", "G3", "H1"].contains(String(one.name.prefix(2))) { #expect(open.isEmpty && picked == certain && wrong == 0, "\(one.name): fehlt \(open.keys.sorted()), \(notes)") }
                // Laborwerte fehlen nie still.
                if part == "Labor" {
                    let all = reading.findings.map(\.source) + reading.unknown.map(\.source)
                    for name in ["Ferritin", "CRP", "Kalium", "LDL-Cholesterin", "HbA1c", "TSH"] where one.page.pieces.contains(where: { $0.text == name }) || one.page.tables.joined().contains(where: { $0.first == name }) { #expect(all.contains { $0.hasPrefix(name) }, "\(one.name): \(name) fehlt still") }
                }
                for note in notes { print("RUTSCH    \(note)") }
                for line in reading.unknown { print("RUTSCH    - \(line.reason): „\(line.source)“") }
                if !open.isEmpty { print("RUTSCH    fehlt \(open.map { "\($0.key) \($0.value)" }.sorted())") }
            }
            #expect(sum[4] == 0, "\(part): falsch und ausgewählt")
            print("KORPUS SUMME 5. \(part) aus \(list.count): r \(sum[0]), a \(sum[1]), f \(sum[2]), n \(sum[3]), FA \(sum[4])")
        }
    }
}
