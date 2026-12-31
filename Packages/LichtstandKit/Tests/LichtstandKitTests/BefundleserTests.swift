import Foundation
import Testing
@testable import LichtstandKit

private let today = DayKey(year: 2026, month: 6, day: 17)
private let ferritin = ReportTarget.lab("ferritin")
private let head = ["Untersuchung", "Ergebnis", "Einheit", "Referenzbereich"]

private func read(_ pages: [ReportPage], own: [LabMarker] = []) -> ReportReading { ReportReader(own: own, today: today).read(pages) }
private func table(_ rows: [[String]], own: [LabMarker] = []) -> ReportReading { read([ReportPage(tables: [rows])], own: own) }

private func chosen(_ reading: ReportReading) -> [ReportTarget] { reading.findings.compactMap { ReportEntry($0, own: []) }.filter { $0.isSelected(.new, last: nil) }.map(\.target) }
/// Eine Seite ohne erkannte Tabelle: Stücke spaltenweise, das Blatt um `angle` gedreht. Werte in Seitenbreiten.
private func page(_ rows: [[String]], angle: Double = 0, columns: [Double] = [0.1, 0.4, 0.56, 0.7]) -> ReportPage {
    var pieces: [ReportPiece] = []
    let cosine = cos(angle), sine = sin(angle)
    for column in columns.indices {
        for (index, row) in rows.enumerated() where row.indices.contains(column) && !row[column].isEmpty {
            let x = columns[column], y = 0.2 + Double(index) * 0.035, end = x + Double(row[column].count) * 0.011
            pieces.append(ReportPiece(row[column], left: x * cosine - y * sine, leftY: x * sine + y * cosine, right: end * cosine - y * sine, rightY: end * sine + y * cosine, height: 0.016))
        }
    }
    return ReportPage(pieces: pieces)
}

private extension ReportReading {
    func only(_ target: ReportTarget) -> ReportFinding? { let all = findings.filter { $0.target == target }; return all.count == 1 ? all[0] : nil }
}

/// Aus erkanntem Text werden Werte. Alle Berichte sind erfunden.
@Suite struct BefundleserTests {
    private let rows = [head, ["Leukozyten", "6,2", "Tsd/µl", "4,0 - 10,0"], ["Ferritin", "88 +", "µg/l", "30 - 400"], ["CRP", "<0,6", "mg/l", "< 5,0"], ["TSH", "1,84", "mU/l", "0,40 - 4,00"]]

    private func seeRows(_ reading: ReportReading) {
        #expect(reading.findings.count == 4 && reading.unknown.isEmpty)
        let iron = reading.only(ferritin)
        #expect(iron?.text == "88" && iron?.low == "30" && iron?.high == "400" && iron?.doubts == [])
        #expect(iron?.source == "Ferritin 88 + µg/l 30 - 400" && iron?.range == "30 bis 400")
        let crp = reading.only(.lab("crp"))
        #expect(crp?.text == "<0,6" && crp?.low == "" && crp?.high == "5,0" && crp?.doubts == [])
        #expect(reading.only(.lab("leukocytes"))?.text == "6,2" && reading.only(.lab("tsh"))?.text == "1,84")
        #expect(reading.findings.allSatisfy { $0.doubts.isEmpty })
    }

    @Test func tabelle() { seeRows(table(rows)) }

    /// Ohne Linien kommt jede Spalte für sich, und das Blatt liegt schief.
    @Test(arguments: [0, 0.03, -0.04, 0.08]) func ohneTabelleUndSchief(angle: Double) { seeRows(read([page(rows, angle: angle)])) }

    /// Eine erkannte Tabelle und ihre Zeilen ergeben nichts doppelt, und was der Tabelle fehlt, kommt aus den Zeilen.
    @Test func tabelleUndZeilen() {
        var both = page(rows)
        both.tables = [Array(rows.dropLast())]
        seeRows(read([both]))
    }

    /// Verschmilzt die Texterkennung zwei Reihen, zählt die Lage.
    @Test func verschmolzeneReihe() {
        var both = page(rows)
        both.tables = [[["Ferritin\nCRP", "88\n<0,6", "µg/l\nmg/l", "30 - 400\n< 5,0"]]]
        seeRows(read([both]))
    }

    @Test(arguments: ["µg/l", "ug/l", "нg/l", "μg/l", "ng/ml", "µg/L", "ug/I", "µg / l"]) func einheiten(unit: String) {
        let found = table([["Ferritin", "88", unit, "30 - 400"]]).only(ferritin)
        #expect(found?.text == "88" && found?.doubts == [], "\(unit)")
        let entry = found.flatMap { ReportEntry($0, own: []) }
        #expect(entry?.isBlocked(last: nil) == false)
    }

    @Test func ohneEinheit() {
        #expect(table([["Ferritin", "88", "", "30 - 400"]]).only(ferritin)?.doubts == [.noUnit])
        // Kürzel ohne Einheit sind eher Wörter aus der Anschrift.
        #expect(table([["CK", "12"]]).findings.isEmpty)
    }

    /// Der Bereich ist nie der Wert.
    @Test func nurDerBereich() {
        #expect(table([["Ferritin", "", "µg/l", "30 - 400"]]).findings.isEmpty)
        #expect(table([["Ferritin", "µg/l", "30-400"]]).findings.isEmpty)
        #expect(table([["CRP", "", "mg/l", "< 5,0"]]).findings.isEmpty)
        #expect(table([["Ferritin", "folgt", "µg/l", "30 bis 400"]]).findings.isEmpty)
    }

    /// Steht der Vorwert daneben, entscheidet die Kopfzeile. Fehlt sie, ist es unsicher.
    @Test func vorwert() {
        let line = ["Ferritin", "88", "µg/l", "30 - 400", "74"]
        let clear = table([head + ["Vorwert"], line]).only(ferritin)
        #expect(clear?.text == "88" && clear?.doubts == [])
        #expect(table([line]).only(ferritin)?.doubts == [.severalNumbers])
    }

    // MARK: Komma

    @Test func kommaFehlt() {
        let fat = table([["Körperfettanteil", "185", "%", "10 - 20"]]).only(.body(.bodyFat))
        #expect(fat?.text == "185" && fat?.doubts == [.comma("18,5")])
        // Möglich, aber zehnmal zu hoch für den gedruckten Bereich.
        #expect(table([["Hämoglobin", "151", "g/l", "135 - 175"]]).only(.lab("hemoglobin"))?.doubts == [])
        #expect(table([["Ferritin", "962", "µg/l", "30 - 400"]]).only(ferritin)?.doubts == [.comma("96,2")])
        #expect(table([["TSH", "184", "mU/l", "0,40 - 4,00"]]).only(.lab("tsh"))?.doubts == [.comma("1,84")])
        // Auch knapp darüber: Einmal zu oft nachsehen ist besser als ein zehnfach falscher Wert.
        #expect(table([["Ferritin", "420", "µg/l", "30 - 400"]]).only(ferritin)?.doubts == [.comma("42,0")])
        // Das Labor selbst hat den Wert als erhöht markiert.
        #expect(table([["Ferritin", "962 +", "µg/l", "30 - 400"]]).only(ferritin)?.doubts == [])
    }

    /// Was so nicht sicher ist, ist nicht ausgewählt. Mit dem Vorschlag schon.
    @Test func kommaAufDerPruefseite() throws {
        let fat = try #require(table([["Körperfettanteil", "185", "%"]]).only(.body(.bodyFat)))
        var entry = try #require(ReportEntry(fat, own: []))
        #expect(entry.suggestion == "18,5" && entry.isBlocked(last: nil) && !entry.isSelected(.new, last: nil))
        entry.choice = true
        #expect(!entry.isSelected(.new, last: nil))
        entry.take("18,5")
        #expect(entry.isSelected(.new, last: nil) && entry.suggestion == nil && entry.doubts.isEmpty)
        let result = entry.result(document: UUID(), date: today.start(), last: nil)
        #expect(result.body?.value == 18.5 && result.lab == nil)
    }

    // MARK: Zuordnung

    @Test func koerperscan() {
        let scan = table([["Gewicht", "82,4", "kg"], ["Muskelmasse", "38,9", "kg"], ["Körperfett", "15,2", "kg"], ["Körperwasser", "48,1", "l"], ["Blutdruck", "128/82", "mmHg"]])
        #expect(scan.only(.body(.weight))?.text == "82,4" && scan.only(.body(.muscleMass))?.text == "38,9" && scan.only(.body(.bodyWater))?.text == "48,1")
        let pressure = scan.only(.body(.bloodPressure))
        #expect(pressure?.text == "128" && pressure?.lower == "82" && pressure?.doubts == [])
        // Körperfett in Kilogramm gibt es hier nicht, und auch das Modell darf es nicht zuordnen.
        #expect(scan.only(.body(.bodyFat)) == nil && scan.unknown.map(\.mayAssign) == [false])
    }

