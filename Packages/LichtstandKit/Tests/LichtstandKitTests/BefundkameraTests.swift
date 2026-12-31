import Foundation
import Testing
@testable import LichtstandKit

// Was die unabhängige Prüfung zur Kamera erfunden hat: gekippt, von der Seite, gedreht, dazu eingerückte Namen und Arztbriefe. Alle Zahlen sind erfunden.

@Suite struct BefundkameraTests {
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

    private static func slanted() -> [Case] {
        var all: [Case] = []
        let sets: [(String, [[String]], [String: String])] = [("gemischter Befund, 10 Zeilen", labs, labTruth), ("alles in mg/dl, 6 Zeilen", fats, truth(fats)), ("Waagenstreifen, 8 Zeilen", scale, scaleTruth), ("gemischter Befund, 16 Zeilen", labs + more.prefix(6), truth(labs + more.prefix(6)))]
        for (title, rows, truth) in sets {
            for pitch in [12.0, 18.0, -15.0] {
                for (step, x) in [(0.025, 0.5), (0.03, 0.5), (0.03, 0.6), (0.04, 0.6), (0.04, 0.7)] {
                    all.append(Case(name: "K1 \(title), Name und Wert, Kamera \(pitch) Grad gekippt, Abstand \(step), Wert bei \(x)", page: photo(pair(rows, step: step, x: x, height: 0.012, top: 0.3), pitch: pitch), truth: truth))
                }
            }
        }
        for pitch in [12.0, 18.0] {
            all.append(Case(name: "K2 wie K1 mit langer Anschrift und Fußzeile, \(pitch) Grad", page: photo(pair(labs, step: 0.03, x: 0.5, height: 0.012, top: 0.3) + [header(), footer(0, y: 1.35)], pitch: pitch), truth: labTruth))
            all.append(Case(name: "K3 vier Spalten, gerade gehalten und gekippt, \(pitch) Grad", page: photo(columns(labs, step: 0.025), pitch: pitch), truth: labTruth))
            all.append(Case(name: "K4 vier Spalten mit Anschrift und Fußzeile, \(pitch) Grad", page: photo(columns(labs, step: 0.025) + [header(), footer(0, y: 1.35)], pitch: pitch), truth: labTruth))
        }
        for (pitch, yaw, roll) in [(15.0, 0.0, 2.0), (15.0, 0.0, -2.0), (0.0, 12.0, 0.0), (0.0, -15.0, 0.0), (15.0, 10.0, 1.0)] {
            for step in [0.022, 0.03] {
                all.append(Case(name: "K5 vier Spalten, 16 Zeilen, gekippt \(pitch), Seite \(yaw), gedreht \(roll), Abstand \(step)", page: photo(columns(labs + more.prefix(6), step: step), pitch: pitch, yaw: yaw, roll: roll), truth: truth(labs + more.prefix(6))))
                all.append(Case(name: "K6 mg/dl, Name und Wert, gekippt \(pitch), Seite \(yaw), gedreht \(roll), Abstand \(step)", page: photo(pair(fats, step: step, x: 0.5, height: 0.012, top: 0.3), pitch: pitch, yaw: yaw, roll: roll), truth: truth(fats)))
            }
        }
        return all
    }

