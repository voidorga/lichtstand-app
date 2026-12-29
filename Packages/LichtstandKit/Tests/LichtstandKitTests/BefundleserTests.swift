import Foundation
import Testing
@testable import LichtstandKit

private let today = DayKey(year: 2026, month: 6, day: 17)
private let ferritin = ReportTarget.lab("ferritin")
private let head = ["Untersuchung", "Ergebnis", "Einheit", "Referenzbereich"]

private func read(_ pages: [ReportPage], own: [LabMarker] = []) -> ReportReading { ReportReader(own: own, today: today).read(pages) }
private func table(_ rows: [[String]], own: [LabMarker] = []) -> ReportReading { read([ReportPage(tables: [rows])], own: own) }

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
        // Knapp darüber kommt oft vor und ist kein Lesefehler.
        #expect(table([["Ferritin", "420", "µg/l", "30 - 400"]]).only(ferritin)?.doubts == [])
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
        let next = reader.assign([row.id: ferritin], in: reading)
        #expect(next.unknown.isEmpty && next.only(ferritin)?.text == "88" && next.only(ferritin)?.doubts == [.name])
        #expect(reader.assign([row.id: .lab("tsh")], in: reading) == reading)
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
