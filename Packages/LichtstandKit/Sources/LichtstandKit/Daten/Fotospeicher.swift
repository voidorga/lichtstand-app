import Foundation

/// Wofür ein Foto da ist. Größe und Gerätesicherung hängen daran. Eine weitere Art ist eine weitere Zeile hier.
public struct PhotoKind: Sendable, Hashable {
    /// Ordner dieser Art. Er steht auf den iPhones und darf sich nie ändern.
    let folder: String
    /// Längere Kante in Pixeln. Größeres nimmt der Speicher nicht an.
    public let longestSide: Int
    /// Ob neue Ordner dieser Art in die Gerätesicherung kommen, bis `PhotoStore.setBackup` etwas anderes sagt.
    let isBackedUp: Bool
    /// So viele nimmt eine Kennung höchstens auf. `nil`: ohne Grenze. Geteilte Bilder zählen nicht dazu.
    public internal(set) var most: Int?

    public static let profile = PhotoKind(folder: "profil", longestSide: 1024, isBackedUp: true)
    /// Fotos aus einem Krafttraining, die Kennung ist die des Trainings. In die Gerätesicherung kommen sie nur, wenn die Person es einschaltet.
    public static let training = PhotoKind(folder: "training", longestSide: 2048, isBackedUp: false, most: 10)
    #if DEBUG
    /// Nur für die Probe im Simulator: eine Art, die nicht in die Gerätesicherung gehört.
    public static let probe = PhotoKind(folder: "probe", longestSide: 1024, isBackedUp: false)
    #endif
}

/// Ein JPEG oder PNG, das nur noch das Bild enthält. Ort, Kameradaten, Vorschaubilder, Kommentare und alles hinter dem Ende sind weg.
/// `PhotoStore` nimmt nur diesen Typ, deshalb kann kein Weg ein Foto mit seinem Ort ablegen.
public struct CleanPhoto: Sendable, Equatable {
    public let data: Data, width: Int, height: Int
    /// Ein PNG kann durchsichtig sein. So entsteht nur ein geteiltes Bild ohne Foto.
    public let isPNG: Bool

    /// `nil`: kein vollständiges JPEG.
    public init?(_ jpeg: Data) {
        let bytes = [UInt8](jpeg)
        guard bytes.count > 3, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var clean = Data([0xFF, 0xD8]), place = 2, size: (width: Int, height: Int)?, hasPicture = false
        while place + 1 < bytes.count {
            guard bytes[place] == 0xFF else { return nil }
            let mark = bytes[place + 1]
            if mark == 0xFF { place += 1; continue }      // Füllbyte
            if mark == 0xD9 {
                guard hasPicture, let size, size.width > 0, size.height > 0 else { return nil }
                clean.append(contentsOf: [0xFF, 0xD9])
                data = clean; width = size.width; height = size.height; isPNG = false
                return
            }
            guard place + 3 < bytes.count else { return nil }
            let length = Self.number(bytes, at: place + 2), end = place + 2 + length
            guard length >= 2, end <= bytes.count else { return nil }
            if Self.isFrame(mark) {
                guard length >= 7 else { return nil }
                size = (Self.number(bytes, at: place + 7), Self.number(bytes, at: place + 5))
            }
            if Self.isNeeded(mark, bytes[(place + 4)..<end]) { clean.append(contentsOf: bytes[place..<end]) }
            place = end
            guard mark == 0xDA else { continue }
            // Hinter diesem Abschnitt stehen die Bilddaten selbst, bis zur nächsten echten Marke.
            while place + 1 < bytes.count, bytes[place] != 0xFF || Self.isInsidePicture(bytes[place + 1]) { place += 1 }
            clean.append(contentsOf: bytes[end..<place])
            hasPicture = true
        }
        return nil
    }