    @Test func mehrdeutig() throws {
        let sugar = try #require(table([["Glukose", "91", "mg/dl", "70 - 99"]]).findings.first)
        #expect(sugar.doubts == [.meaning] && sugar.choices == [.lab("glucose"), .lab("glucose-random")])
        var entry = try #require(ReportEntry(sugar, own: []))
        #expect(!entry.isSelected(.new, last: nil))
        entry.choose(.lab("glucose-random"))
        #expect(entry.isSelected(.new, last: nil) && entry.result(document: UUID(), date: today.start(), last: nil).lab?.markerID == "glucose-random")
        #expect(table([["Ferritln", "88", "µg/l"]]).only(ferritin)?.doubts == [.name])
        #expect(table([["Ferritin", "88", "µg/l"], ["Ferritin", "96", "µg/l"]]).findings.allSatisfy { $0.doubts == [.severalRows] })
    }

    /// Anschrift, Telefon, Nummern und Daten sind keine Werte.
    @Test func fremdeZeilen() {
        let rows = [["Musterlabor, Musterweg 12, 01234 Musterstadt"], ["Telefon 01234 567890"], ["Befundnummer 4711-0815"], ["Befund-Nr.", "20260311"], ["Geburtsdatum", "01.02.1990"],
                    ["Entnahme: 11.03.2026 08:15"], ["Seite 1 von 2"], ["Kasse", "104212059"], ["Fe 12"], ["Dr. med. Muster, Tel. 030 12"]]
        for reading in [table(rows), read([page(rows)])] { #expect(reading.findings.isEmpty && reading.unknown.isEmpty) }
    }

    /// Werte aus dem Urin heißen oft wie die aus dem Blut.
    @Test func urin() {
        #expect(table([["Kreatinin i.U.", "88", "mg/dl"]]).findings.isEmpty)
        #expect(table([["Urinstatus"], ["Kreatinin", "88", "mg/dl"]]).findings.isEmpty)
        #expect(table([["Urinstatus"], ["Kreatinin", "88", "mg/dl"], ["Klinische Chemie"], ["Ferritin", "88", "µg/l"]]).findings.map(\.target) == [ferritin])
    }

    @Test func englisch() {
        let reading = read([ReportPage(tables: [[["Test", "Result", "Unit", "Reference range"], ["Hemoglobin", "15.1", "g/dL", "13.5 - 17.5"], ["Total cholesterol", "188", "mg/dL", "< 200"]]], pieces: [
            ReportPiece("Collected: March 11, 2026 8:15 AM", left: 0.1, leftY: 0.05, right: 0.5, rightY: 0.05, height: 0.015)])])
        #expect(reading.only(.lab("hemoglobin"))?.text == "15,1" && reading.only(.lab("cholesterol"))?.high == "200")
        #expect(reading.date == ReportDate(day: DayKey(year: 2026, month: 3, day: 11), minutes: 495))
    }

    @Test func eigenerWert() {
        let own = LabMarker.own(name: "Mustermarker", unit: "U/l")
        #expect(table([["Mustermarker", "34", "U/l", "13 - 60"]], own: [own]).only(.lab(own.id))?.text == "34")
        #expect(table([["Mustermarker", "34", "U/l", "13 - 60"]]).unknown.map(\.name) == ["Mustermarker"])
    }

    /// Apples Modell liefert nur eine Kennung. Passt die Einheit nicht, gilt sie nicht, und ausgewählt ist davon nichts.
    @Test func zuordnungDurchDasModell() throws {
        let reading = table([["Speichereisen", "88", "µg/l", "30 - 400"]]), reader = ReportReader(today: today)
        let row = try #require(reading.unknown.first)
        #expect(row.mayAssign && row.name == "Speichereisen")
        let next = reader.assign([row.id: ReportAnswer(target: ferritin)], in: reading)
        #expect(next.unknown.isEmpty && next.only(ferritin)?.text == "88" && next.only(ferritin)?.doubts == [.name])
        #expect(reader.assign([row.id: ReportAnswer(target: .lab("tsh"))], in: reading) == reading)
    }

    /// Das Modell nennt nur Kennung und Platz. Einen Platz, den es nicht gibt, einen anderen Wert oder etwas Unmögliches übernimmt der Leser nicht.
    @Test func modellErfindetNichts() throws {
        let reader = ReportReader(today: today)
        let reading = table([["Körperschwere", "0,6 kg", "82,4 kg"]]), row = try #require(reading.questions.first)
        #expect(row.choices == 2 && row.text.contains("1 = 0,6 kg; 2 = 82,4 kg"))
        #expect(reader.assign([row.id: ReportAnswer(target: .body(.weight), choice: 2)], in: reading).only(.body(.weight))?.text == "82,4")
        #expect(reader.assign([row.id: ReportAnswer(target: .body(.weight), choice: 2)], in: reading).only(.body(.weight))?.doubts.contains(.name) == true)
        for wrong in [ReportAnswer(target: .body(.weight), choice: 1), ReportAnswer(target: .body(.weight), choice: 3), ReportAnswer(target: .body(.weight), choice: 0), ReportAnswer(target: .body(.weight)), ReportAnswer(target: .body(.bodyFat), choice: 2), ReportAnswer(target: nil, choice: 2)] {
            #expect(reader.assign([row.id: wrong], in: reading) == reading, "\(wrong)")
        }
        // Zeilen, die schon einen Grund haben, sieht das Modell nie.
        #expect(table([["Zielgewicht", "78,0 kg"], ["Muskelmasse rechter Arm", "3,7 kg"], ["Fettmasse", "15,2 kg"], ["Protein im Urin", "12 mg/dl"]]).questions.isEmpty)
    }

    // MARK: Kann es stimmen?

    /// „0,6 kg“ als Gewicht war die Meldung aus dem Test. So etwas ist kein Ergebnis.
    @Test(arguments: ["Gewicht | 0,6 kg", "Weight (kg) | 0.6", "Körpergewicht 0,6 kg", "BMI | 1,2", "Magermasse | 3,7 kg"]) func unmoeglich(line: String) {
        let reading = table([line.components(separatedBy: " | ")])
        #expect(reading.findings.isEmpty && reading.unknown.map(\.reason) == [.impossible], "\(line)")
        #expect(!reading.isUnderstood)
    }

    /// Welcher Wert falsch ist, weiß niemand: Keiner der Beteiligten ist ausgewählt.
    @Test func widerspruch() {
        func chosen(_ rows: [[String]]) -> [ReportTarget] { table(rows).findings.compactMap { ReportEntry($0, own: []) }.filter { $0.isSelected(.new, last: nil) }.map(\.target) }
        #expect(chosen([["Gewicht", "82,4 kg"], ["Körperfett", "48,1 %"], ["Fettmasse", "15,2 kg"], ["Knochenmasse", "3,4 kg"]]) == [.body(.boneMass)])
        #expect(chosen([["Gewicht", "82,4 kg"], ["Muskelmasse", "93,8 kg"]]).isEmpty)
        #expect(chosen([["Gewicht", "82,4 kg"], ["Größe", "181 cm"], ["BMI", "35,2"]]).isEmpty)
        #expect(chosen([["Gewicht", "82,4 kg"], ["Größe", "181 cm"], ["BMI", "25,2"], ["Körperfett", "18,4 %"], ["Fettmasse", "15,2 kg"], ["Magermasse", "67,2 kg"], ["Muskelmasse", "63,8 kg"], ["Knochenmasse", "3,4 kg"]]).count == 6)
    }

    /// Weit weg vom letzten eigenen Wert: nicht ausgewählt, aber er bleibt stehen.
    @Test func weitWegVomLetzten() throws {
        let weight = try #require(table([["Gewicht", "82,4 kg"]]).findings.first), entry = try #require(ReportEntry(weight, own: []))
        func old(_ value: Double) -> BodyResult { BodyResult(kind: .weight, value: value, date: today.start()) }
        #expect(entry.isSelected(.new, last: nil, previous: old(81)) && !entry.isSelected(.new, last: nil, previous: old(60)))
        let iron = try #require(table([["Ferritin", "88", "µg/l"]]).findings.first), row = try #require(ReportEntry(iron, own: []))
        func last(_ value: Double) -> LabResult? { var draft = LabDraft(marker: LabCatalog.find("ferritin")!); draft.unit = "µg/l"; draft.text = "\(Int(value))"; return draft.result(on: today, id: UUID(), last: nil) }
        #expect(!row.isFar(last: last(61), previous: nil) && row.isFar(last: last(400), previous: nil))
    }

    // MARK: So liefert iOS das erfundene Blatt `kacheln`

    /// Gemessen auf dem Mac: Text, linke und rechte Mitte, Höhe. Kurze Stücke sind trotz der Neigung genau waagrecht.
    private static let leaning: [(String, Double, Double, Double, Double, Double)] = [
        ("Musterstudio, Musterweg 12, 01234 Musterstadt", 0.1265, 0.1198, 0.5697, 0.1375, 0.0294), ("Messung: 14.11.2025 09:41", 0.1268, 0.1592, 0.3776, 0.1592, 0.0294), ("Gewicht", 0.1298, 0.3228, 0.2153, 0.3228, 0.0265),
        ("Körperfett", 0.4042, 0.3313, 0.5103, 0.3321, 0.0324), ("Muskelmasse", 0.5605, 0.3400, 0.6962, 0.3410, 0.0266), ("76,2 kg", 0.1268, 0.3700, 0.2006, 0.3700, 0.0266),
        ("18,4 %", 0.4012, 0.3803, 0.4720, 0.3803, 0.0294), ("38,1 kg", 0.5605, 0.3862, 0.6313, 0.3862, 0.0294), ("+0,6 kg", 0.1268, 0.4172, 0.1976, 0.4172, 0.0265),
        ("-0,4%", 0.3982, 0.4289, 0.4690, 0.4289, 0.0265), ("+0,3 kg", 0.5575, 0.4364, 0.6313, 0.4364, 0.0295), ("Knochenmasse", 0.1239, 0.4660, 0.2685, 0.4656, 0.0294),
        ("Viszeralfett", 0.3982, 0.4768, 0.5103, 0.4755, 0.0265), ("Körperwasser", 0.5545, 0.4814, 0.6873, 0.4827, 0.0265), ("3,4 kg", 0.1239, 0.5130, 0.1829, 0.5130, 0.0236),
        ("6", 0.3982, 0.5203, 0.4159, 0.5203, 0.0207), ("59,7%", 0.5546, 0.5292, 0.6254, 0.5292, 0.0266), ("+0,1 kg", 0.1209, 0.5616, 0.1917, 0.5616, 0.0266),
        ("+0,2 %", 0.5516, 0.5746, 0.6254, 0.5752, 0.0295), ("Segmentanalyse", 0.1178, 0.6076, 0.2745, 0.6076, 0.0266), ("Muskelmasse Rumpf", 0.1146, 0.6551, 0.3101, 0.6563, 0.0283),
        ("21,4 kg", 0.3894, 0.6663, 0.4602, 0.6663, 0.0295), ("Muskelmasse rechter Arm", 0.1147, 0.7007, 0.3690, 0.7078, 0.0252), ("2,7 kg", 0.3894, 0.7119, 0.4484, 0.7119, 0.0265),
        ("Veränderung seit der letzten Messung", 0.1147, 0.7462, 0.4576, 0.7611, 0.0196), ("Gewicht", 0.1150, 0.7945, 0.1917, 0.7945, 0.0206), ("0,6 kg", 0.3894, 0.8063, 0.4454, 0.8063, 0.0206),
    ]
    /// Dasselbe Blatt gerade. Die einzelnen Ziffern „6“ und „0“ fehlen.
    private static let level: [(String, Double, Double, Double, Double, Double)] = [
        ("Musterstudio, Musterweg 12, 01234 Musterstadt", 0.1032, 0.1356, 0.5457, 0.1356, 0.0295), ("Messung: 14.11.2025 09:41", 0.1032, 0.1695, 0.3540, 0.1695, 0.0265), ("Gewicht", 0.1150, 0.3347, 0.1976, 0.3345, 0.0266),
        ("Körperfett", 0.3894, 0.3360, 0.4956, 0.3360, 0.0295), ("Muskelmasse", 0.5428, 0.3346, 0.6814, 0.3346, 0.0266), ("76,2 kg", 0.1150, 0.3848, 0.1858, 0.3848, 0.0265),
        ("18,4%", 0.3864, 0.3848, 0.4572, 0.3848, 0.0265), ("38,1 kg", 0.5457, 0.3848, 0.6195, 0.3848, 0.0265), ("+0,6 kg", 0.1150, 0.4319, 0.1888, 0.4319, 0.0266),
        ("-0,4%", 0.3864, 0.4319, 0.4572, 0.4319, 0.0266), ("+0,3 kg", 0.5487, 0.4319, 0.6254, 0.4319, 0.0324), ("Knochenmasse", 0.1150, 0.4776, 0.2566, 0.4776, 0.0236),
        ("Viszeralfett", 0.3864, 0.4776, 0.4985, 0.4776, 0.0294), ("Körperwasser", 0.5428, 0.4798, 0.6784, 0.4784, 0.0265), ("3,4 kg", 0.1150, 0.5262, 0.1770, 0.5262, 0.0265),
        ("59,7%", 0.5457, 0.5264, 0.6165, 0.5261, 0.0265), ("+0,1 kg", 0.1150, 0.5725, 0.1859, 0.5744, 0.0265), ("+0,2 %", 0.5487, 0.5719, 0.6195, 0.5719, 0.0295),
        ("Segmentanalyse", 0.1150, 0.6191, 0.2684, 0.6191, 0.0294), ("Muskelmasse Rumpf", 0.1121, 0.6678, 0.3068, 0.6678, 0.0265), ("21,4 kg", 0.3835, 0.6693, 0.4602, 0.6693, 0.0295),
        ("Muskelmasse rechter Arm", 0.1150, 0.7135, 0.3599, 0.7135, 0.0177), ("2,7 kg", 0.3894, 0.7149, 0.4484, 0.7149, 0.0265), ("Veränderung seit der letzten Messung", 0.1180, 0.7621, 0.4602, 0.7621, 0.0206),
        ("Gewicht", 0.1180, 0.8077, 0.1947, 0.8077, 0.0177), ("0,6 kg", 0.3923, 0.8091, 0.4514, 0.8094, 0.0206),
    ]

    @Test(arguments: [true, false], [true, false]) func kachelnWieErkannt(isLeaning: Bool, hasFigure: Bool) {
        let pieces = (isLeaning ? Self.leaning : Self.level).filter { hasFigure || $0.0 != "6" }.map { ReportPiece($0.0, left: $0.1, leftY: $0.2, right: $0.3, rightY: $0.4, height: $0.5) }
        let table = [["Gewicht", "Körperfett", "Muskelmasse"], ["76,2 kg", "18,4 %", "38,1 kg"], ["+0,6 kg", "-0,4%", "+0,3 kg"], ["Knochenmasse", "Viszeralfett", "Körperwasser"], ["3,4 kg", isLeaning && hasFigure ? "6" : "", "59,7%"], ["+0,1 kg", "", "+0,2 %"],
                     ["Segmentanalyse"], ["Muskelmasse Rumpf", "21,4 kg", ""], ["Muskelmasse rechter Arm\n2,7 kg"], ["Veränderung seit der letzten Messung", ""], ["Gewicht", "0,6 kg"]]
        for tables in [[], [table]] {
            let reading = read([ReportPage(tables: tables, pieces: pieces)]), hasFat = isLeaning && hasFigure
            let values = Dictionary(reading.findings.map { ($0.target.key, $0.text) }) { $1 }
            #expect(values == ["body.weight": "76,2", "body.bodyFat": "18,4", "body.muscleMass": "38,1", "body.boneMass": "3,4", "body.bodyWater": "59,7"].merging(hasFat ? ["body.visceralFat": "6"] : [:]) { $1 }, "\(isLeaning) \(tables.count)")
            #expect(chosen(reading).count == (hasFat ? 6 : 5), "\(isLeaning) \(tables.count): \(reading.findings.map { ($0.source, $0.doubts) })")
            #expect(reading.unknown.contains { $0.name == "Viszeralfett" && $0.reason == .noNumber } == !hasFat && reading.unknown.count == (hasFat ? 3 : 4), "\(isLeaning) \(tables.count): \(reading.unknown.map { ($0.source, $0.reason) })")
        }
    }

    // MARK: Kacheln einer Waagen-App

    /// Wie die Texterkennung das Dreieck liefert: gar nicht, als Zeichen oder als Buchstaben, einzeln oder mit Name und Veränderung in einem Stück.
    enum Triangle: CaseIterable { case gone, sign, letter, merged, mergedLetter }
    private func screen(_ sample: ReportSample, _ triangle: Triangle, table: Bool = false, tilt: Double = 0, replacing: [String: String] = [:]) -> ReportPage {
        var texts = sample.screen.map { (text: replacing[$0.text] ?? $0.text, x: $0.x, y: $0.y, size: $0.size) }
        for index in texts.indices.reversed() where ["▲", "▼"].contains(texts[index].text) {
            let letter = texts[index].text == "▲" ? "A" : "V", hasChange = texts.indices.contains(index + 1) && texts[index + 1].size == 8.5
            switch triangle {
            case .gone: texts.remove(at: index)
            case .sign: break
            case .letter: texts[index].text = letter
            case .merged, .mergedLetter:
                texts[index - 1].text += (triangle == .merged ? "" : " " + letter) + (hasChange ? " " + texts[index + 1].text : "")
                texts.removeSubrange(index...(hasChange ? index + 1 : index))
            }
        }
        let pieces = texts.map { item -> ReportPiece in
            let left = item.x / 390, y = (item.y + item.size * 0.6) / 390, right = left + Double(item.text.count) * item.size * 0.55 / 390
            return ReportPiece(item.text, left: left * cos(tilt) - y * sin(tilt), leftY: left * sin(tilt) + y * cos(tilt), right: right * cos(tilt) - y * sin(tilt), rightY: right * sin(tilt) + y * cos(tilt), height: item.size * 1.1 / 390)
        }
        // Vision hält die Kacheln manchmal für eine Tabelle.
        return ReportPage(tables: table ? [[["Gewicht 0,7 kg\n78,6 kg Normalgewicht\n58 79 126", "Körperfettanteil 3,4 %\n15,2 %\n2,5 9,0 28"], ["Muskelmasse", "0,9 kg"]]] : [], pieces: pieces)
    }

    @Test(arguments: [ReportSample.studio, .studioHell, .studioVersetzt, .studioOhne], Triangle.allCases) func waagenApp(sample: ReportSample, triangle: Triangle) {
        for (hasTable, tilt) in [(false, 0.0), (true, 0), (false, 0.02)] {
            let reading = read([screen(sample, triangle, table: hasTable, tilt: tilt)])
            let entries = reading.findings.compactMap { ReportEntry($0, own: []) }
            #expect(Dictionary(entries.map { ($0.target.key, $0.finding.text) }) { $1 } == ["body.weight": "78,6", "body.bodyFat": "15,2", "body.muscleMass": "37,9", "body.bmi": "24,3", "body.leanMass": "66,7", "body.bodyWater": "61,3", "body.ffmi": "20,6", "body.muscleProtein": "12,1", "body.basalRate": "1840,0"], "\(sample) \(triangle)")
            #expect(entries.count == 9 && entries.allSatisfy { $0.isSelected(.new, last: nil) }, "\(sample) \(triangle): \(reading.findings.map { ($0.source, $0.doubts) })")
            #expect(reading.unknown.map(\.source).sorted() == ["Biologisches Alter 29,0"] && reading.unknown.allSatisfy { $0.reason == .notKept }, "\(sample) \(triangle): \(reading.unknown.map(\.source))")
            #expect(reading.date == ReportDate(day: DayKey(year: 2025, month: 11, day: 14), minutes: nil) && reading.questions.isEmpty)
        }
    }

    /// Sehr wenig Körperfett gilt, wenn es zu Gewicht und Magermasse passt.
    @Test func wenigKoerperfett() {
        let reading = read([screen(.studio, .gone, replacing: ["15,2 %": "3,6 %", "66,7 kg": "75,8 kg"])])
        #expect(chosen(reading).contains(.body(.bodyFat)) && chosen(reading).count == 9)
    }

    /// Gleich große Schrift: Der untere Wert, aber nicht ausgewählt. Die Veränderung steht nie als Wert da.
    @Test func kachelInGleicherSchrift() {
        func piece(_ text: String, _ x: Double, _ y: Double) -> ReportPiece { ReportPiece(text, left: x, leftY: y, right: x + Double(text.count) * 0.012, rightY: y, height: 0.02) }
        let reading = read([ReportPage(pieces: [piece("Körperfett", 0.06, 0.2), piece("3,4 %", 0.22, 0.2), piece("15,2 %", 0.06, 0.24), piece("Knochenmasse", 0.55, 0.2), piece("1,2 kg", 0.73, 0.2), piece("3,4 kg", 0.55, 0.24)])])
        #expect(reading.findings.map(\.text) == ["15,2", "3,4"] && chosen(reading).isEmpty)
    }

    /// FFMI, Muskelprotein und Grundumsatz, auch englisch, mit Tausenderpunkt und mit Unsinn.
    @Test func dreiWerteVomGeraet() {
        let scan = table([["Gewicht", "78,6 kg"], ["Magermasse", "66,7 kg"], ["Fat Free Mass Index", "20,6 kg/m²"], ["Muskelprotein", "12,1 kg"], ["Grundumsatz (BMR)", "1.840 kcal/Tag"]])
        #expect(scan.only(.body(.ffmi))?.text == "20,6" && scan.only(.body(.muscleProtein))?.text == "12,1" && scan.only(.body(.basalRate))?.text == "1840" && chosen(scan).count == 5)
        // Ein anderer Wert bekommt nie diese Namen.
        #expect(table([["Protein", "12,1 kg"], ["FFMI (normiert)", "20,9 kg/m²"], ["Biologisches Alter", "29"], ["Fettmasse-Index", "3,7 kg/m²"]]).findings.isEmpty)
        #expect(table([["Grundumsatz", "7700 kJ"]]).findings.isEmpty && table([["BMR", "5200 kJ"]]).findings.isEmpty)
        #expect(chosen(table([["Magermasse", "66,7 kg"], ["Grundumsatz", "3900 kcal"], ["Muskelprotein", "31 kg"]])) == [.body(.leanMass)])
    }

    @Test func nichtVerstanden() {
        #expect(table(ReportSample.wirr.rows(0)).isUnderstood == false && !read([page(ReportSample.wirr.rows(0))]).isUnderstood)
        #expect(table(rows).isUnderstood && table([["Guten Tag"]]).isUnderstood)
    }

    // MARK: Datum

    private func date(_ lines: String...) -> ReportReading { table(lines.map { [$0] }) }

    @Test func datumswahl() {
        let drawn = DayKey(year: 2026, month: 3, day: 11)
        #expect(date("Eingang: 12.03.2026", "Ausdruck: 14.03.2026", "Entnahme: 11.03.2026 08:15").date == ReportDate(day: drawn, minutes: 495))
        #expect(date("Messdatum 11.03.26").date == ReportDate(day: drawn, minutes: nil))
        #expect(date("Entnahme Eingang Ausdruck", "11.03.2026 12.03.2026 14.03.2026").date?.day == drawn)
        #expect(date("Entnahme: 11. März 2026").date?.day == drawn)
    }

    /// Eingang und Ausdruck sind nicht der Tag der Messung. Sie werden nur vorgeschlagen, der Eingang zuerst.
    @Test func ohneEntnahmeNurVorschlag() {
        let received = DayKey(year: 2026, month: 3, day: 12), printed = DayKey(year: 2026, month: 3, day: 14)
        let both = date("Ausdruck: 14.03.2026", "Eingang: 12.03.2026 08:15")
        #expect(both.date == nil && both.suggestions == [ReportSuggestion(day: received, source: .received), ReportSuggestion(day: printed, source: .printed)])
        let one = date("Berichtsdatum 14.03.26")
        #expect(one.date == nil && one.suggestions == [ReportSuggestion(day: printed, source: .printed)])
        // Derselbe Tag steht nur einmal da.
        #expect(date("Eingang: 14.03.2026", "Ausdruck: 14.03.2026").suggestions == [ReportSuggestion(day: printed, source: .received)])
        #expect(date("Musterstadt, 14.03.2026").suggestions == [ReportSuggestion(day: printed, source: nil)])
    }

    /// Im Zweifel bleibt es leer, heute ist nie eine Antwort.
    @Test func datumUnklar() {
        let both = date("Collected: 03/04/2026")
        #expect(both.date == nil && Set(both.suggestions.map(\.day)) == [DayKey(year: 2026, month: 3, day: 4), DayKey(year: 2026, month: 4, day: 3)])
        #expect(date("Collected: 03/14/2026").date?.day == DayKey(year: 2026, month: 3, day: 14))
        #expect(date("Entnahme: 11.03.2027").date == nil)
        #expect(date("Entnahme: 31.02.2026").date == nil)
        #expect(date("Entnahme: 14.03.2026", "Eingang: 12.03.2026").date == nil)
        #expect(date("Musterstadt, 11.03.2026").date == nil)
        let born = date("Geb. 01.02.1990", "Ferritin 88 µg/l")
        #expect(born.date == nil && born.suggestions.isEmpty)
    }
}

/// Zeilen, an denen die Prüfung Fehler gefunden hat. „|“ trennt Spalten.
@Suite struct BefundzeilenTests {
    private func cells(_ line: String) -> [String] { line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }
    private func lines(_ lines: String...) -> ReportReading { table(lines.map(cells)) }
    private func first(_ line: String) -> ReportFinding? { lines(line).findings.first }