    /// Gerade Seiten, wie aus einem PDF oder Bildschirmfoto: jedes Stück genau waagrecht.
    private static func gaps() -> [Case] {
        var all: [Case] = []
        let long = labs + more.prefix(6), longTruth = truth(labs + more.prefix(6))
        for (rows, wanted) in [(labs, labTruth), (long, longTruth), (fats, truth(fats))] {
            let count = rows.count
            for (step, x) in [(0.022, 0.5), (0.025, 0.5), (0.025, 0.6), (0.03, 0.5), (0.04, 0.6)] {
                for by in [0.012, 0.02] {
                    let from: Double = 0.3 + (Double(count / 2) - 0.5) * step
                    all.append(Case(name: "I1 gerade, \(count) Zeilen, zweite Hälfte um \(by) eingerückt, Abstand \(step), Wert bei \(x)", page: page(shifted(pair(rows, step: step, x: x, height: 0.012, top: 0.3), by: by) { $0 > from }), truth: wanted))
                }
            }
            for step in [0.022, 0.03] {
                let from: Double = 0.3 + (Double(count / 2) - 0.5) * step
                all.append(Case(name: "I2 gerade, vier Spalten, \(count) Zeilen, zweite Hälfte um 0.015 eingerückt, Abstand \(step)", page: page(shifted(columns(rows, step: step), by: 0.015) { $0 > from }), truth: wanted))
                all.append(Case(name: "I3 gerade, vier Spalten, \(count) Zeilen, nichts eingerückt, Abstand \(step)", page: page(columns(rows, step: step)), truth: wanted))
            }
        }
        for step in [0.09, 0.12] {
            let app = pair(scale, step: step, x: 0.7, height: 0.034, top: 0.4)
            all.append(Case(name: "I4 Bildschirmfoto Waagen-Liste, Abstand \(step)", page: page(app), truth: scaleTruth))
            all.append(Case(name: "I5 Bildschirmfoto Waagen-Liste, ab der vierten Zeile um 0.04 eingerückt, Abstand \(step)", page: page(shifted(app, by: 0.04) { $0 > 0.4 + 2.5 * step }), truth: scaleTruth))
            let middle = app.map { $0.x < 0.1 ? ink($0.text, 0.28 - $0.width / 2, $0.y, height: $0.height, width: $0.width) : $0 }
            all.append(Case(name: "I6 Bildschirmfoto, Namen mittig, Abstand \(step)", page: page(middle), truth: scaleTruth))
        }
        let screen = Probe.tiles([("Gewicht", "0,7 kg", "71,3 kg"), ("Körperfett", "3,4 %", "22,4 %"), ("Muskelmasse", "0,3 kg", "34,2 kg"), ("Knochenmasse", "0,1 kg", "2,8 kg")], columns: 2, name: 12, change: 9, value: 22)
        all.append(of(Probe("I7 vier Kacheln in zwei Spalten", screen: screen, truth: Probe.more(["body.muscleMass": "34,2 kg", "body.boneMass": "2,8 kg"]))))
        return all
    }

    private static func means() -> [Case] {
        func letter(_ name: String, _ line: String) -> Case { of(Probe(name + " „\(line)“", "Sehr geehrte Kollegin,\n" + line + "\nMit freundlichen Grüßen", truth: [:])) }
        let list = ["TSH 1,84", "TSH: 1,84", "TSH = 1,84", "TSH basal 1,84", "TSH 1,84 (normal)", "CRP 12 erhöht", "CRP 12 (erhöht)", "CRP < 5", "CRP <5", "CRP 12, TSH 1,84", "GOT 23, GPT 31, GGT 44", "GOT 23 GPT 31", "Hb 14,2", "Hb 14,2 g/dl", "HbA1c 5,3", "HbA1c: 5,3 %", "Kreatinin 0,82, Harnstoff 31", "Labor: CRP 12", "Labor: TSH 1,84 mU/l", "LDL 108", "LDL 108, HDL 57, Triglyceride 112", "K 4,1", "Na 139", "Ferritin 64, Eisen 88", "GFR 88", "GOT/GPT 23/31", "TSH im Normbereich 1,84"]
        return list.map { letter("B1 Arztbrief", $0) }
    }

    @Test func kameraUndBrief() {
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
                print("KAMERA # \(one.name) | r \(right) | a \(picked) | f \(wrong) | n \(open.count) | FA \(bad)\(reading.isUnderstood ? "" : " | NICHT VERSTANDEN") | Neigung \(Double(Int(tilt * 1000)) / 1000)")
                // Gerade und nicht eingerückt: alles da und ausgewählt, nur bei „Glucose“ fragt die App nach.
                if ["I3", "I4", "I6", "I7"].contains(String(one.name.prefix(2))) { #expect(open.isEmpty && wrong == 0 && notes.allSatisfy { $0.contains("lab.glucose ") }, "\(one.name): fehlt \(open.keys.sorted()), \(notes)") }
                // Kein Laborwert aus dem Brief fehlt still.
                if part == "Brief" { #expect(!reading.findings.isEmpty || !reading.unknown.isEmpty, "\(one.name): fehlt still"); continue }
                for note in notes { print("KAMERA    \(note)") }
                for line in reading.unknown { print("KAMERA    - \(line.reason): „\(line.source)“") }
                if !open.isEmpty { print("KAMERA    fehlt \(open.map { "\($0.key) \($0.value)" }.sorted())") }
            }
            #expect(part == "Brief" || sum[4] == 0, "\(part): falsch und ausgewählt")
            print("KORPUS SUMME 7. \(part) aus \(list.count): r \(sum[0]), a \(sum[1]), f \(sum[2]), n \(sum[3]), FA \(sum[4])")
        }
    }
}
