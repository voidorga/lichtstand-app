import Foundation
import Testing
@testable import LichtstandKit

// Was die unabhängige Prüfung zum Abschluss erfunden hat: gekippt und zugleich gedreht, Vorwert links, wenige Zeilen, gerade Seiten, Sätze. Alle Zahlen sind erfunden.

@Suite struct BefundabschlussTests {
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

    private static let allTruth = labTruth.merging(["lab.calcium": "2,35 mmol/l", "lab.magnesium": "0,85 mmol/l", "lab.creatinine": "0,82 mg/dl", "lab.urea": "31 mg/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l", "lab.hemoglobin": "14,2 g/dl", "lab.cholesterol": "182 mg/dl", "lab.glucose": "91 mg/dl"]) { $1 }
    /// Nur, was auf dem Bild ist: oben und unten waagrecht abgeschnitten.
    private static func cut(_ page: ReportPage, _ low: Double, _ high: Double) -> ReportPage {
        var next = page
        next.pieces = page.pieces.filter { one in let middle: Double = (one.leftY + one.rightY) / 2; return middle > low && middle < high }
        return next
    }

    /// Linke Kanten streuen um bis zu 0,003, wie auf dem Mac gemessen.
    private static func jittered(_ page: ReportPage) -> ReportPage {
        let shake = [0.0021, -0.0030, 0.0004, 0.0028, -0.0012, 0.0015, -0.0024]
        var next = page
        next.pieces = page.pieces.enumerated().map { index, one in
            let move: Double = shake[(index * 3) % 7]
            return ReportPiece(one.text, left: one.left + move, leftY: one.leftY, right: one.right + move, rightY: one.rightY, height: one.height)
        }
        return next
    }
    /// Ein Blatt (1 breit, 1,414 hoch) mit einer Lochkamera fotografiert, 1,9 Blattbreiten entfernt, also rund 40 cm.
    /// `pitch`: Die Kamera schaut schräg von unten oder oben auf das Blatt, `yaw`: von der Seite, `roll`: gedreht. Alles in Grad.
    private static func photo(_ all: [Ink], pitch: Double = 0, yaw: Double = 0, roll: Double = 0) -> ReportPage {
        let p: Double = pitch * .pi / 180, w: Double = yaw * .pi / 180, r: Double = roll * .pi / 180, distance = 1.9
        func spot(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
            let x0: Double = x - 0.5, y0: Double = y - 0.707
            let y1: Double = y0 * cos(p), z1: Double = y0 * sin(p)
            let x2: Double = x0 * cos(w) + z1 * sin(w), z2: Double = z1 * cos(w) - x0 * sin(w)
            let x3: Double = x2 * cos(r) - y1 * sin(r), y3: Double = x2 * sin(r) + y1 * cos(r)
            let scale: Double = 0.9 * distance / (distance + z2)
            return (x: x3 * scale + 0.5, y: y3 * scale + 0.67)
        }
        let pieces = all.map { one -> ReportPiece in
            let left = spot(one.x, one.y), right = spot(one.x + one.width, one.y), up = spot(one.x, one.y - one.height / 2), down = spot(one.x, one.y + one.height / 2)
            let middle: Double = (left.y + right.y) / 2, isShort: Bool = right.x - left.x < 0.27
            return ReportPiece(one.text, left: left.x, leftY: isShort ? middle : left.y, right: right.x, rightY: isShort ? middle : right.y, height: hypot(up.x - down.x, up.y - down.y))
        }
        return jittered(noisy(ReportPage(tables: [], pieces: pieces)))
    }
    private static let fats: [[String]] = [["Cholesterin", "182", "mg/dl", "0 - 200"], ["HDL-Cholesterin", "57", "mg/dl", "40 - 90"], ["LDL-Cholesterin", "108", "mg/dl", "0 - 116"], ["Triglyceride", "112", "mg/dl", "0 - 150"], ["Glucose", "91", "mg/dl", "70 - 99"], ["Harnstoff", "31", "mg/dl", "17 - 43"]]
    private static func columns(_ rows: [[String]], step: Double, top: Double = 0.3, height: Double = 0.012) -> [Ink] {
        rows.enumerated().flatMap { index, row -> [Ink] in let y: Double = top + Double(index) * step; return zip(row, [0.08, 0.42, 0.55, 0.72]).map { ink($0, $1, y, height: height) } }
    }
    private static func truth(_ rows: [[String]]) -> [String: String] {
        let wanted = Set(rows.filter { $0.count > 2 }.map { "\($0[1]) \($0[2])" })
        return allTruth.filter { wanted.contains($0.value) }
    }
    /// Einrücken: Ab dieser Zeile stehen die Namen etwas weiter rechts.
    private static func shifted(_ all: [Ink], by: Double, where test: (Double) -> Bool) -> [Ink] {
        all.map { $0.x < 0.1 && test($0.y) ? ink($0.text, $0.x + by, $0.y, height: $0.height, width: $0.width) : $0 }
    }