    /// Dasselbe für ein PNG. `nil`: keins oder unvollständig.
    public init?(png: Data) {
        let bytes = [UInt8](png), sign: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard bytes.starts(with: sign) else { return nil }
        var clean = Data(sign), place = sign.count, size: (width: Int, height: Int)?, hasPicture = false
        // Jeder Abschnitt: vier Bytes Länge, vier Bytes Name, Inhalt, vier Bytes Prüfsumme.
        while place + 12 <= bytes.count {
            let length = Self.number(bytes, at: place) << 16 | Self.number(bytes, at: place + 2), end = place + 12 + length
            guard end <= bytes.count else { return nil }
            let name = String(decoding: bytes[(place + 4)..<(place + 8)], as: UTF8.self)
            if name == "IHDR" {
                guard length == 13, size == nil else { return nil }
                size = (Self.number(bytes, at: place + 8) << 16 | Self.number(bytes, at: place + 10), Self.number(bytes, at: place + 12) << 16 | Self.number(bytes, at: place + 14))
            }
            if Self.pngParts.contains(name) { clean.append(contentsOf: bytes[place..<end]) }
            if name == "IDAT" { hasPicture = true }
            if name == "IEND" {
                guard hasPicture, let size, size.width > 0, size.height > 0 else { return nil }
                data = clean; width = size.width; height = size.height; isPNG = true
                return
            }
            place = end
        }
        return nil
    }
    /// Bild, Farben und Durchsichtigkeit. Texte, Zeiten und Aufnahmedaten stehen nicht darin.
    private static let pngParts: Set = ["IHDR", "PLTE", "tRNS", "IDAT", "IEND", "sRGB", "iCCP", "gAMA", "cHRM"]

    private static func number(_ bytes: [UInt8], at place: Int) -> Int { Int(bytes[place]) << 8 | Int(bytes[place + 1]) }
    private static func isInsidePicture(_ mark: UInt8) -> Bool { mark == 0 || (0xD0...0xD7).contains(mark) }
    private static func isFrame(_ mark: UInt8) -> Bool { (0xC0...0xCF).contains(mark) && ![0xC4, 0xC8, 0xCC].contains(mark) }

    /// Nur, was zum Zeichnen nötig ist: Tabellen, Maße, Kopf ohne Vorschaubild und das Farbprofil. Was hier nicht steht, fällt weg.
    private static func isNeeded(_ mark: UInt8, _ content: ArraySlice<UInt8>) -> Bool {
        switch mark {
        case 0xC0...0xCF, 0xDA...0xDD: true
        case 0xE0: content.count == 14 && content.starts(with: "JFIF\0".utf8)
        case 0xE2: content.starts(with: "ICC_PROFILE\0".utf8)
        default: false
        }
    }
}

/// Ein abgelegtes Foto. Kennung und Zeit stehen im Dateinamen, eine Liste daneben gibt es nicht.
public struct StoredPhoto: Sendable, Identifiable, Hashable {
    public let id: UUID, date: Date, url: URL
    /// Kein aufgenommenes Foto, sondern ein Bild, das die Person mit Text darüber geteilt hat.
    public var isShared = false
}

/// Was eine Art auf dem iPhone belegt.
public struct PhotoUsage: Sendable, Equatable {
    /// `photos` ohne die geteilten Bilder, die stehen in `shared`. `owners`: zu wie vielen Kennungen mindestens eins von beiden da ist. `bytes`: alles zusammen.
    public let photos: Int, shared: Int, owners: Int, bytes: Int
    public init(photos: Int = 0, shared: Int = 0, owners: Int = 0, bytes: Int = 0) { self.photos = photos; self.shared = shared; self.owners = owners; self.bytes = bytes }

    public var all: Int { photos + shared }
    /// „12 Fotos und 3 geteilte Bilder“. Was es nicht gibt, fehlt.
    public var named: String {
        let parts: [String?] = [photos > 0 ? "\(photos) \(photos == 1 ? "Foto" : "Fotos")" : nil, shared > 0 ? "\(shared) \(shared == 1 ? "geteiltes Bild" : "geteilte Bilder")" : nil]
        return parts.compactMap { $0 }.joined(separator: " und ")
    }
}