    /// Dieselben Befunde, die der Bedientest zeichnet: Was hier angekreuzt ist, zählt dort „Sichern (7)“.
    @Test func probebefunde() {
        let expected: [ReportSample: (chosen: Int, all: Int, unknown: Int)] = [.linien: (7, 7, 1), .eingang: (6, 6, 0), .schief: (7, 7, 0), .papier: (6, 6, 0), .scan: (3, 4, 0), .kacheln: (6, 6, 3), .widerspruch: (1, 3, 1), .leer: (0, 0, 0)]
        for sample in ReportSample.allCases where sample != .wirr && !sample.isScreen {
            let head = sample.lines.map { [$0] }
            // Als Tabelle mit Zeilen, nur als Zeilen und nur als Tabelle.
            for way in 0..<3 {
                let reading = read((0..<sample.pages).map { number in
                    var one = way == 2 ? ReportPage() : page(head + sample.rows(number))
                    if way != 1 { one.tables = way == 2 ? [head + sample.rows(number)] : [sample.rows(number)] }
                    return one
                })
                #expect(chosen(reading).count == expected[sample]?.chosen, "\(sample) \(way): \(reading.findings.map { ($0.source, $0.doubts) })")
                #expect(reading.findings.count == expected[sample]?.all && reading.unknown.count == expected[sample]?.unknown, "\(sample) \(way)")
                #expect((reading.date == nil) == (sample == .eingang || sample == .leer), "\(sample) \(way)")
            }
        }
        #expect(first("Vitamin D | 24 | ng/ml | 30 - 60")?.doubts == [])
    }

