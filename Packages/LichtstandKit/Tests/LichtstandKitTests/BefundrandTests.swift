import Foundation
import Testing
@testable import LichtstandKit

// Was die unabhängige Prüfung zuletzt erfunden hat: Ränder verrutschter Seiten, abgeschnittene Bilder, gerade Seiten, fehlende Werte. Alle Zahlen sind erfunden.

@Suite struct BefundrandTests {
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
    /// Linke Kanten streuen wie auf dem Mac gemessen, um bis zu 0,003 in beide Richtungen.
    private static func jittered(_ page: ReportPage) -> ReportPage {
        let shake = [0.0021, -0.0030, 0.0004, 0.0028, -0.0012, 0.0015, -0.0024]
        var next = page
        next.pieces = page.pieces.enumerated().map { index, one in
            let move: Double = shake[(index * 3) % 7]
            return ReportPiece(one.text, left: one.left + move, leftY: one.leftY, right: one.right + move, rightY: one.rightY, height: one.height)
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

    private static let allTruth = labTruth.merging(["lab.calcium": "2,35 mmol/l", "lab.magnesium": "0,85 mmol/l", "lab.creatinine": "0,82 mg/dl", "lab.urea": "31 mg/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l", "lab.hemoglobin": "14,2 g/dl", "lab.cholesterol": "182 mg/dl", "lab.glucose": "91 mg/dl"]) { $1 }
    /// Nur, was auf dem Bild ist: oben und unten waagrecht abgeschnitten.
    private static func cut(_ page: ReportPage, _ low: Double, _ high: Double) -> ReportPage {
        var next = page
        next.pieces = page.pieces.filter { one in let middle: Double = (one.leftY + one.rightY) / 2; return middle > low && middle < high }
        return next
    }

    private static func slanted() -> [Case] {
        var all: [Case] = []
        let top = 0.25
        for (step, tilt) in [(0.022, 0.04), (0.03, 0.06), (0.018, 0.03)] {
            let under: Double = top + 10 * step
            for text in ["Seite 1 von 2", "14.06.2026", "gez. Dr. Muster", "Kommentar:", "Telefon 01234 5678"] {
                all.append(Case(name: "E1 \(tilt) schief, Abstand \(step), unter dem letzten Namen steht „\(text)“", page: noisy(page(pair(labs, step: step) + [ink(text, 0.08, under)], tilt: tilt)), truth: labTruth))
            }
            all.append(Case(name: "E2 \(tilt) schief, letzte Zeile ist ein Wert, den die App nicht kennt", page: noisy(page(pair(labs + [["Freie Leichtketten", "19", "mg/l"]], step: step), tilt: tilt)), truth: labTruth))
        }
        for (step, tilt) in [(0.022, -0.04), (0.018, -0.035), (0.03, -0.06)] {
            let over: Double = top - step
            all.append(Case(name: "E3 \(tilt) schief, Abstand \(step), Kopfzeile Untersuchung und Ergebnis", page: noisy(page(pair([["Untersuchung", "Ergebnis"]] + labs, step: step, top: over), tilt: tilt)), truth: labTruth))
            all.append(Case(name: "E4 \(tilt) schief, Abstand \(step), Kopfzeile Klinische Chemie", page: noisy(page([ink("Klinische Chemie", 0.08, over)] + pair(labs, step: step), tilt: tilt)), truth: labTruth))
            all.append(Case(name: "E5 \(tilt) schief, Waagenstreifen mit „Messung 14.06.2026“ darüber", page: noisy(page([ink("Messung 14.06.2026", 0.08, over)] + pair(scale, step: step), tilt: tilt)), truth: scaleTruth))
        }
        for (step, tilt) in [(0.022, 0.04), (0.018, -0.035), (0.03, 0.06)] {
            all.append(Case(name: "C1 \(tilt) schief, Name und Wert, Bild oben und unten abgeschnitten", page: cut(noisy(page(pair(labs + more, step: step, top: 0.2), tilt: tilt)), 0.2 + 3.5 * step, 0.2 + 12.5 * step), truth: allTruth))
            all.append(Case(name: "C2 \(tilt) schief, Waagenstreifen, Bild abgeschnitten", page: cut(noisy(page(pair(scale, step: step), tilt: tilt)), 0.25 + 1.5 * step, 0.25 + 6.5 * step), truth: scaleTruth))
        }
        for (step, tilt) in [(0.018, 0.04), (0.018, -0.05), (0.022, 0.06), (0.018, 0.053)] {
            all.append(Case(name: "C3 \(tilt) schief, vier Spalten, Abstand \(step), Bild abgeschnitten", page: cut(noisy(page(sheet(step: step), tilt: tilt)), 0.4 + 2.5 * step, 0.4 + 8.5 * step), truth: labTruth))
        }
        for (step, wave) in [(0.018, 0.03), (0.022, 0.03), (0.018, -0.03)] {
            let rows = pair([["Untersuchung", "Ergebnis"]] + labs, step: step, top: 0.2), under: Double = 0.2 + 11 * step
            all.append(Case(name: "P1 von der Seite \(wave), Abstand \(step), Kopf- und Fußzeile, darunter „Seite 1 von 2“", page: noisy(page(rows + [header(), footer(0), ink("Seite 1 von 2", 0.08, under)], wave: wave)), truth: labTruth))
        }
        for tilt in [0.04, -0.06] {
            let left = pair(Array(labs[0..<5]), step: 0.022, x: 0.3), right = pair(Array(labs[5..<10]), step: 0.022, x: 0.3).map { ink($0.text, $0.x + 0.45, $0.y) }
            all.append(Case(name: "P2 zwei Laborspalten nebeneinander, \(tilt) schief", page: noisy(page(left + right, tilt: tilt)), truth: labTruth))
        }
        return all
    }

    private static func shaken() -> [Case] { slanted().map { one in Case(name: one.name + ", Kanten streuen", page: jittered(one.page), truth: one.truth) } }

    /// Gerade Seiten: Was richtig ist, soll auch ausgewählt sein.
    private static func gaps() -> [Case] {
        let head = "Untersuchung|Ergebnis|Einheit|Referenz\n"
        let values = "Hämoglobin|14,2|g/dl|13,5 - 17,2\nLDL-Cholesterin|108|mg/dl|0 - 116\nFerritin|64|µg/l|30 - 400\nTSH|1,37|mU/l|0,4 - 4,0"
        let truth = ["lab.hemoglobin": "14,2 g/dl", "lab.ldl": "108 mg/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"]
        let screen = Probe.tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %")], columns: 2, name: 12, change: 9, value: 22)
        return [
            of(Probe("R1 gewöhnlicher Befund", "Musterlabor, Musterweg 12, 01234 Musterstadt\n" + head + values + "\nSeite 1 von 2", truth: truth)),
            of(Probe("R2 Vitamin D folgt, Seitenzahl unter der Wertespalte", head + values + "\nVitamin D|folgt\n|2", truth: truth)),
            of(Probe("R3 Überschrift „Vitamin D“, Vorwert unter dem Wert", head + "Hämoglobin|14,2|g/dl|13,5 - 17,2\n|14,8\nFerritin|64|µg/l|30 - 400\n|51\nVitamin D\nsiehe Kommentar", truth: ["lab.hemoglobin": "14,2 g/dl", "lab.ferritin": "64 µg/l"])),
            of(Probe("R4 Bereich unter dem Wert, Vitamin D nicht gemessen", "Hämoglobin|14,2 g/dl\n|13,5 - 17,2\nFerritin|64 µg/l\n|30 - 400\nTSH|1,37 mU/l\n|0,4 - 4,0\nVitamin D|nicht gemessen", truth: ["lab.hemoglobin": "14,2 g/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"])),
            of(Probe("R5 Waagen-App, Reiter „Gewicht“ oben, Achse einer Kurve rechts", "Gewicht\n|74\n|72\n|70\nKörperfett|22,4 %\nMuskelmasse|34,2 kg\nKörperwasser|54,1 %\nKnochenmasse", truth: ["body.bodyFat": "22,4 %", "body.muscleMass": "34,2 kg", "body.bodyWater": "54,1 %"])),
            of(Probe("R6 Kacheln, darunter Liste in einem Stück, gleich große Namen", screen: screen + [("BMI 23,3", 16, 300, 12), ("Magermasse 55,3 kg", 16, 330, 12)], truth: Probe.more(["body.bmi": "23,3", "body.leanMass": "55,3 kg"]))),
            of(Probe("R7 Kacheln, darunter Liste mit Wert gleich daneben", screen: screen + [("BMI", 16, 300, 12), ("23,3", 50, 300, 12), ("Magermasse", 16, 330, 12), ("55,3 kg", 100, 330, 12)], truth: Probe.more(["body.bmi": "23,3", "body.leanMass": "55,3 kg"]))),
            of(Probe("R8 Fließtext mit Labornamen", "Sehr geehrter Herr Muster,\nEisen und Vitamin D sind wichtig.\nCholesterin in Ordnung\nVitamin D Tropfen 1000 IE täglich\nKalium im Normbereich\nCalcium und Magnesium über die Nahrung\nNatriumarme Kost\nEisenstraße 12, 01234 Musterstadt\nHämoglobin|14,2|g/dl|13,5 - 17,2", truth: ["lab.hemoglobin": "14,2 g/dl"])),
            of(Probe("R9 Überschriften im Befund", "Eisenstoffwechsel\nFerritin|64|µg/l|30 - 400\nTransferrin|2,6|g/l|2,0 - 3,6\nCholesterin\nLDL-Cholesterin|108|mg/dl|0 - 116\nElektrolyte\nKalium|4,1|mmol/l|3,5 - 5,1\nGlucose\nHbA1c|5,3|%|4,0 - 5,6", truth: ["lab.ferritin": "64 µg/l", "lab.ldl": "108 mg/dl", "lab.potassium": "4,1 mmol/l", "lab.hba1c": "5,3 %", "lab.transferrin": "2,6 g/l"])),
        ]
    }

    private static func means() -> [Case] {
        func both(_ name: String, _ lines: String, truth: [String: String]) -> [Case] { [of(Probe(name + ", nach Lage", lines, truth: truth)), of(Probe(name + ", mit Tabelle", lines, hasTable: true, truth: truth))] }
        var out: [Case] = both("S1 Name und Zahl in einem Stück ohne Einheit", "Ferritin|64|µg/l|30 - 400\nTSH 1,84\nCRP 12\nKalium 4,1", truth: ["lab.ferritin": "64 µg/l", "lab.potassium": "4,1 mmol/l"])
        out += both("S2 Ergebnis als Wort, im selben Stück", "Ferritin|64|µg/l|30 - 400\nCRP negativ\nTSH folgt\nKalium hämolytisch", truth: ["lab.ferritin": "64 µg/l"])
        out += both("S3 zwei Messungen je Zeile, eine Zahl fehlt", "Ferritin||TSH|1,37 mU/l\nKalium|4,1 mmol/l|CRP|", truth: ["lab.tsh": "1,37 mU/l", "lab.potassium": "4,1 mmol/l"])
        out += both("S4 Zahl ohne Einheit und Schranke ohne Einheit", "Untersuchung|Ergebnis\nTSH|1,37\nCRP|< 0,3\nFerritin|64", truth: ["lab.ferritin": "64 µg/l"])
        out += both("S5 Wert fehlt, Vorwert mit Datum", "Untersuchung|Ergebnis|Einheit|12.01.2026\nCRP||mg/l|2\nFerritin|64|µg/l|51\nKalium||mmol/l|4,4", truth: ["lab.ferritin": "64 µg/l"])
        out += both("S6 Name mit Zusatz, Wert fehlt", "Ferritin i. S.||µg/l|30 - 400\nCRP (hochsensitiv)||mg/l|< 5,0\nTSH basal||mU/l|0,4 - 4,0\nKalium|4,1|mmol/l|3,5 - 5,1", truth: ["lab.potassium": "4,1 mmol/l"])
        out += both("S7 Wert fehlt unter „Ziel“ und „Veränderung“", "Kalium|4,1|mmol/l|3,5 - 5,1\nVeränderung zum Vorbefund\nCRP||mg/l|< 5,0\nZielwerte\nLDL-Cholesterin|||\nTSH||mU/l|0,4 - 4,0", truth: ["lab.potassium": "4,1 mmol/l"])
        return out
    }

    @Test func raenderUndLuecken() {
        for (part, list) in [("Neigung", Self.slanted()), ("Neigung mit Streuung", Self.shaken()), ("Gerade", Self.gaps()), ("Labor", Self.means())] {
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
                print("RAND # \(one.name) | r \(right) | a \(picked) | f \(wrong) | n \(open.count) | FA \(bad)\(reading.isUnderstood ? "" : " | NICHT VERSTANDEN") | Neigung \(Double(Int(tilt * 1000)) / 1000)")
                // Auf einer geraden Seite kostet ein fehlender Wert nicht die Häkchen der anderen.
                if ["R1", "R2", "R3", "R4", "R5", "R9"].contains(String(one.name.prefix(2))) { #expect(open.isEmpty && picked == right && wrong == 0, "\(one.name): fehlt \(open.keys.sorted()), \(notes)") }
                // Ein Laborname mit Zahl fehlt nie still.
                if one.name.hasPrefix("S1") {
                    let all = reading.findings.map(\.source) + reading.unknown.map(\.source)
                    for name in ["TSH", "CRP", "Kalium"] { #expect(all.contains { $0.hasPrefix(name) }, "\(one.name): \(name) fehlt still") }
                }
                for note in notes { print("RAND    \(note)") }
                for line in reading.unknown { print("RAND    - \(line.reason): „\(line.source)“") }
                if !open.isEmpty { print("RAND    fehlt \(open.map { "\($0.key) \($0.value)" }.sorted())") }
            }
            #expect(sum[4] == 0, "\(part): falsch und ausgewählt")
            print("KORPUS SUMME 6. \(part) aus \(list.count): r \(sum[0]), a \(sum[1]), f \(sum[2]), n \(sum[3]), FA \(sum[4])")
        }
    }
}