/// Einziger Speicher für Fotos: `<Art>/<Kennung, zu der es gehört>/<Zeit>-<Kennung des Fotos>.jpg`.
/// Ein geteiltes Bild liegt daneben und heißt am Ende `-geteilt.jpg` oder `-geteilt.png`. So gelten Löschen, Gerätesicherung und Export auch dafür.
///
/// Der Dateiname ist der Eintrag. So können Datei und Liste nie auseinanderlaufen, und ein Foto verschwindet nur, wenn es jemand löscht.
/// Fremde Dateien darin bleiben unberührt und erscheinen nirgends.
public struct PhotoStore: Sendable {
    public enum Problem: Error { case tooLarge, notExcluded, full }

    public let folder: URL
    public init(folder: URL) { self.folder = folder }

    /// Älteste zuerst.
    public func photos(of owner: UUID, _ kind: PhotoKind) throws -> [StoredPhoto] {
        let place = self.place(of: owner, kind)
        guard FileManager.default.fileExists(atPath: place.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: place.path).compactMap { Self.photo($0, in: place) }
            .sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
    }

    @discardableResult public func add(_ photo: CleanPhoto, to owner: UUID, _ kind: PhotoKind, date: Date) throws -> StoredPhoto {
        guard max(photo.width, photo.height) <= kind.longestSide, !photo.isPNG else { throw Problem.tooLarge }
        if let most = kind.most, try photos(of: owner, kind).filter({ !$0.isShared }).count >= most { throw Problem.full }
        try prepare(kind)
        let place = try makePlace(of: owner, kind)
        let stored = Self.stored(UUID(), milliseconds: Self.milliseconds(date), in: place)
        try photo.data.write(to: stored.url, options: Self.options)
        return stored
    }

    /// Ein geteiltes Bild. Dasselbe noch einmal geteilt liegt nur einmal da. Es bekommt dann die neue Zeit. Zählt nicht zu `most`, und keins verschwindet von selbst.
    @discardableResult public func addShared(_ picture: CleanPhoto, to owner: UUID, _ kind: PhotoKind, date: Date) throws -> StoredPhoto {
        guard max(picture.width, picture.height) <= kind.longestSide else { throw Problem.tooLarge }
        let old = try photos(of: owner, kind).filter(\.isShared)
        // Die Größe zuerst: So liest es fast nie eine Datei ganz.
        func isSame(_ photo: StoredPhoto) -> Bool {
            (try? photo.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize == picture.data.count && (try? Data(contentsOf: photo.url)) == picture.data
        }
        if let same = old.last(where: isSame) {
            let new = Self.stored(same.id, milliseconds: Self.milliseconds(date), isShared: true, isPNG: picture.isPNG, in: same.url.deletingLastPathComponent())
            if new.url.lastPathComponent != same.url.lastPathComponent { try FileManager.default.moveItem(at: same.url, to: new.url) }
            return new
        }
        try prepare(kind)
        let place = try makePlace(of: owner, kind), stored = Self.stored(UUID(), milliseconds: Self.milliseconds(date), isShared: true, isPNG: picture.isPNG, in: place)
        try picture.data.write(to: stored.url, options: Self.options)
        return stored
    }

    /// Ordner einer Kennung. Der Ordner der Art muss schon da sein: Löscht jemand in genau diesem Moment alles, scheitert das Foto, statt ihn ohne sein
    /// Merkmal für die Gerätesicherung neu anzulegen.
    func makePlace(of owner: UUID, _ kind: PhotoKind) throws -> URL {
        let place = self.place(of: owner, kind)
        do { try FileManager.default.createDirectory(at: place, withIntermediateDirectories: false, attributes: Self.attributes) } catch {
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: place.path, isDirectory: &isFolder), isFolder.boolValue else { throw error }
        }
        return place
    }