    private static let views: [(pitch: Double, yaw: Double, roll: Double)] = [(14, 0, 2), (14, 0, -2.5), (0, 12, 0), (0, -15, 0), (14, 10, 1), (12, -10, -2)]
    /// Fünf Spalten, der Vorwert steht links vom Ergebnis. `isRight`: Zahlen rechtsbündig.
    private static func wide(_ rows: [[String]], step: Double, head: [String], isRight: Bool = false, top: Double = 0.3) -> [Ink] {
        let places = [0.08, 0.36, 0.5, 0.62, 0.78], h = 0.012, all: [[String]] = [head] + rows
        return all.enumerated().flatMap { index, row -> [Ink] in
            let y: Double = top + Double(index - 1) * step
            return row.enumerated().map { place, text -> Ink in
                let width: Double = Double(text.count) * h * 0.62, isNumber: Bool = isRight && (place == 1 || place == 2) && index > 0
                return ink(text, isNumber ? places[place] + 0.06 - width : places[place], y, height: h)
            }
        }
    }
    private static let earlier = ["25", "29", "41", "177", "141", "104", "4,4", "52", "121", "131"]
    private static let withEarlier: [[String]] = zip(labs, earlier).map { row, old in [row[0], old, row[1], row[2], row[3]] }

    private static func slanted() -> [Case] {
        var all: [Case] = []
        for view in views {
            func shot(_ name: String, _ inks: [Ink], _ truth: [String: String]) { all.append(Case(name: "\(name), gekippt \(view.pitch), Seite \(view.yaw), gedreht \(view.roll)", page: photo(inks, pitch: view.pitch, yaw: view.yaw, roll: view.roll), truth: truth)) }
            for step in [0.022, 0.03] {
                let right = pair(labs, step: step, x: 0.5, height: 0.012, top: 0.3).map { $0.x > 0.4 ? ink($0.text, 0.62 - $0.width, $0.y, height: 0.012) : $0 }
                shot("A1 Werte rechtsbündig, Abstand \(step)", right, labTruth)
                shot("A2 Werte rechtsbündig, Abstand \(step), Anschrift und Fußzeile", right + [header(), footer(0, y: 1.35)], labTruth)
                shot("A3 vier Spalten, Abstand \(step), Anschrift und Fußzeile", columns(labs, step: step) + [header(), footer(0, y: 1.35)], labTruth)
                shot("A4 Vorwert links, Abstand \(step)", wide(withEarlier, step: step, head: ["Untersuchung", "Vorwert", "Ergebnis", "Einheit", "Referenz"]), labTruth)
                shot("A5 Vorwert links, rechtsbündig, Abstand \(step), Anschrift und Fußzeile", wide(withEarlier, step: step, head: ["Untersuchung", "12.01.2026", "Ergebnis", "Einheit", "Referenz"], isRight: true) + [header(), footer(0, y: 1.35)], labTruth)
            }
            for (count, step, x) in [(4, 0.022, 0.5), (4, 0.03, 0.6), (5, 0.022, 0.6), (5, 0.03, 0.5), (6, 0.022, 0.5), (6, 0.03, 0.6)] {
                let rows = Array(fats.prefix(count)), over: Double = 0.3 - step, under: Double = 0.3 + Double(count) * step
                let edge = [ink("Untersuchung", 0.08, over, height: 0.012), ink("Ergebnis", x, over, height: 0.012), ink("Seite 1 von 2", 0.08, under, height: 0.012)]
                shot("A6 \(count) Zeilen mg/dl mit Kopf und Seitenzahl, Abstand \(step), Wert bei \(x)", pair(rows, step: step, x: x, height: 0.012, top: 0.3) + edge, truth(rows))
                if count < 5 { shot("A7 \(count) Zeilen U/l mit Kopf und Seitenzahl, Abstand \(step), Wert bei \(x)", pair(Array(labs.prefix(count)), step: step, x: x, height: 0.012, top: 0.3) + edge, truth(Array(labs.prefix(count)))) }
                if count == 4 { shot("A8 \(count) Zeilen mg/dl, vier Spalten, Kopf und Seitenzahl, Abstand \(step)", columns(rows, step: step) + [ink("Untersuchung", 0.08, over, height: 0.012), ink("Ergebnis", 0.42, over, height: 0.012), ink("Seite 1 von 2", 0.08, under, height: 0.012)], truth(rows)) }
            }
        }
        return all
    }

