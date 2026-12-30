import Foundation
import Testing
@testable import LichtstandKit

/// Der eine Speicher für Fotos: Nichts trägt noch seinen Ort, nichts geht still verloren, und jede Art bleibt für sich.
@Suite struct FotospeicherTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let home = FileManager.default.temporaryDirectory.appendingPathComponent("fotos-\(UUID().uuidString)", isDirectory: true)
    private var store: PhotoStore { PhotoStore(folder: home.appendingPathComponent("fotos", isDirectory: true)) }
    /// Eine zweite Art mit eigener Größe und ohne Gerätesicherung.
    private let other = PhotoKind(folder: "probe", longestSide: 2048, isBackedUp: false)
    private func clean() { try? FileManager.default.removeItem(at: home) }

    private func part(_ mark: UInt8, _ content: [UInt8]) -> [UInt8] { [0xFF, mark, UInt8((content.count + 2) >> 8), UInt8((content.count + 2) & 0xFF)] + content }
    private var head: [UInt8] { part(0xE0, Array("JFIF\0".utf8) + [1, 1, 0, 0, 1, 0, 1, 0, 0]) }
    private func frame(_ width: Int, _ height: Int) -> [UInt8] {
        part(0xC0, [8, UInt8(height >> 8), UInt8(height & 0xFF), UInt8(width >> 8), UInt8(width & 0xFF), 1, 1, 0x11, 0])
    }
    /// Bilddaten mit den beiden Folgen, die wie eine Marke aussehen und keine sind.
    private let scan: [UInt8] = [7, 0xFF, 0, 8, 0xFF, 0xD3, 9]
    private func jpeg(_ width: Int = 600, _ height: Int = 400, extra: [UInt8] = [], tail: [UInt8] = []) -> Data {
        let parts: [[UInt8]] = [[0xFF, 0xD8], head, extra, part(0xDB, [0, 1]), frame(width, height), part(0xDA, [1, 1, 0, 0, 63, 0]), scan, [0xFF, 0xD9], tail]
        return Data(parts.flatMap { $0 })
    }
    private func photo(_ width: Int = 600, _ height: Int = 400) throws -> CleanPhoto { try #require(CleanPhoto(jpeg(width, height))) }

    @Test func ortUndAufnahmedatenFallenWeg() throws {
        let texts: [(UInt8, String)] = [(0xE1, "Exif\0\0GPSLatitude 52.5"), (0xE1, "http://ns.adobe.com/xap/1.0/\0GPS"), (0xED, "Photoshop 3.0 GPS"),
                                        (0xE2, "MPF\0GPS"), (0xFE, "GPS im Kommentar"), (0xE0, "JFXX\0GPS Vorschau")]
        let hidden: [UInt8] = texts.flatMap { mark, text in part(mark, Array(text.utf8)) }
        let dirty = jpeg(extra: hidden, tail: Array("GPS hinter dem Ende".utf8)), mark = Data("GPS".utf8)
        #expect(dirty.range(of: mark) != nil)
        let clean = try #require(CleanPhoto(dirty))
        #expect(clean.data.range(of: mark) == nil && clean.data.range(of: Data("Exif".utf8)) == nil)
        // Übrig bleibt genau das Bild, als hätte nie etwas darin gestanden.
        #expect(clean.data == jpeg() && clean.width == 600 && clean.height == 400)
        #expect(CleanPhoto(clean.data) == clean)
    }

    @Test func farbprofilBleibt() throws {
        let profile: [UInt8] = part(0xE2, Array("ICC_PROFILE\0".utf8) + [1, 1, 5, 6])
        #expect(try #require(CleanPhoto(jpeg(extra: profile))).data == jpeg(extra: profile))
    }

    /// Mehrere Durchgänge mit Tabellen dazwischen, wie in einem progressiven JPEG.
    @Test func mehrereDurchgaenge() throws {
        let more: [[UInt8]] = [part(0xC4, [0, 1]), part(0xE1, Array("Exif".utf8)), part(0xDA, [1, 1, 0, 0, 63, 0]), scan, [0xFF, 0xD9]]
        let data = Data(jpeg().dropLast(2)) + Data(more.flatMap { $0 }), clean = try #require(CleanPhoto(data))
        #expect(clean.data.count == data.count - 8 && clean.data.range(of: Data("Exif".utf8)) == nil)
    }

    @Test func kaputtesWirdAbgelehnt() {
        let whole = jpeg()
        for count in 0..<whole.count { #expect(CleanPhoto(whole.prefix(count)) == nil, "Nach \(count) Bytes abgeschnitten") }
        #expect(CleanPhoto(Data("Das ist kein Bild.".utf8)) == nil && CleanPhoto(jpeg(0, 400)) == nil)
        #expect(CleanPhoto(Data([0xFF, 0xD8, 0xFF, 0xD9])) == nil)
    }

    @Test func mehrereJeKennungNachZeit() throws {
        defer { clean() }
        let training = UUID(), next = UUID()
        #expect(try store.photos(of: training, other).isEmpty)
        let late = try store.add(photo(), to: training, other, date: start.addingTimeInterval(60)), early = try store.add(photo(), to: training, other, date: start)
        let foreign = try store.add(photo(), to: next, other, date: start)
        #expect(try store.photos(of: training, other) == [early, late])
        #expect(try store.photos(of: next, other) == [foreign] && store.photos(of: training, .profile).isEmpty)
        #expect(early.date == start && early.id != late.id)
        #expect(try Data(contentsOf: early.url) == jpeg())
        try store.remove(early); try store.remove(early)
        #expect(try store.photos(of: training, other) == [late])
        try store.removeAll(of: training, other); try store.removeAll(of: training, other)
        #expect(try store.photos(of: training, other).isEmpty && store.photos(of: next, other) == [foreign])
    }

    @Test func ungewoehnlicheZeiten() throws {
        defer { clean() }
        let owner = UUID()
        let old = try store.add(photo(), to: owner, other, date: .distantPast), new = try store.add(photo(), to: owner, other, date: .distantFuture)
        #expect(try store.photos(of: owner, other) == [old, new])
    }

    @Test func groesseJeArt() throws {
        defer { clean() }
        let owner = UUID()
        #expect(throws: PhotoStore.Problem.self) { try store.add(photo(1025, 400), to: owner, .profile, date: start) }
        #expect(throws: PhotoStore.Problem.self) { try store.add(photo(400, 1025), to: owner, .profile, date: start) }
        #expect(try store.photos(of: owner, .profile).isEmpty)
        try store.add(photo(1024, 1024), to: owner, .profile, date: start)
        try store.add(photo(1025, 400), to: owner, other, date: start)
        #expect(try store.photos(of: owner, .profile).count == 1 && store.photos(of: owner, other).count == 1)
    }

    /// Auch wenn die Uhr inzwischen zurückgestellt ist, gilt das neue.
    @Test func ersetzen() throws {
        defer { clean() }
        let owner = UUID()
        try store.replace(with: photo(600, 400), for: owner, .profile, date: start)
        let new = try store.replace(with: photo(300, 300), for: owner, .profile, date: start.addingTimeInterval(-86_400))
        #expect(try store.photos(of: owner, .profile) == [new] && new.date > start)
        #expect(try Data(contentsOf: new.url) == jpeg(300, 300))
    }

    /// Passt das neue nicht, bleibt das bisherige.
    @Test func gescheitertesErsetzenBehaeltDasAlte() throws {
        defer { clean() }
        let owner = UUID(), old = try store.replace(with: photo(), for: owner, .profile, date: start)
        #expect(throws: PhotoStore.Problem.self) { try store.replace(with: photo(2000, 2000), for: owner, .profile, date: start) }
        #expect(try store.photos(of: owner, .profile) == [old])
    }

    @Test func fremdeDateienBleiben() throws {
        defer { clean() }
        let owner = UUID(), own = try store.add(photo(), to: owner, .profile, date: start)
        let foreign = own.url.deletingLastPathComponent().appendingPathComponent("notiz.jpg")
        try Data("x".utf8).write(to: foreign)
        #expect(try store.photos(of: owner, .profile) == [own])
        try store.replace(with: photo(), for: owner, .profile, date: start)
        #expect(FileManager.default.fileExists(atPath: foreign.path))
    }

    @Test func allesLoeschen() throws {
        defer { clean() }
        let owner = UUID()
        try store.add(photo(), to: owner, .profile, date: start); try store.add(photo(), to: owner, other, date: start)
        try store.setBackup(true, for: other)
        #expect(try store.photos(of: owner, other).count == 1)
        try store.erase(); try store.erase()
        #expect(try store.photos(of: owner, .profile).isEmpty && store.photos(of: owner, other).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.folder.path))
    }

    /// Endet die App beim Anlegen einer Art ohne Sicherung, bleibt nur der Entwurf liegen. Der nächste Versuch räumt ihn weg und markiert den richtigen Ordner.
    @Test func abbruchBeimAnlegen() throws {
        defer { clean() }
        let owner = UUID(), draft = store.draft(of: other), place = store.folder.appendingPathComponent("probe")
        try FileManager.default.createDirectory(at: draft, withIntermediateDirectories: true)
        #expect(try store.photos(of: owner, other).isEmpty && !FileManager.default.fileExists(atPath: place.path))
        try store.add(photo(), to: owner, other, date: start)
        #expect(try store.photos(of: owner, other).count == 1 && !FileManager.default.fileExists(atPath: draft.path))
        #if canImport(Darwin)
        #expect(!store.isBackedUp(other))
        #endif
    }

    /// Lässt sich der Ordner nicht fertig anlegen, steht an seinem Platz nichts, das der nächste Versuch für fertig hielte.
    @Test func gescheitertesAnlegenHinterlaesstNichts() throws {
        defer { clean() }
        let place = store.folder.appendingPathComponent("probe")
        try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        try Data().write(to: store.draft(of: other))      // An der Stelle des Entwurfs liegt eine Datei.
        #expect(throws: (any Error).self) { try store.add(photo(), to: UUID(), other, date: start) }
        #expect(!FileManager.default.fileExists(atPath: place.path))
        try store.add(photo(), to: UUID(), other, date: start)
        #expect(FileManager.default.fileExists(atPath: place.path))
    }

    #if canImport(Darwin)
    /// Unter Linux gibt es das Merkmal nicht, dort prüft es die Ansicht `fotomappe` im Simulator.
    @Test func sicherungJeArt() throws {
        defer { clean() }
        let owner = UUID()
        try store.add(photo(), to: owner, .profile, date: start); try store.add(photo(), to: owner, other, date: start)
        #expect(store.isBackedUp(.profile) && !store.isBackedUp(other))
        try store.setBackup(true, for: other)
        try store.add(photo(), to: owner, other, date: start)
        #expect(store.isBackedUp(other))
        try store.setBackup(false, for: other)
        #expect(!store.isBackedUp(other) && store.isBackedUp(.profile))
    }
    #endif

    // MARK: Ausschnitt

    @Test func ausschnittFuelltDenKreis() throws {
        var crop = try #require(PhotoCrop(width: 4000, height: 3000))
        #expect(crop.side == 3000 && crop.left == 500 && crop.top == 0)
        crop.move(right: 10, down: 10)
        #expect(crop.left == 0 && crop.top == 0)
        crop.move(right: -10, down: -10)
        #expect(crop.left == 1000 && crop.top == 0)
        crop.magnify(by: 2)
        #expect(crop.side == 1500 && crop.left == 1750 && crop.top == 750)
        crop.move(right: -0.5, down: 0.5)
        #expect(crop.left == 2500 && crop.top == 0)
        // Beim Verkleinern rutscht der Ausschnitt zurück ins Bild.
        crop.magnify(by: 0.001)
        #expect(crop.zoom == 1 && crop.left == 1000 && crop.top == 0)
        crop.magnify(by: 1000)
        #expect(crop.zoom == 5 && crop.side == 600)
    }

    @Test func ausschnittSeltenerFotos() throws {
        let tiny = try #require(PhotoCrop(width: 40, height: 60))
        #expect(tiny.largestZoom == 1 && tiny.magnified(by: 3) == tiny && tiny.moved(right: 0.5, down: 0) == tiny)
        let wide = try #require(PhotoCrop(width: 8192, height: 500)).moved(right: -100, down: 0)
        #expect(wide.side == 500 && wide.left == 7692)
        #expect(wide.moved(right: .nan, down: 0) == wide && wide.magnified(by: 0) == wide && wide.magnified(by: .infinity) == wide)
        #expect(PhotoCrop(width: 0, height: 10) == nil && PhotoCrop(width: .nan, height: 10) == nil)
    }

    @Test func arbeitsgroesse() {
        func side(_ width: Double, _ height: Double) -> Double { PhotoCrop.workingSide(width: width, height: height, target: 1024) }
        #expect(side(4032, 3024) == 3072 && side(12_000, 9000) == 3072 && side(800, 600) == 800)
        // Panorama: Die kurze Seite behält genug Pixel, mehr als 8.192 werden es nie.
        #expect(side(16_000, 3900) == 4201 && side(30_000, 1000) == 8192 && side(0, 0) == 1024)
    }
}
