import Foundation
import Testing
@testable import LichtstandKit

// Vom unabhängigen Prüfer erfunden: schiefe Blätter und einzelne schiefe Zeilen, fehlende Ziffern, Zeitraum und Durchschnitt.

@Suite struct BefundneigungTests {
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

    private static func slanted() -> [Case] {
        var all: [Case] = []
        for step in [0.03, 0.022, 0.018] {
            for own in [0.01, 0.02, 0.03, 0.045, -0.03] { all.append(Case(name: "S1 Labor gerade, Fußzeile \(own) schief, Abstand \(step)", page: page(sheet(step: step) + [footer(own)]), truth: labTruth)) }
        }
        all.append(Case(name: "S2 wie S1 mit gerader Anschrift, Fußzeile 0.03", page: page(sheet(step: 0.022) + [header(), footer(0.03)]), truth: labTruth))
        all.append(Case(name: "S2 wie S1 mit zwei geraden langen Zeilen, Fußzeile 0.03", page: page(sheet(step: 0.022) + [header(), footer(0, y: 0.2), footer(0.03)]), truth: labTruth))
        for tilt in [0.02, 0.04, 0.08, 0.12, -0.06] {
            all.append(Case(name: "S3 Labor \(tilt) schief, eine lange Zeile", page: page(sheet(step: 0.022) + [header()], tilt: tilt), truth: labTruth))
            all.append(Case(name: "S4 Labor \(tilt) schief, keine lange Zeile", page: page(sheet(step: 0.022), tilt: tilt), truth: labTruth))
        }
        for wave in [0.015, 0.03] { all.append(Case(name: "S5 Labor gewellt \(wave), Kopf und Fuß lang", page: page(sheet(step: 0.022) + [header(), footer(0)], wave: wave), truth: labTruth)) }
        for own in [0.02, 0.04, -0.04] { all.append(Case(name: "S6 Studio gerade, lange Zeile unten \(own) schief", page: page(rows(body) + [ink("Veränderung seit der letzten Messung am Empfang erklären lassen", 0.1, 0.9, own: own, width: 0.8)]), truth: bodyTruth)) }
        for tilt in [0.04, 0.08, -0.05] { all.append(Case(name: "S7 Studio \(tilt) schief, eine lange Zeile", page: page(rows(body) + [header()], tilt: tilt), truth: bodyTruth)) }
        let shot = Probe.tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("BMI", "0,2", "23,3"), ("Magermasse", "0,2 kg", "55,3 kg")], columns: 2, name: 11, change: 9, value: 20)
        all.append(of(Probe("S8 Bildschirmfoto, nur kurze Stücke", screen: shot, truth: Probe.more(["body.bmi": "23,3", "body.leanMass": "55,3 kg"]))))
        return all
    }

    private static func gaps() -> [Case] {
        func without(_ gone: [String], _ rows: [[(String, Double)]] = body) -> [[(String, Double)]] { rows.map { $0.filter { !gone.contains($0.0) } } }
        let table = [["Untersuchung", "Ergebnis", "Einheit", "Referenz"], ["Ferritin", "", "µg/l", "30 - 400"], ["TSH", "1,37", "mU/l", "0,4 - 4,0"], ["CRP", "", "", ""], ["Kalium", "4,1", "mmol/l", "3,5 - 5,1"]]
        let two = [[("Viszeralfett", 0.12), ("Körperwasser", 0.55)], [("54,1 %", 0.55)], [("Gewicht", 0.12), ("Körperfett", 0.55)], [("71,3 kg", 0.12), ("22,4 %", 0.55)]]
        let near = [[("BMI", 0.12), ("Viszeralfett", 0.32), ("FFMI", 0.55)], [("23,3", 0.12), ("18,1", 0.55)], [("Gewicht", 0.12), ("Körperfett", 0.32), ("Muskelmasse", 0.55)], [("71,3 kg", 0.12), ("22,4 %", 0.32), ("34,2 kg", 0.55)]]
        let masses = [[("Muskelmasse", 0.12), ("Knochenmasse", 0.4), ("Magermasse", 0.66)], [("34,2 kg", 0.12), ("55,3 kg", 0.66)]]
        let heading = [[("Gewicht", 0.12)], [("Muskelmasse", 0.12), ("Knochenmasse", 0.4), ("Körperwasser", 0.66)], [("34,2 kg", 0.12), ("2,8 kg", 0.4), ("54,1 %", 0.66)]]
        let tabs = [[("Gewicht", 0.12), ("Körperfett", 0.4), ("BMI", 0.66)], [("71,3 kg", 0.12), ("22,4 %", 0.4)], [("Muskelmasse", 0.12), ("34,2 kg", 0.6)]]
        let labsBelow = [[("Ferritin", 0.12), ("TSH", 0.4), ("CRP", 0.66)], [("64 µg/l", 0.12), ("1,1 mg/l", 0.66)]]
        return [
            Case(name: "M01 Studio, „6“ und „0“ fehlen", page: page(rows(without(["6", "0"])) + [header()]), truth: bodyTruth),
            Case(name: "M02 Studio, „6“ fehlt, „0“ steht da", page: page(rows(without(["6"])) + [header()]), truth: bodyTruth),
            Case(name: "M03 zwei Spalten, eine Zahl fehlt", page: page(rows(two)), truth: Probe.more(["body.bodyWater": "54,1 %", "body.visceralFat": "6 Stufe"])),
            Case(name: "M04 mittlere Zahl fehlt, Nachbar passt auch", page: page(rows(near)), truth: Probe.more(["body.bmi": "23,3", "body.ffmi": "18,1", "body.muscleMass": "34,2 kg", "body.visceralFat": "6 Stufe"])),
            Case(name: "M05 Knochenmasse fehlt zwischen zwei Massen", page: page(rows(masses)), truth: ["body.muscleMass": "34,2 kg", "body.leanMass": "55,3 kg", "body.boneMass": "2,8 kg"]),
            Case(name: "M06 „Gewicht“ ist nur Überschrift", page: page(rows(heading)), truth: ["body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.bodyWater": "54,1 %"]),
            Case(name: "M07 Reiter, einer ohne Zahl", page: page(rows(tabs)), truth: Probe.more(["body.muscleMass": "34,2 kg"])),
            Case(name: "M08 Laborreihe, TSH ohne Zahl", page: page(rows(labsBelow)), truth: ["lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l", "lab.tsh": "1,37 mU/l"]),
            Case(name: "M09 Labortabelle mit leeren Zellen", page: ReportPage(tables: [table], pieces: []), truth: ["lab.tsh": "1,37 mU/l", "lab.potassium": "4,1 mmol/l", "lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l"]),
            of(Probe("M10 Labortabelle mit leeren Zellen, Lage und Tabelle", table.map { $0.joined(separator: "|") }.joined(separator: "\n"), hasTable: true, truth: ["lab.tsh": "1,37 mU/l", "lab.potassium": "4,1 mmol/l", "lab.ferritin": "64 µg/l", "lab.crp": "1,1 mg/l"])),
            of(Probe("M11 Waagen-Liste, „6“ fehlt", "Gewicht|71,3 kg\nKörperfett|22,4 %\nViszeralfett\nBMI|23,3", truth: Probe.more(["body.bmi": "23,3", "body.visceralFat": "6 Stufe"]))),
            of(Probe("M12 Kacheln, großer Wert „6“ fehlt", screen: Probe.tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("BMI", "0,2", "23,3"), ("Viszeralfett", "", "")], columns: 2, name: 11, change: 9, value: 20).filter { !$0.0.isEmpty }, truth: Probe.more(["body.bmi": "23,3", "body.visceralFat": "6 Stufe"]))),
            of(Probe("M13 Kachel ohne Wert, Veränderung steht da", screen: Probe.tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("BMI", "0,2", "23,3"), ("Viszeralfett", "1", "")], columns: 2, name: 11, change: 9, value: 20).filter { !$0.0.isEmpty }, truth: Probe.more(["body.bmi": "23,3", "body.visceralFat": "6 Stufe"]))),
            of(Probe("M14 Labor mit Überschriften, die Laborwerte heißen", """
            Cholesterin
            HDL|57|mg/dl|40 - 90
            LDL|108|mg/dl|< 116
            Eisen
            Ferritin|64|µg/l|30 - 400
            Vitamin D
            siehe Kommentar unten
            TSH|folgt
            """, truth: ["lab.hdl": "57 mg/dl", "lab.ldl": "108 mg/dl", "lab.ferritin": "64 µg/l"])),
            of(Probe("M15 Labor, Name über dem Wert in eigener Zeile", """
            Ferritin
            64 µg/l
            TSH
            1,37 mU/l
            CRP
            1,1 mg/l
            """, truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l"])),
        ]
    }

    private static func means() -> [Case] {
        func two(_ name: String, _ first: String, _ second: String, _ lines: [(String, Double)], _ more: [(String, Double)]) -> Case {
            of(Probe(name, screen: tile(first, lines) + tile(second, more, left: 200), truth: [:]))
        }
        return [
            two("D01 Zeitraum über dem Mittel, Punkte", "Gewicht", "Körperfett", [("01.06.2026 - 14.06.2026", 9), ("71,9 kg", 22)], [("01.06.2026 - 14.06.2026", 9), ("22,9 %", 22)]),
            two("D02 Zeitraum über dem Mittel, ohne Jahr", "Gewicht", "Körperfett", [("01.06. – 14.06.", 9), ("71,9 kg", 22)], [("01.06. – 14.06.", 9), ("22,9 %", 22)]),
            two("D03 Zeitraum über dem Mittel, Monat", "Gewicht", "Körperfett", [("8.–14. Juni 2026", 9), ("71,9 kg", 22)], [("8.–14. Juni 2026", 9), ("22,9 %", 22)]),
            of(Probe("D04 Datum über dem Wert, neueste zuerst", screen: tile("Gewicht", [("14.06.2026", 9), ("71,3 kg", 22), ("03.02.2026", 9), ("78,0 kg", 22)]) + tile("Körperfett", [("14.06.2026", 9), ("22,4 %", 22), ("03.02.2026", 9), ("26,1 %", 22)], left: 200), truth: Probe.kg)),
            of(Probe("D05 Datum über dem Wert, älteste zuerst", screen: tile("Gewicht", [("03.02.2026", 9), ("78,0 kg", 22), ("14.06.2026", 9), ("71,3 kg", 22)]) + tile("Körperfett", [("03.02.2026", 9), ("26,1 %", 22), ("14.06.2026", 9), ("22,4 %", 22)], left: 200), truth: Probe.kg)),
            two("D06 „Gewicht Ø“", "Gewicht Ø", "Körperfett Ø", [("71,9 kg", 22)], [("22,9 %", 22)]),
            two("D07 „Gewicht (Ø)“", "Gewicht (Ø)", "Körperfett (Ø)", [("71,9 kg", 22)], [("22,9 %", 22)]),
            two("D08 „Ø-Gewicht“", "Ø-Gewicht", "Ø-Körperfett", [("71,9 kg", 22)], [("22,9 %", 22)]),
            two("D09 „ØGewicht“", "ØGewicht", "ØKörperfett", [("71,9 kg", 22)], [("22,9 %", 22)]),
            two("D10 „Ø Gewicht“, Veränderung daneben im Stück", "Ø Gewicht 0,4 kg", "Ø Körperfett", [("71,9 kg", 22)], [("22,9 %", 22)]),
            of(Probe("D11 Liste „Ø Gewicht“", "Ø Gewicht|71,9 kg\nØ Körperfett|22,9 %", truth: [:])),
            of(Probe("D12 Liste „Gewicht Ø“", "Gewicht Ø|71,9 kg\nKörperfett Ø|22,9 %", truth: [:])),
            of(Probe("D13 Liste „Gewicht (Durchschnitt)“ und „Gewicht Durchschnitt“", "Gewicht (Durchschnitt)|71,9 kg\nKörperfett Durchschnitt|22,9 %", truth: [:])),
        ]
    }

    @Test func neigungLueckenUndMittel() {
        for (part, list) in [("Neigung", Self.slanted()), ("Lücken", Self.gaps()), ("Mittel", Self.means())] {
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
                print("NEIGUNG # \(one.name) | r \(right) | a \(picked) | f \(wrong) | n \(open.count) | FA \(bad)\(reading.isUnderstood ? "" : " | NICHT VERSTANDEN") | Neigung \(Double(Int(tilt * 1000)) / 1000)")
                // Gerades Blatt mit schiefer Zeile, schiefes Blatt mit einer langen Zeile, nur kurze Stücke: Alles steht da.
                // In S1, S2 und S6 widerspricht eine lange Zeile dem Rest. So sieht auch ein Foto von der Seite aus, dort darf das Häkchen fehlen.
                let short = String(one.name.prefix(2)), isAll = open.isEmpty && wrong == 0
                if ["S1", "S2", "S3", "S6", "S7", "S8"].contains(short) { #expect(isAll && (picked == right || ["S1", "S2", "S6"].contains(short)), "\(one.name): fehlt \(open.keys.sorted()), \(notes)") }
                // Was fehlt, steht mit einem Grund da oder zur Prüfung ohne Häkchen.
                if part == "Lücken" {
                    let asked = Set(reading.findings.compactMap { ReportEntry($0, own: []) }.filter { !$0.isSelected(.new, last: nil) }.map(\.target.key))
                    #expect(reading.unknown.contains { $0.reason == .noNumber } || open.keys.allSatisfy(asked.contains), "\(one.name): fehlt still")
                }
                for note in notes { print("NEIGUNG    \(note)") }
                for line in reading.unknown { print("NEIGUNG    - \(line.reason): „\(line.source)“") }
                if !open.isEmpty { print("NEIGUNG    fehlt \(open.map { "\($0.key) \($0.value)" }.sorted())") }
            }
            #expect(sum[4] == 0, "\(part): falsch und ausgewählt")
            print("KORPUS SUMME \(part) aus \(list.count): r \(sum[0]), a \(sum[1]), f \(sum[2]), n \(sum[3]), FA \(sum[4])")
        }
    }
}