    /// Gerade Seiten, nach Lage und mit erkannter Tabelle.
    private static func gaps() -> [Case] {
        func both(_ name: String, _ lines: String, truth: [String: String]) -> [Case] { [of(Probe(name + ", nach Lage", lines, truth: truth)), of(Probe(name + ", mit Tabelle", lines, hasTable: true, truth: truth))] }
        var all: [Case] = both("G1 gewöhnlicher Befund", "Untersuchung|Ergebnis|Einheit|Referenz\nHämoglobin|14,2|g/dl|13,5 - 17,2\nKalium|4,1|mmol/l|3,5 - 5,1\nKreatinin|0,82|mg/dl|0,70 - 1,20\nFerritin|64|µg/l|30 - 400\nTSH|1,37|mU/l|0,4 - 4,0\nCRP|1,1|mg/l|< 5,0", truth: ["lab.hemoglobin": "14,2 g/dl", "lab.potassium": "4,1 mmol/l", "lab.creatinine": "0,82 mg/dl", "lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l", "lab.crp": "1,1 mg/l"])
        all += both("G2 Blutbild mit absoluten Zahlen", "Leukozyten|6,2|/nl|4,0 - 10,0\nLymphozyten|1,9|/nl|1,0 - 4,0\nMonozyten|0,5|/nl|0,2 - 0,8\nNeutrophile|3,6|/nl|1,8 - 7,5\nHämoglobin|14,2|g/dl|13,5 - 17,2\nHämatokrit|43|%|40 - 50\nThrombozyten|245|/nl|150 - 400\nFerritin|64|µg/l|30 - 400", truth: ["lab.hemoglobin": "14,2 g/dl", "lab.hematocrit": "43 %", "lab.ferritin": "64 µg/l", "lab.leukocytes": "6,2 /nl", "lab.platelets": "245 /nl"])
        all += both("G3 Körperscan, Fett und Wasser in kg", "Gewicht|71,3 kg\nKörperfett|16,0 kg\nMuskelmasse|34,2 kg\nKörperwasser|38,6 kg\nKnochenmasse|2,8 kg\nBMI|23,3\nMagermasse|55,3 kg", truth: ["body.weight": "71,3 kg", "body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.bmi": "23,3", "body.leanMass": "55,3 kg"])
        all += both("G4 Elektrolyte in mval/l, Quotienten", "Natrium|139|mval/l|135 - 145\nKalium|4,1|mval/l|3,5 - 5,1\nHDL-Cholesterin|57|mg/dl|40 - 90\nLDL-Cholesterin|108|mg/dl|0 - 116\nLDL/HDL-Quotient|1,9||< 3,5\nGOT/GPT|0,74||\nTriglyceride|112|mg/dl|0 - 150", truth: ["lab.hdl": "57 mg/dl", "lab.ldl": "108 mg/dl", "lab.triglycerides": "112 mg/dl"])
        all += both("G5 Vorwert links vom Ergebnis", "Untersuchung|Vorwert|Ergebnis|Einheit\nFerritin|51|64|µg/l\nKalium|4,4|4,1|mmol/l\nCRP|2||mg/l\nTSH|1,92|1,37|mU/l", truth: ["lab.ferritin": "64 µg/l", "lab.potassium": "4,1 mmol/l", "lab.tsh": "1,37 mU/l"])
        all += both("G6 Datum links vom Ergebnis", "Untersuchung|12.01.2026|Ergebnis|Einheit\nFerritin|51|64|µg/l\nKalium|4,4|4,1|mmol/l\nCRP|2||mg/l\nTSH|1,92|1,37|mU/l", truth: ["lab.ferritin": "64 µg/l", "lab.potassium": "4,1 mmol/l", "lab.tsh": "1,37 mU/l"])
        all += both("G7 zwei Werte ohne Bezug, einer unmöglich gelesen", "Hämoglobin|142|g/dl|13,5 - 17,2\nKalium|41|mmol/l|3,5 - 5,1\nFerritin|64|µg/l|30 - 400\nTSH|1,37|mU/l|0,4 - 4,0", truth: ["lab.ferritin": "64 µg/l", "lab.tsh": "1,37 mU/l"])
        let kinds = [("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("Muskelmasse", "0,3 kg", "34,2 kg"), ("Knochenmasse", "0,1 kg", "2,8 kg"), ("BMI", "0,2", "23,3"), ("Körperwasser", "0,4 %", "54,1 %")]
        let kindTruth = Probe.more(["body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg", "body.bmi": "23,3", "body.bodyWater": "54,1 %"])
        for columns in [2, 3] { all.append(of(Probe("G8 sechs Kacheln in \(columns) Spalten", screen: Probe.tiles(kinds, columns: columns, name: 12, change: 9, value: 22), truth: kindTruth))) }
        all.append(of(Probe("G9 sechs Kacheln, mittig", screen: Probe.tiles(kinds, columns: 2, name: 12, change: 9, value: 22, centered: true), truth: kindTruth)))
        for step in [0.022, 0.03] {
            all.append(Case(name: "G10 gerade, Vorwert links, Abstand \(step)", page: page(wide(withEarlier, step: step, head: ["Untersuchung", "Vorwert", "Ergebnis", "Einheit", "Referenz"], isRight: true)), truth: labTruth))
            all.append(Case(name: "G11 gerade, vier Spalten, erste Hälfte um 0.03 eingerückt, Abstand \(step)", page: page(shifted(columns(labs, step: step), by: 0.03) { $0 < 0.3 + 4.5 * step }), truth: labTruth))
            all.append(Case(name: "G12 gerade, Name und Wert, jede dritte Zeile eingerückt, Abstand \(step)", page: page(shifted(pair(labs + more.prefix(6), step: step, x: 0.5, height: 0.012, top: 0.3), by: 0.02) { Int((($0 - 0.3) / step).rounded()) % 3 != 0 }), truth: truth(labs + more.prefix(6))))
        }
        return all
    }

    private static func means() -> [Case] {
        func letter(_ name: String, _ line: String) -> Case { of(Probe(name + " „\(line)“", "Sehr geehrte Kollegin,\n" + line + "\nMit freundlichen Grüßen", truth: [:])) }
        let labels = ["CRP 12, TSH 1,84", "GOT 23, GPT 31, GGT 44", "GOT 23 GPT 31", "Labor: CRP 12", "LDL 108, HDL 57, Triglyceride 112", "K 4,1", "Na 139", "GOT/GPT 23/31", "Hb 14,2", "TSH = 1,84", "Ferritin 64, Eisen 88", "CRP: 12; TSH: 1,84", "CRP 12 mg/l, TSH 1,84 mU/l, Kreatinin 0,82 mg/dl", "Hb 14,2 g/dl, Leukozyten 6,2 /nl, CRP <5 mg/l", "TSH (1,84)", "Ferritin (64 µg/l) und Eisen (88 µg/dl)", "Cholesterin gesamt 182, LDL 108", "Das CRP lag bei 12 mg/l", "CRP von 12 auf 5 gefallen", "Laborwerte vom 14.06.2026: CRP 12, Hb 14,2, Kreatinin 0,82", "Na 139, K 4,1, Krea 0,82", "Im Labor zeigte sich ein TSH von 1,84 bei Ferritin 64"]
        let noise = ["Eisen 100 mg morgens, Magnesium 300 mg abends", "Vitamin D 1000 IE täglich", "Kalium 2 x täglich", "Calcium 500 mg / Vitamin D3 400 IE", "Vitamin B12 500 µg alle 4 Wochen", "LDL Zielwert unter 70 mg/dl", "Ferritin Kontrolle in 3 Monaten", "Natrium 45 mg, Calcium 80 mg je Liter", "Kaliumarme Kost, 2 Liter trinken", "Eisen 2 Tabletten, Vitamin D 1 Kapsel", "Zimmer K 12, Haus Na 3", "GOT 12345 Musterstadt", "Tel. 01234 5678, Fax 01234 5679"]
        return labels.map { letter("B1 Labor", $0) } + noise.map { letter("B2 kein Labor", $0) }
    }

    @Test func abschluss() {
        for (part, list) in [("Foto", Self.slanted()), ("Gerade", Self.gaps()), ("Brief", Self.means())] {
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
                print("SCHLUSS # \(one.name) | r \(right) | a \(picked) | f \(wrong) | n \(open.count) | FA \(bad)\(reading.isUnderstood ? "" : " | NICHT VERSTANDEN") | Neigung \(Double(Int(tilt * 1000)) / 1000)")
                // Ein Körperscan darf Fett und Wasser in kg nennen, das kostet kein Häkchen.
                if one.name.hasPrefix("G1 ") || one.name.hasPrefix("G3") { #expect(open.isEmpty && picked == right && wrong == 0, "\(one.name): fehlt \(open.keys.sorted()), \(notes)") }
                if one.name.hasPrefix("B1") { #expect(!reading.findings.isEmpty || !reading.unknown.isEmpty, "\(one.name): fehlt still") }
                for note in notes { print("SCHLUSS    \(note)") }
                for line in reading.unknown { print("SCHLUSS    - \(line.reason): „\(line.source)“") }
                if !open.isEmpty { print("SCHLUSS    fehlt \(open.map { "\($0.key) \($0.value)" }.sorted())") }
            }
            // Bei den geraden Seiten und den Sätzen sind die Sollwerte nicht vollständig.
            #expect(part != "Foto" || sum[4] == 0, "\(part): falsch und ausgewählt")
            print("KORPUS SUMME 8. \(part) aus \(list.count): r \(sum[0]), a \(sum[1]), f \(sum[2]), n \(sum[3]), FA \(sum[4])")
        }
    }
}