    /// Für Arten mit nur einem Foto. Zuerst liegt das neue da, dann gehen die alten: Reicht der Platz nicht, bleibt das bisherige.
    @discardableResult public func replace(with photo: CleanPhoto, for owner: UUID, _ kind: PhotoKind, date: Date) throws -> StoredPhoto {
        let old = try photos(of: owner, kind)
        // Auch mit zurückgestellter Uhr ist das neue das jüngste.
        let new = try add(photo, to: owner, kind, date: max(date, old.last?.date.addingTimeInterval(0.002) ?? date))
        for photo in old { try? remove(photo) }
        return new
    }

    /// Fehlt die Datei schon, ist das kein Fehler.
    public func remove(_ photo: StoredPhoto) throws {
        if FileManager.default.fileExists(atPath: photo.url.path) { try FileManager.default.removeItem(at: photo.url) }
    }

    /// Alle Fotos zu einer Kennung.
    public func removeAll(of owner: UUID, _ kind: PhotoKind) throws { try Self.delete(place(of: owner, kind)) }

    /// Alle Fotos dieser Art, auch von Kennungen, die es sonst nirgends mehr gibt. Der Ordner der Art bleibt und mit ihm die Wahl zur Gerätesicherung.
    /// Lässt sich eines nicht löschen, gehen die übrigen trotzdem, danach kommt der Fehler.
    public func removeAll(_ kind: PhotoKind) throws {
        var problem: (any Error)?
        for owner in try owners(kind) { do { try removeAll(of: owner, kind) } catch { problem = error } }
        if let problem { throw problem }
    }

    /// Alle Fotos jeder Art.
    public func erase() throws { try Self.delete(folder) }

    // MARK: Übersicht

    /// Kennungen mit einem Ordner dieser Art, auch einem leeren.
    private func owners(_ kind: PhotoKind) throws -> [UUID] {
        let place = self.place(of: kind)
        guard FileManager.default.fileExists(atPath: place.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: place.path).compactMap { UUID(uuidString: $0) }
    }

    public func usage(_ kind: PhotoKind) throws -> PhotoUsage {
        var count = 0, shared = 0, filled = 0, bytes = 0
        for owner in try owners(kind) {
            let photos = try self.photos(of: owner, kind)
            let own = photos.filter { !$0.isShared }.count
            count += own; shared += photos.count - own; filled += photos.isEmpty ? 0 : 1
            for photo in photos {
                // Verschwindet eine Datei gerade, zählt sie nur nicht mehr mit.
                bytes += (try? photo.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            }
        }
        return PhotoUsage(photos: count, shared: shared, owners: filled, bytes: bytes)
    }

    /// Dateien für den Export, benannt nach ihrer Zeit: „Training 2026-12-30 17-22.jpg“, bei derselben Minute mit Nummer dahinter.
    public func exportFiles(_ kind: PhotoKind, name: String, calendar: Calendar) throws -> [String: URL] {
        var files: [String: URL] = [:]
        let all: [StoredPhoto] = try owners(kind).flatMap { try photos(of: $0, kind) }
        for photo in all.sorted(by: { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }) {
            let part = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: photo.date)
            func two(_ number: Int?) -> String { (number ?? 0) < 10 ? "0\(number ?? 0)" : "\(number ?? 0)" }
            let base = "\(name) \(part.year ?? 0)-\(two(part.month))-\(two(part.day)) \(two(part.hour))-\(two(part.minute))"
            let ending = photo.url.pathExtension
            var number = 1, title = "\(base).\(ending)"
            while files[title] != nil { number += 1; title = "\(base) (\(number)).\(ending)" }
            files[title] = photo.url
        }
        return files
    }

    // MARK: Gerätesicherung

    /// Gilt sofort für alle Fotos dieser Art, auch für die vorhandenen: Das Merkmal hängt am Ordner der Art. An der Datei ginge es bei jedem Schreiben verloren.
    public func setBackup(_ isOn: Bool, for kind: PhotoKind) throws {
        try prepare(kind)
        try Self.mark(place(of: kind), isBackedUp: isOn)
    }