    /// So kam „mU/l“ im Simulator an. Ein kurzer Name mit unlesbarer Einheit fehlte still.
    @Test func kurzerNameOhneLesbareEinheit() throws {
        let read = try #require(first("TSH | 1,84 | mU/! | 0,40 - 4,00"))
        #expect(read.target == .lab("tsh") && read.unit == "mu/l" && read.doubts == [])
        for line in ["TSH | 1,84 | ?? | 0,40 - 4,00", "CRP | 0,6 | rng | < 5,0"] {
            let found = try #require(first(line), "\(line)")
            #expect(found.unit == nil && found.doubts.contains(.noUnit), "\(line)")
        }
        // Ohne Bereich bleibt es ein Wort aus der Anschrift.
        #expect(first("TSH | 1234") == nil)
    }

    /// Beim Körperwasser gibt es Liter. Eine Auszeichnung hinter der Zahl ist trotzdem keine Einheit.
    @Test func auszeichnungIstKeinLiter() throws {
        for line in ["Körperwasser | 58 ! | % | 50 - 65", "Körperwasser | 58 L | % | 50 - 65"] { #expect(try #require(first(line), "\(line)").unit == "%", "\(line)") }
        #expect(first("Körperwasser | 42 ! | kg | 38 - 50") == nil)
        #expect(first("Körperwasser | 58 !")?.unit == nil)
        #expect(first("Körperwasser | 48,1 | l")?.unit == "l" && first("Körperwasser | 48,1 l")?.unit == "l")
    }

    /// So kam „µg/l“ im Simulator an, dazu unsicher erkannt.
    @Test func mikrogrammFalschGelesen() throws {
        for unit in ["49/l", "4g/l", "49/I"] {
            let found = try #require(first("Ferritin | 88 | \(unit) | 30 - 400"))
            #expect(found.unit == "ug/l" && found.text == "88" && found.doubts == [], "\(unit)")
        }
        #expect(first("Ferritin 88 49/l 30 - 400")?.doubts == [])
        // Als Wert und als Grenze bleibt die 4 eine Zahl.
        let albumin = first("Albumin | 4g/dl | 3,5 - 5,2")
        #expect(albumin?.text == "4" && albumin?.unit == "g/dl")
        #expect(first("Albumin | 3,9 | 3,5 - 4g/dl")?.text == "3,9")
        // Unsicher war nur die Einheit, dann bleibt der Wert ausgewählt. Eine unsichere Zahl nicht.
        func faint(_ column: Int, unit: String = "49/l") -> [ReportDoubt]? {
            let cells = ["Ferritin", "88", unit, "30 - 400"]
            let pieces = cells.enumerated().map { index, text in
                ReportPiece(text, left: 0.1 + Double(index) * 0.2, leftY: 0.2, right: 0.18 + Double(index) * 0.2, rightY: 0.2, height: 0.016, isFaint: index == column)
            }
            return read([ReportPage(tables: [[cells]], pieces: pieces)]).findings.first?.doubts
        }
        // Neben einem Vorwert mit Einheit ist „4g/dl“ der Wert selbst, und der war unsicher.
        let old = [["Untersuchung", "Vorwert", "Ergebnis", "Referenzbereich"], ["Albumin", "4,1 g/dl", "4g/dl", "3,5 - 5,2"]]
        var sheet = page(old)
        sheet.pieces = sheet.pieces.map { ReportPiece($0.text, left: $0.left, leftY: $0.leftY, right: $0.right, rightY: $0.rightY, height: $0.height, isFaint: $0.text == "4g/dl") }
        let albumins = read([sheet]).findings
        #expect(albumins.map(\.text) == ["4"] && albumins.first?.doubts.contains(.unclear) == true)
        #expect(faint(2) == [] && faint(2, unit: "4g/l") == [] && faint(1) == [.unclear] && faint(3) == [.unclear])
    }

    /// Eine Tabellenzeile mit unlesbarer Einheit verschwindet nicht still.
    @Test func unlesbareEinheitStehtDa() {
        for value in ["34", "34 +", "34 H", "34*", "+ 34", "34 ?/?"] {
            let row = ["Mustermarker", value, value.contains("?") ? "" : "?/?", "13 - 60"]
            for reading in [table([head, row]), read([page([head, row])])] {
                // Ohne Einheit lehnt `assign` immer ab, Apples Modell wird gar nicht erst gefragt.
                #expect(reading.findings.isEmpty && reading.unknown.map(\.mayAssign) == [false], "\(value)")
                #expect(reading.unknown.first?.name.hasPrefix("Mustermarker") == true, "\(value)")
            }
        }
        // Was unter der Tabelle steht, gehört nicht dazu, auch wenn die Nummer unter „Ergebnis“ liegt.
        for row in [["Telefon 01234 567890"], ["Telefon", "01234567890"], ["Fax:", "0123456789"], ["Befundnummer", "4711"], ["Musterstadt", "01234"], ["Seite", "2", "von", "3"]] {
            for reading in [table([head, row]), read([page([head, row])])] { #expect(reading.unknown.isEmpty && reading.findings.isEmpty, "\(row)") }
        }
    }

    /// Ein erfundener unauffälliger Befund. Alles darin ist ohne Zweifel, mit und ohne gedruckten Bereich: So fällt auf, wenn eine Regel zu streng wird.
    private let normal = [
        "Leukozyten|6,2|Tsd/µl|3,9 - 10,2", "Erythrozyten|4,92|Mio/µl|4,30 - 5,75", "Hämoglobin|15,1|g/dl|13,5 - 17,2", "Hämatokrit|44,8|%|39,5 - 50,5",
        "MCV|91|fl|80 - 99", "MCH|30,7|pg|27,0 - 33,5", "MCHC|33,7|g/dl|31,5 - 36,0", "RDW|13,1|%|11,5 - 15,0",
        "Thrombozyten|245|Tsd/µl|150 - 370", "Neutrophile|56,2|%|42,0 - 77,0", "Lymphozyten|31,4|%|20,0 - 44,0", "Monozyten|8,2|%|2,0 - 9,5",
        "Eosinophile|3,1|%|0,5 - 5,5", "Basophile|0,6|%|0,0 - 1,8", "Natrium|141|mmol/l|136 - 145", "Kalium|4,2|mmol/l|3,5 - 5,1",
        "Calcium|2,38|mmol/l|2,15 - 2,50", "Magnesium|0,85|mmol/l|0,66 - 1,07", "Chlorid|103|mmol/l|98 - 107", "Phosphat|1,12|mmol/l|0,81 - 1,45",
        "Kreatinin|0,95|mg/dl|0,70 - 1,20", "eGFR (CKD-EPI)|102|ml/min/1,73m²|> 60", "Harnstoff|30|mg/dl|17 - 43", "Harnsäure|5,8|mg/dl|3,4 - 7,0",
        "Glucose nüchtern|91|mg/dl|70 - 99", "HbA1c|5,3|%|< 5,7", "GOT (ASAT)|28|U/l|< 50", "GPT (ALAT)|31|U/l|< 50",
        "Gamma-GT|24|U/l|< 60", "Alkalische Phosphatase|68|U/l|40 - 130", "Bilirubin gesamt|0,6|mg/dl|< 1,2", "LDH|180|U/l|135 - 225",
        "CK|145|U/l|< 190", "Lipase|32|U/l|13 - 60", "Albumin|44,5|g/l|35,0 - 52,0", "Gesamteiweiß|71|g/l|66 - 83",
        "Cholesterin|188|mg/dl|< 200", "LDL-Cholesterin|102|mg/dl|< 116", "HDL-Cholesterin|54|mg/dl|> 40", "Triglyceride|96|mg/dl|< 150",
        "Lipoprotein(a)|12|mg/dl|< 30", "Ferritin|88|µg/l|30 - 400", "Eisen|98|µg/dl|59 - 158", "Transferrin|255|mg/dl|200 - 360",
        "Transferrinsättigung|28|%|16 - 45", "Vitamin D (25-OH)|31,2|ng/ml|30,0 - 100,0", "Vitamin B12|412|pg/ml|197 - 771", "Holo-TC|74|pmol/l|> 50",
        "Folsäure|8,4|ng/ml|> 4,0", "Homocystein|9,8|µmol/l|< 12,0", "Zink|88|µg/dl|70 - 120", "CRP|0,8|mg/l|< 5,0",
        "TSH|1,84|mU/l|0,27 - 4,20", "fT3|3,2|pg/ml|2,0 - 4,4", "fT4|1,24|ng/dl|0,93 - 1,70", "Testosteron|5,24|ng/ml|2,49 - 8,36",
        "Östradiol|28,5|pg/ml|11,3 - 43,2", "Cortisol|12,4|µg/dl|6,2 - 19,4", "Insulin|7,1|mU/l|2,6 - 24,9", "Blutsenkung|6|mm/h|< 15"
    ]

    @Test(arguments: [true, false]) func normalbefund(hasRange: Bool) {
        let rows = [Array(head.prefix(hasRange ? 4 : 3))] + normal.map { Array(cells($0).prefix(hasRange ? 4 : 3)) }
        var both = page(rows)
        both.tables = [rows]
        for (name, reading) in [("Tabelle", table(rows)), ("Zeilen", read([page(rows)])), ("beides", read([both]))] {
            let open = reading.findings.filter { found in ReportEntry(found, own: [])?.isSelected(.new, last: nil) != true }
            #expect(open.isEmpty, "\(name): \(open.map { ($0.source, $0.doubts) })")
            #expect(reading.findings.count == 60 && reading.unknown.isEmpty, "\(name): \(reading.findings.count), \(reading.unknown.map(\.source))")
        }
    }

    /// Leicht erhöht und nicht markiert, wie es oft vorkommt.
    @Test func leichtErhoeht() {
        for line in ["Cholesterin | 215 | mg/dl | < 200", "LDL-Cholesterin | 128 | mg/dl | < 116", "LDL-Cholesterin | 162 | mg/dl | < 116", "GPT | 64 | U/l | < 50", "HbA1c | 5,9 | % | < 5,7", "CRP | 7,4 | mg/l | < 5,0",
                     "LDL-Cholesterin | 128 | mg/dl | 0 - 116", "GPT | 64 | U/l | 0 - 50"] { #expect(chosen(lines(line)).count == 1, "\(line)") }
        for line in ["CRP | 12 | mg/l | 0 - 5,0", "LDL-Cholesterin | 1284 | mg/dl | 0 - 116"] { #expect(chosen(lines(line)).isEmpty, "\(line)") }
    }

    // MARK: Schranken

    /// Eine Schranke vor der genauen Zahl ist das Ergebnis. Der Vorwert gewinnt nie.
    @Test(arguments: ["Ferritin | <5 | µg/l | 30 - 400 | 12": "<5", "TSH | <0,01 | mU/l | 0,40-4,00 | 0,02": "<0,01", "eGFR | >90 | ml/min | >60 | 85": ">90", "TSH | <0,01 | mU/l | 4,0": "<0,01",
                      "CRP | mg/l | < 5,0 | 1,2": "1,2", "CRP 1,2 mg/l < 5,0 < 0,6": "1,2"])
    func schrankeOderVorwert(line: String, value: String) {
        let found = first(line)
        #expect(found?.text == value && found?.doubts.contains(.severalNumbers) == true, "\(line): \(String(describing: found))")
    }

    @Test(arguments: ["CRP 1,2 mg/l < 5,0": "1,2", "CRP | 1,2 | mg/l | < 5,0": "1,2", "CRP | <0,6 | mg/l | < 5,0": "<0,6", "eGFR | >90 | ml/min | >60": ">90", "LDL-Cholesterin 128 mg/dl < 116 +": "128", "HbA1c | 5,4 % (36 mmol/mol) | | < 5,7": "5,4"])
    func schrankeAlsBereich(line: String, value: String) {
        let found = first(line)
        #expect(found?.text == value && found?.doubts == [] && found?.range != nil, "\(line): \(String(describing: found))")
    }

    @Test func kopfzeileMitDatum() {
        let reading = lines("Untersuchung | Ergebnis | Einheit | Referenzbereich | Vorwert 12.01.26", "Ferritin | 88 | µg/l | 30 - 400 | 74", "TSH | <0,01 | mU/l | 0,40-4,00 | 0,02", "CRP | <0,6 | mg/l | < 5,0 | < 0,3")
        #expect(reading.findings.map(\.text) == ["88", "<0,01", "<0,6"] && reading.findings.allSatisfy { $0.doubts.isEmpty })
        #expect(reading.only(.lab("crp"))?.high == "5,0" && reading.suggestions.isEmpty)
    }

    /// Ein Gedankenstrich ist keine Grenze.
    @Test func strichVorDerZahl() {
        for line in ["Ferritin – 88 µg/l (30–400)", "Ferritin - 88 µg/l (30-400)"] { #expect(first(line)?.text == "88" && first(line)?.doubts == [], "\(line)") }
        #expect(first("Eisen - 45 µg/dl 59 - 158")?.text == "45")
        #expect(first("Ferritin | - 12 | µg/l | 30-400")?.text == "12")
        #expect(first("CRP 1,2 mg/l - 5,0")?.high == "5,0" && first("CRP 1,2 mg/l bis 5,0")?.high == "5,0")
        #expect(first("Ferritin bis 400 µg/l")?.doubts.isEmpty != true)
    }

    // MARK: Tausender und Komma

    @Test(arguments: ["Testosterone, Total 1,050 ng/dL 264-916": "1050", "Ferritin 1,250 ng/mL 30-400": "1250", "Estradiol 1,250 pg/mL": "1250", "Platelets | 245,000 | /uL | 150,000-400,000": "245000",
                      "Ferritin 1.250 µg/l 30 - 400": "1250", "Triglyceride 1.250 mg/dl < 150": "1250", "Ferritin | 1.050 | µg/l": "1050", "TSH 1.234 mU/l 0.270-4.200": "1,234"])
    func tausender(line: String, better: String) throws {
        let found = try #require(first(line))
        #expect(found.doubts == [.grouping(better)], "\(line): \(found.doubts)")
        var entry = try #require(ReportEntry(found, own: []))
        #expect(!entry.isSelected(.new, last: nil) && entry.suggestion == better)
        entry.take(better)
        #expect(entry.isSelected(.new, last: nil), "\(line)")
    }

    @Test(arguments: ["TSH 1,234 mU/l 0,270-4,200", "Kreatinin 1,050 mg/dl 0,7 - 1,2", "Kreatinin 1,050 mg/dl"]) func dreiStellenHinterDemKomma(line: String) {
        #expect(first(line)?.doubts == [], "\(line)")
    }

    /// `nil`: angekreuzt.
    @Test(arguments: [("Bilirubin gesamt | 03 | mg/dl | < 1,2", "0,3"), ("Eosinophile | 03 | % | 0,0 - 5,0", "0,3"), ("Basophile | 09 | % | 0 - 2", "0,9"), ("CRP | <06 | mg/l | < 5,0", "<0,6"),
                      ("CRP 12 mg/l < 5,0", "1,2"), ("Ferritin | 485 | µg/l | 30 - 400", "48,5"), ("LDL 1284 mg/dl < 116", "128,4"), ("LDL 1284 mg/dl", "128,4"), ("fT3 32 pg/ml", "3,2"), ("TSH | 184 | mU/l | 0,40 - 4,00", "1,84"),
                      ("TSH | 52 + | mU/l | 0,4 - 4,0", "5,2"), ("Hämoglobin | 151 | g/dl | 13,5 - 17,5", "15,1"), ("Leukozyten | 62 | /nl | 3,9-10,2", "6,2"),
                      ("fT4 124 ng/dl", "1,24"), ("fT3 324 pg/ml", "3,24"), ("TSH 184 mU/l", "1,84"), ("Insulin 84 mU/l", "8,4"), ("CRP 12 + mg/l < 5,0", nil), ("LDL 128 (H) mg/dl < 116", nil), ("Ferritin 485 *H µg/l 30 - 400", nil), ("Ferritin 485 *+ µg/l 30 - 400", nil), ("Ferritin 485(H) µg/l 30 - 400", nil), ("Ferritin ↑485 µg/l 30 - 400", nil),
                      ("LDL 128 mg/dl < 116", nil), ("LDL 162 mg/dl < 116", nil), ("TSH 1,84 mU/l", nil), ("TSH 5,8 mU/l", nil), ("TSH 4 mU/l", nil), ("Insulin 24 mU/l", nil), ("Testosteron 850 ng/dl", nil), ("Ferritin | 962 H | µg/l | 30 - 400", nil), ("Kreatinin | 1,3 | mg/dl | < 1,2", nil), ("LDL 128 mg/dl", nil), ("Vitamin D | 31 | ng/ml | 30,0 - 100,0", nil), ("Gamma-GT | 28 | U/l | < 60,0", nil)] as [(String, String?)])
    func komma(line: String, better: String?) {
        let found = first(line)
        #expect(found?.doubts == better.map { [.comma($0)] } ?? [], "\(line): \(String(describing: found?.doubts))")
    }

    @Test func plusUndEinheitVorDerZahl() {
        #expect(first("LDL | +128 | mg/dl | < 116")?.text == "128" && first("LDL +128 mg/dl < 116")?.doubts == [.unclear])
        // Ohne Kopfzeile kann die einzige Zahl hinter der Einheit auch die Grenze sein.
        #expect(first("TSH | mU/l | 4,0")?.doubts == [.unclear] && first("Ferritin | µg/l | 88 | 30 - 400")?.doubts == [])
        #expect(lines("Untersuchung | Einheit | Ergebnis", "TSH | mU/l | 1,84").findings.map(\.doubts) == [[]])
        #expect(first("Gewicht (kg) | 82,4")?.doubts == [])
        // Hinter dem Wert ist es eine Veränderung oder eine Fußnote.
        for line in ["Gewicht | 82,4 kg | +1,2 kg", "Gewicht | 82,4 | kg | *1"] { #expect(first(line)?.text == "82,4" && first(line)?.doubts == [], "\(line)") }
    }

    // MARK: Namen

    @Test func aehnlicheNamen() {
        for line in ["VLDL-Cholesterin | 18 | mg/dl", "Harnstoff-N | 14 | mg/dl", "BUN | 14 | mg/dl", "Vitamin B6 | 24 | µg/l", "Vitamin B1 | 50 | ng/l", "Vitamin K | 24 | ng/ml", "Cortison | 12 | ng/ml", "1,25-OH-Vitamin D | 45 | ng/ml"] { #expect(lines(line).findings.isEmpty, "\(line)") }
        #expect(lines("VLDL-Cholesterin | 18 | mg/dl").unknown.map(\.mayAssign) == [false])
        #expect(first("Vltamin D | 24 | ng/ml")?.doubts == [.name])
        #expect(chosen(lines("VLDL-Cholesterin | 18 | mg/dl | <30", "LDL-Cholesterin | 102 | mg/dl | <116")) == [.lab("ldl")])
        #expect(chosen(lines("Harnstoff | 30 | mg/dl | 17-43", "Harnstoff-N | 14 | mg/dl | 8-20")) == [.lab("urea")])
        // Ein falsch gelesener Name macht den richtigen nicht unsicher.
        #expect(chosen(lines("Ferritln | 96 | µg/l", "Ferritin | 88 | µg/l")) == [ferritin])
    }

    @Test func methodeInKlammern() {
        for line in ["Ferritin (CLIA) | 88 | µg/l", "Kalium (ISE) | 4,2 | mmol/l", "GOT (ASAT) 37°C | 28 | U/l", "GOT 37 °C 28 U/l", "Apolipoprotein B | 100 | mg/dl", "Apolipoprotein B 100 mg/dl", "Vitamin B 12 | 400 | ng/l"] {
            #expect(first(line)?.doubts == [], "\(line): \(String(describing: first(line)))")
        }
        #expect(first("Apolipoprotein B | 100 | mg/dl")?.text == "100" && first("Vitamin B 12 400 ng/l")?.text == "400")
    }

    /// HbA1c steht oft in zwei Einheiten da. Dasselbe zählt einmal, Verschiedenes bleibt unsicher.
    @Test func zweiEinheiten() {
        let same = lines("HbA1c | 5,4 | %", "HbA1c (IFCC) | 36 | mmol/mol")
        #expect(same.findings.map(\.text) == ["5,4"] && same.findings[0].doubts == [])
        #expect(lines("HbA1c | 5,4 | %", "HbA1c (IFCC) | 46 | mmol/mol").findings.map(\.doubts) == [[.severalRows], [.severalRows]])
    }

    @Test func blutzuckerUndGlukose() throws {
        let reading = lines("Blutzucker | 91 | mg/dl", "Glukose | 95 | mg/dl", "Ferritin | 88 | µg/l", "CRP | 1,2 | mg/l")
        let sugar = reading.findings.filter { $0.choices.contains(.lab("glucose")) }
        #expect(sugar.count == 2 && Set(sugar.map(\.number)).count == 2)
    }

    /// Das Feld fragt nach der Einheit, unmöglich ist der Wert nicht.
    @Test func echteRueckfrage() throws {
        let entry = try #require(first("CRP 0,3 mg/l < 5,0").flatMap { ReportEntry($0, own: []) })
        #expect(entry.isBlocked(last: nil) && entry.question(last: nil) == .maybeUnit(["mg/dl"], canKeep: true))
    }

    // MARK: Urin und Unsicherheit

    private let urine = ["Kreatinin", "88", "mg/dl", "20 - 320"]

    /// Die Überschrift steht über der erkannten Tabelle, nicht darin.
    @Test(arguments: ["Urinstatus", "Urin-Status 11.03.2026", "Urin-Status vom 11.03.26"]) func urinUeberDerTabelle(title: String) {
        var one = page([[title], urine, ["Klinische Chemie"], ["Ferritin", "88", "µg/l", "30 - 400"]])
        one.tables = [[urine], [["Ferritin", "88", "µg/l", "30 - 400"]]]
        #expect(read([one]).findings.map(\.target) == [ferritin] && chosen(read([one])) == [ferritin], "\(title)")
        // Ohne passende Zeile und auf der nächsten Seite ist es unsicher.
        one.tables = [[["Kreatinin", "89", "mg/dl", "20 - 320"]]]
        #expect(!chosen(read([one])).contains(.lab("creatinine")))
        #expect(chosen(read([page([[title]]), page([["Ferritin", "88", "µg/l", "30 - 400"]])])).isEmpty)
        #expect(lines(title, "Kreatinin | 88 | mg/dl").findings.isEmpty, "\(title)")
    }

    /// Wer beides nennt, sagt nicht, was darunter steht.
    @Test(arguments: ["Material: Serum, EDTA-Blut, Urin", "Blut und Urin", "Untersuchungsmaterial: Serum, Urin"]) func blutUndUrin(title: String) {
        let rows = [["Ferritin", "88", "µg/l", "30 - 400"]]
        var one = page([[title]] + rows)
        one.tables = [rows]
        #expect(chosen(read([one])) == [ferritin] && chosen(lines(title, "Ferritin | 88 | µg/l | 30 - 400")) == [ferritin], "\(title)")
        #expect(lines("Klinische Chemie Urin", "Kreatinin | 88 | mg/dl").findings.isEmpty)
    }

    @Test func keineUeberschriftUrin() {
        for title in ["Dr. med. U. Muster", "Leber u. Niere"] { #expect(chosen(lines(title, "Ferritin | 88 | µg/l | 30 - 400")) == [ferritin], "\(title)") }
        #expect(lines("U-Kreatinin | 88 | mg/dl").findings.isEmpty)
    }

    /// Wie sicher die Texterkennung war, steht nur an den Zeilen, gilt aber auch für die Tabelle.
    @Test func unsichereZeileGiltFuerDieTabelle() {
        let rows = [["Ferritin", "88", "µg/l", "30 - 400"], ["CRP", "1,2", "mg/l", "< 5,0"]]
        var one = page(rows)
        one.pieces = one.pieces.map { $0.text == "88" ? ReportPiece($0.text, left: $0.left, leftY: $0.leftY, right: $0.right, rightY: $0.rightY, height: $0.height, isFaint: true) : $0 }
        one.tables = [rows]
        #expect(read([one]).only(ferritin)?.doubts == [.unclear] && read([one]).only(.lab("crp"))?.doubts == [])
    }

    // MARK: Beschriftung des Datums

    private func date(_ lines: String...) -> ReportReading { table(lines.map { [$0] }) }

    @Test(arguments: ["Entnahme:   Eingang: 12.03.2026 08:15   Ausdruck: 14.03.2026", "Entnahme: unbekannt  Eingang: 12.03.2026", "Collected:   Received: 03/14/2026", "Entnahme: unbekannt 12.03.2026", "Letzte Messung 12.01.2026", "Nächste Messung: 14.05.2026",
                      "vorherige Messung: 12.01.2026", "Last test: 03/14/2026", "Next measurement 03/14/2026", "Previous collection 03/14/2026", "Vorbefund Entnahme: 11.01.2026", "Ausdruck der Messung 14.03.2026", "Entnahme:    Datum: 14.03.2026"])
    func keineEntnahme(line: String) { #expect(date(line).date == nil, "\(line)") }

    @Test(arguments: ["Entnahmedatum 11.03.2026 Eingangsdatum 12.03.2026 Befunddatum 13.03.2026", "Datum der Entnahme: 11.03.2026", "Entnahme Datum: 11.03.2026", "Date collected: 03/11/2026 Received: 03/14/2026", "Entnahme am 11.03.2026", "Entnahme: Mi, 11.03.2026 08:15 Uhr", "Geb. 01.02.1990 Entnahme: 11.3.2026", "Probenahme 11.03.26"])
    func entnahme(line: String) {
        // 03/11 kann auch November sein, der liegt in der Zukunft.
        #expect(date(line).date?.day == DayKey(year: 2026, month: 3, day: 11), "\(line)")
    }

    @Test func beschriftungDarueber() {
        let drawn = DayKey(year: 2026, month: 3, day: 11)
        #expect(date("Entnahme:", "11.03.2026 08:15 Uhr").date == ReportDate(day: drawn, minutes: 495))
        #expect(date("Datum der Entnahme", "11.03.2026").date?.day == drawn)
        #expect(date("Entnahme:", "Muster, Max 01.02.1990").date == nil)
        #expect(date("Bitte zur Blutentnahme nüchtern erscheinen.", "14.03.2026").date == nil)
        #expect(date("Test: Belastung", "14.03.2026").date == nil)
        #expect(date("Letzte Messung 12.01.2026", "Messung 11.03.2026").date?.day == drawn)
        #expect(date("Eingang: 12.03.2026", "Letzte Messung 12.01.2026").suggestions == [ReportSuggestion(day: DayKey(year: 2026, month: 3, day: 12), source: .received)])
    }
}

/// Derselbe Befund zweimal eingelesen.
@MainActor @Suite struct BefundDoppeltTests {
    private let document = UUID(), noon = DayKey(year: 2026, month: 3, day: 10).start().addingTimeInterval(43_200)

    private func entries(_ rows: [[String]]) -> [ReportEntry] { table(rows).findings.compactMap { ReportEntry($0, own: []) } }

    @Test func kennungBleibtGleich() {
        let one = ReportID.make(document: document, target: ferritin, number: 0)
        #expect(one == ReportID.make(document: document, target: ferritin, number: 0) && one != document)
        let others = [ReportID.make(document: document, target: ferritin, number: 1), ReportID.make(document: document, target: .lab("crp"), number: 0), ReportID.make(document: UUID(), target: ferritin, number: 0)]
        #expect(Set(others + [one]).count == 4)
        // Fest, sonst erkennt eine neue Fassung der App alte Einträge nicht wieder.
        let fixed = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
        #expect(ReportID.make(document: fixed, target: ferritin, number: 0).uuidString == "C6B39BA2-6878-9F70-C6B3-9BA268789F70")
    }

    @Test func laborwerte() throws {
        let entry = try #require(entries([["Ferritin", "88", "µg/l", "30 - 400"]]).first)
        #expect(entry.standing(document: document, date: noon, results: [], body: []) == .new && entry.isSelected(.new, last: nil))
        let saved = try #require(entry.result(document: document, date: noon, last: nil).lab)
        #expect(saved.rangeLow == 30 && saved.rangeHigh == 400 && saved.day == DayKey(noon))
        // Auch mit anderem Datum ist es derselbe.
        #expect(entry.standing(document: document, date: noon.addingTimeInterval(86_400), results: [saved], body: []) == .known)
        #expect(!entry.isSelected(.known, last: nil))
        // Aus einem anderen Dokument oder von Hand: gleicher Wert am selben Tag ist da, ein anderer würde ersetzt.
        #expect(entry.standing(document: UUID(), date: noon, results: [saved], body: []) == .known)
        var other = saved; other.value = 96; other.id = UUID()
        #expect(entry.standing(document: document, date: noon, results: [other], body: []) == .replaces("96 µg/l"))
        #expect(!entry.isSelected(.replaces("96 µg/l"), last: nil))
        var results = [saved]
        results.save([saved])
        #expect(results == [saved])
    }

    /// Blutdruck und Blutzucker auch mit anderer Uhrzeit, hier und in Apple Health.
    @Test func blutdruckMitAndererUhrzeit() async throws {
        let entry = try #require(entries([["Blutdruck", "128/82", "mmHg"]]).first), later = noon.addingTimeInterval(3600)
        let first = try #require(entry.result(document: document, date: noon, last: nil).body), again = try #require(entry.result(document: document, date: later, last: nil).body)
        #expect(first.id == again.id && !first.isSameMeasurement(as: again))
        #expect(entry.standing(document: document, date: later, results: [], body: [BodyEntry(first, .health)]) == .known)
        #expect(entry.standing(document: UUID(), date: later, results: [], body: [BodyEntry(first, .health)]) == .similar)
        for access in [FakeBodyStore.Access.granted, .denied] {
            let store = FakeBodyStore(access), phone = BodyPhone(), book = BodyBook(store: store, host: phone)
            _ = try await book.add([first])
            let outcome = try await book.add([again])
            #expect(outcome.known.map(\.id) == [first.id])
            let count = await store.saved.count
            #expect(count + phone.phoneBody.count == 1)
        }
    }

    /// Zwei Messungen im selben Dokument sind zwei Einträge.
    @Test func zweiMessungen() {
        let all = entries([["Blutdruck", "128/82", "mmHg"], ["Blutdruck", "124/80", "mmHg"]])
        #expect(all.count == 2 && all.allSatisfy { $0.isSelected(.new, last: nil) })
        #expect(Set(all.compactMap { $0.result(document: document, date: noon, last: nil).body?.id }).count == 2)
    }

    /// Gespeichert wird kein neues Feld: Einträge von vorher bleiben lesbar.
    @Test func alteEintraegeBleibenLesbar() throws {
        let entry = try #require(entries([["Ferritin", "88", "µg/l"]]).first)
        let new = try #require(entry.result(document: document, date: noon, last: nil).lab)
        let data = try JSONEncoder().encode(new)
        let fields = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(fields.keys) == ["id", "markerID", "day", "value", "digits", "bound", "unit"])
    }
}
