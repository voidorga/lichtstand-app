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

    // MARK: Trainingsfotos

    /// Wird mitten im Sichern alles gelöscht, darf das späte Foto den Ordner der Art nicht wieder anlegen. Er hätte sein Merkmal für die Gerätesicherung nicht.
    @Test func spaetesFotoLegtNichtsNeuAn() throws {
        defer { clean() }
        let owner = UUID(), kind = PhotoKind.training
        #expect(throws: (any Error).self) { try store.makePlace(of: owner, kind) }
        #expect(!FileManager.default.fileExists(atPath: store.folder.path))
        try store.add(photo(), to: owner, kind, date: start)
        // Ein schon vorhandener Ordner ist kein Fehler, eine Datei an seiner Stelle schon.
        let place = try store.makePlace(of: owner, kind), blocked = UUID()
        #expect(try store.photos(of: owner, kind).first?.url.deletingLastPathComponent().path == place.path)
        try Data().write(to: place.deletingLastPathComponent().appendingPathComponent(blocked.uuidString))
        #expect(throws: (any Error).self) { try store.add(photo(), to: blocked, kind, date: start) }
    }

    @Test func hoechstensZehnJeTraining() throws {
        defer { clean() }
        let owner = UUID(), second = UUID()
        for n in 0..<10 { try store.add(photo(), to: owner, .training, date: start.addingTimeInterval(Double(n))) }
        #expect(throws: PhotoStore.Problem.full) { try store.add(photo(), to: owner, .training, date: start) }
        try store.add(photo(2048, 1536), to: second, .training, date: start)
        try store.remove(try #require(try store.photos(of: owner, .training).first))
        try store.add(photo(), to: owner, .training, date: start)
        #expect(try store.photos(of: owner, .training).count == 10 && store.photos(of: second, .training).count == 1)
    }

    /// „Alle Trainingsfotos löschen“ trifft auch Fotos ohne Training, aber nichts anderes.
    @Test func eineArtLoeschen() throws {
        defer { clean() }
        #expect(try store.usage(.training) == PhotoUsage())
        try store.removeAll(.training)
        let first = UUID(), second = UUID(), size = jpeg().count
        for owner in [first, first, second] { try store.add(photo(), to: owner, .training, date: start) }
        let portrait = try store.add(photo(), to: first, .profile, date: start)
        #expect(try store.usage(.training) == PhotoUsage(photos: 3, owners: 2, bytes: 3 * size))
        // Ein leerer Ordner zählt nicht als Training mit Fotos.
        for photo in try store.photos(of: second, .training) { try store.remove(photo) }
        #expect(try store.usage(.training) == PhotoUsage(photos: 2, owners: 1, bytes: 2 * size))
        try store.removeAll(.training)
        #expect(try store.usage(.training) == PhotoUsage() && store.photos(of: first, .profile) == [portrait])
        #expect(FileManager.default.fileExists(atPath: store.folder.appendingPathComponent("training").path))
    }

    @Test func namenImExport() throws {
        defer { clean() }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let owner = UUID(), second = UUID()                 // start: 15. Januar 2027, 8 Uhr
        let one = try store.add(photo(), to: owner, .training, date: start), two = try store.add(photo(), to: second, .training, date: start.addingTimeInterval(20))
        let late = try store.add(photo(), to: owner, .training, date: start.addingTimeInterval(3 * 3600 + 5 * 60))
        try store.add(photo(), to: owner, .profile, date: start)
        let files = try store.exportFiles(.training, name: "Training", calendar: calendar)
        #expect(files == ["Training 2027-01-15 08-00.jpg": one.url, "Training 2027-01-15 08-00 (2).jpg": two.url, "Training 2027-01-15 11-05.jpg": late.url])
    }

    // MARK: Geteilte Bilder

    private func chunk(_ name: String, _ content: [UInt8]) -> [UInt8] { [0, 0, UInt8(content.count >> 8), UInt8(content.count & 0xFF)] + Array(name.utf8) + content + [1, 2, 3, 4] }
    private func png(_ width: Int = 1080, _ height: Int = 1920, extra: [UInt8] = [], tail: [UInt8] = []) -> Data {
        let size: [UInt8] = [0, 0, UInt8(width >> 8), UInt8(width & 0xFF), 0, 0, UInt8(height >> 8), UInt8(height & 0xFF), 8, 6, 0, 0, 0]
        let parts: [[UInt8]] = [[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], chunk("IHDR", size), chunk("sRGB", [0]), extra, chunk("IDAT", [7, 8, 9]), chunk("IEND", []), tail]
        return Data(parts.flatMap { $0 })
    }

    @Test func pngOhneAngaben() throws {
        let hidden: [UInt8] = ["tEXt", "iTXt", "eXIf", "tIME", "zTXt"].flatMap { chunk($0, Array("GPS".utf8)) }
        let clean = try #require(CleanPhoto(png: png(extra: hidden, tail: Array("GPS".utf8))))
        #expect(clean.data == png() && clean.isPNG && clean.width == 1080 && clean.height == 1920)
        #expect(CleanPhoto(png: jpeg()) == nil && CleanPhoto(png()) == nil && CleanPhoto(png: png(0, 5)) == nil)
        for count in 0..<png().count { #expect(CleanPhoto(png: png().prefix(count)) == nil, "Nach \(count) Bytes abgeschnitten") }
    }

    /// Geteiltes liegt bei den Fotos des Trainings, nimmt ihnen keinen Platz und geht mit ihnen.
    @Test func geteiltesLiegtDaneben() throws {
        defer { clean() }
        let owner = UUID(), clear = try #require(CleanPhoto(png: png()))
        for n in 0..<10 { try store.add(photo(), to: owner, .training, date: start.addingTimeInterval(Double(n))) }
        let first = try store.addShared(photo(1080, 1920), to: owner, .training, date: start.addingTimeInterval(60))
        let second = try store.addShared(clear, to: owner, .training, date: start.addingTimeInterval(120))
        #expect(first.isShared && first.url.pathExtension == "jpg" && second.url.pathExtension == "png")
        #expect(try store.photos(of: owner, .training).filter(\.isShared) == [first, second])
        #expect(throws: PhotoStore.Problem.full) { try store.add(photo(), to: owner, .training, date: start) }
        // Dasselbe Bild noch einmal geteilt ist kein zweites, es rückt nur nach vorn.
        let again = try store.addShared(photo(1080, 1920), to: owner, .training, date: start.addingTimeInterval(180))
        #expect(again.id == first.id && again.date == start.addingTimeInterval(180))
        #expect(try store.photos(of: owner, .training).filter(\.isShared) == [second, again])
        #expect(try store.addShared(photo(1080, 1920), to: owner, .training, date: start.addingTimeInterval(180)) == again)
        let usage = try store.usage(.training)
        #expect(usage.photos == 10 && usage.shared == 2 && usage.owners == 1 && usage.named == "10 Fotos und 2 geteilte Bilder")
        #expect(PhotoUsage(photos: 1).named == "1 Foto" && PhotoUsage(shared: 1).named == "1 geteiltes Bild")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let files = try store.exportFiles(.training, name: "Training", calendar: calendar)
        #expect(files["Training 2027-01-15 08-02.png"] == second.url && files.count == 12)
        try store.removeAll(of: owner, .training)
        #expect(try store.photos(of: owner, .training).isEmpty)
    }

    @Test func geteiltesVerschwindetNieVonSelbst() throws {
        defer { clean() }
        let owner = UUID(), own = try store.add(photo(), to: owner, .training, date: start)
        for n in 0..<12 { try store.addShared(photo(600 + n, 400), to: owner, .training, date: start.addingTimeInterval(Double(n + 1))) }
        let all = try store.photos(of: owner, .training), shared = all.filter(\.isShared)
        #expect(all.first == own && shared.count == 12 && shared.first?.date == start.addingTimeInterval(1))
        #expect(throws: PhotoStore.Problem.self) { try store.addShared(photo(2049, 10), to: owner, .training, date: start) }
        // Ein PNG ist immer ein geteiltes Bild, nie ein Foto.
        let clear = try #require(CleanPhoto(png: png()))
        #expect(throws: PhotoStore.Problem.self) { try store.add(clear, to: owner, .training, date: start) }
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

    /// Aus ist der Standard, und die Wahl übersteht „Alle Trainingsfotos löschen“.
    @Test func trainingsfotosOhneSicherung() throws {
        defer { clean() }
        #expect(!store.isBackedUp(.training))
        try store.add(photo(), to: UUID(), .training, date: start)
        #expect(!store.isBackedUp(.training))
        try store.setBackup(true, for: .training); try store.removeAll(.training)
        try store.add(photo(), to: UUID(), .training, date: start)
        #expect(store.isBackedUp(.training))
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