    #if canImport(Darwin)
    public func isBackedUp(_ kind: PhotoKind) -> Bool {
        var place = self.place(of: kind)
        place.removeAllCachedResourceValues()
        return (try? place.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup).map { !$0 } ?? kind.isBackedUp
    }
    #endif

    /// Lässt sich eine Art nicht wie verlangt von der Sicherung ausnehmen, wird auch nichts gespeichert.
    private func prepare(_ kind: PhotoKind) throws {
        let place = self.place(of: kind)
        guard !FileManager.default.fileExists(atPath: place.path) else { return }
        guard !kind.isBackedUp else { try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true, attributes: Self.attributes); return }
        // Erst markieren, dann an seinen Platz: Endet die App dazwischen, steht dort nie ein Ordner ohne Merkmal, den der nächste Versuch für fertig hielte.
        let draft = self.draft(of: kind)
        do {
            try FileManager.default.createDirectory(at: draft, withIntermediateDirectories: true, attributes: Self.attributes)
            try Self.mark(draft, isBackedUp: false)
            try FileManager.default.moveItem(at: draft, to: place)
        } catch {
            try? FileManager.default.removeItem(at: draft)
            // Ein zweiter Aufruf zur selben Zeit war schneller. Was dort steht, ist markiert.
            guard FileManager.default.fileExists(atPath: place.path) else { throw error }
        }
    }

    private static func mark(_ place: URL, isBackedUp: Bool) throws {
        #if canImport(Darwin)
        var place = place, values = URLResourceValues()
        values.isExcludedFromBackup = !isBackedUp
        try place.setResourceValues(values)
        place.removeAllCachedResourceValues()
        guard try place.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == !isBackedUp else { throw Problem.notExcluded }
        #endif
    }

    // MARK: Namen

    private func place(of kind: PhotoKind) -> URL { folder.appendingPathComponent(kind.folder, isDirectory: true) }
    func draft(of kind: PhotoKind) -> URL { folder.appendingPathComponent(".\(kind.folder)-neu", isDirectory: true) }
    private func place(of owner: UUID, _ kind: PhotoKind) -> URL { place(of: kind).appendingPathComponent(owner.uuidString, isDirectory: true) }

    private static func milliseconds(_ date: Date) -> Int { Int(min(max(date.timeIntervalSince1970 * 1000, 0), 999_999_999_999_999).rounded()) }

    private static let sharedMark = "-geteilt"
    private static func stored(_ id: UUID, milliseconds: Int, isShared: Bool = false, isPNG: Bool = false, in place: URL) -> StoredPhoto {
        let name = "\(milliseconds)-\(id.uuidString)\(isShared ? sharedMark : "").\(isPNG ? "png" : "jpg")"
        return StoredPhoto(id: id, date: Date(timeIntervalSince1970: Double(milliseconds) / 1000), url: place.appendingPathComponent(name), isShared: isShared)
    }

    private static func photo(_ name: String, in place: URL) -> StoredPhoto? {
        let parts = name.split(separator: "-", maxSplits: 1)
        guard parts.count == 2, let milliseconds = Int(parts[0]) else { return nil }
        var rest = String(parts[1])
        let isPNG = rest.hasSuffix(".png")
        guard isPNG || rest.hasSuffix(".jpg") else { return nil }
        rest.removeLast(4)
        let isShared = rest.hasSuffix(sharedMark)
        if isShared { rest.removeLast(sharedMark.count) }
        guard isShared || !isPNG, let id = UUID(uuidString: rest) else { return nil }
        return stored(id, milliseconds: milliseconds, isShared: isShared, isPNG: isPNG, in: place)
    }

    private static func delete(_ place: URL) throws { if FileManager.default.fileExists(atPath: place.path) { try FileManager.default.removeItem(at: place) } }

    // Wie die übrigen eigenen Einträge ab dem ersten Entsperren lesbar.
    #if os(iOS)
    private static let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
    private static let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    #else
    private static let attributes: [FileAttributeKey: Any] = [:]
    private static let options: Data.WritingOptions = [.atomic]
    #endif
}
