import Foundation
import Testing
@testable import LichtstandKit

/// Abgelegte Dokumente: Datei und Eintrag bleiben zusammen, und nichts geht still verloren.
@Suite struct DokumenteTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let home = FileManager.default.temporaryDirectory.appendingPathComponent("befunde-\(UUID().uuidString)", isDirectory: true)
    private var store: DocumentStore { DocumentStore(folder: home.appendingPathComponent("befunde", isDirectory: true)) }
    private func files() -> FileStore { FileStore(folder: home.appendingPathComponent("eigene", isDirectory: true), confidentialFolder: home.appendingPathComponent("vertraulich", isDirectory: true)) }
    private func clean() { try? FileManager.default.removeItem(at: home) }
    private func document(_ title: String, _ day: DayKey? = nil, checksum: String? = nil) -> HealthDocument {
        HealthDocument(title: title, kind: .blood, day: day, added: start, pages: 2, checksum: checksum)
    }

    @Test func ablegenLesenLoeschen() throws {
        defer { clean() }
        let new = document("Blutbild"), pdf = Data("%PDF".utf8)
        try store.add(pdf, as: new.id)
        #expect(try Data(contentsOf: store.url(new.id)) == pdf)
        #expect(store.unlisted(in: [new]).isEmpty)
        try store.remove(new.id); try store.remove(new.id)
        #expect(!FileManager.default.fileExists(atPath: store.url(new.id).path))
        try store.erase(); try store.erase()
    }

    /// Endet die App zwischen Datei und Eintrag oder ist die Liste beschädigt, kommen die Dateien zurück statt zu verschwinden.
    @Test func dateiOhneEintragKommtZurueck() throws {
        defer { clean() }
        let known = document("Blutbild"), lost = UUID()
        try store.add(Data("a".utf8), as: known.id); try store.add(Data("b".utf8), as: lost)
        // Was nicht von hier stammt, bleibt unberührt.
        try Data("c".utf8).write(to: store.folder.appendingPathComponent("fremd.pdf"))
        var own = UserCollections(); own.documents = [known]
        var data = UserData(own: own)
        let found = store.unlisted(in: data.own.documents, now: start)
        #expect(found.map(\.id) == [lost] && found[0].day == nil && found[0].pages == nil && found[0].added == start)
        data.recover(found); data.recover(found)
        #expect(data.own.documents.map(\.id) == [known.id, lost])
        #expect(FileManager.default.fileExists(atPath: store.url(lost).path))
    }

    /// Eine beschädigte Liste räumt keine Datei weg, auch nicht beim übernächsten Start.
    @Test func beschaedigteListeLoeschtKeineDatei() throws {
        defer { clean() }
        let new = document("Blutbild")
        var data = UserData(); data.change(\.documents) { $0 = [new] }
        try store.add(Data("a".utf8), as: new.id)
        var first = files(); try first.save(data)
        try Data("kaputt".utf8).write(to: home.appendingPathComponent("eigene/dokumente.json"))
        var second = files()
        #expect(throws: FileStore.LoadProblem.self) { try second.load() }
        var third = files()
        let read = try third.load()
        #expect(read.documents.isEmpty && store.unlisted(in: read.documents).map(\.id) == [new.id])
    }

    /// Wiedergefundenes gehört zu den eigenen Daten, auch wenn gerade die Beispieldaten zu sehen sind.
    @Test func wiedergefundenesLandetNichtImBeispiel() {
        var own = UserCollections(); own.settings.demoMode = true
        var data = UserData(own: own)
        data.recover([document("Blutbild")])
        #expect(data.own.documents.count == 1 && data.shown.documents.isEmpty)
    }

    /// Dateien aus der Zeit davor haben keine Dokumente, und eine Art aus einer neueren Fassung macht die Liste nicht unlesbar.
    @Test func alteUndNeuereDateien() throws {
        defer { clean() }
        var store = files(), data = UserData(); data.change(\.labResults) { $0 = [LabResult(markerID: "ldl", day: lastDay, value: 99, unit: "mg/dl")] }
        try store.save(data)
        try FileManager.default.removeItem(at: home.appendingPathComponent("eigene/dokumente.json"))
        var again = files()
        let read = try again.load()
        #expect(read.documents.isEmpty && read.labResults.count == 1)

        let json = try String(decoding: JSONEncoder().encode([document("Blutbild")]), as: UTF8.self).replacingOccurrences(of: "\"blood\"", with: "\"rezept\"")
        #expect(try JSONDecoder().decode([HealthDocument].self, from: Data(json.utf8)).map(\.kind) == [.other])
    }

    @Test func monate() {
        let march = DayKey(year: 2026, month: 3, day: 9), all = [document("a", march.adding(-20)), document("b", march), document("c", march.adding(3))]
        let months = DocumentMonth.all(all)
        #expect(months.map(\.first) == [DayKey(year: 2026, month: 3, day: 1), DayKey(year: 2026, month: 2, day: 1)])
        #expect(months.map { $0.documents.map(\.title) } == [["c", "b"], ["a"]])
        // Ohne Datum zählt, wann es dazukam. Behauptet wird es nicht.
        #expect(document("d").sortDay == DayKey(start) && document("d").day == nil)
    }

    @Test func namenImExport() {
        let day = DayKey(year: 2026, month: 2, day: 3)
        let all = [document("Blutbild", day), document("blutbild", day), document("A/B: \u{7}C", day), document("  ", nil), document(String(repeating: "x", count: 300))]
        let names = all.exportNames
        #expect(all.map { names[$0.id] } == ["2026-02-03 Blutbild.pdf", "2026-02-03 blutbild 2.pdf", "2026-02-03 AB C.pdf", "Dokument.pdf", String(repeating: "x", count: 80) + ".pdf"])
    }

    @Test func dieselbeDateiWirdErkannt() {
        let all = [document("Scan"), document("Blutbild", checksum: "abc")]
        #expect(all.twin(of: "abc")?.title == "Blutbild" && all.twin(of: "abd") == nil && all.twin(of: nil) == nil)
    }

    /// Im Beispiel gibt es Dokumente, in den eigenen Daten kommen sie nie an.
    @Test func beispielBleibtBeispiel() {
        var data = UserData(); data.change(\.settings) { $0.demoMode = true }
        data.show(sample: UserCollections(demo: DemoData.make(days: 20, now: at(lastDay, 19), calendar: berlin)), for: lastDay)
        #expect(data.shown.documents.count == 3 && Set(data.shown.documents.map(\.id)).count == 3 && data.own.documents.isEmpty)
        data.change(\.documents) { $0.append(document("Neu")) }
        #expect(data.own.documents.isEmpty)
    }
}
