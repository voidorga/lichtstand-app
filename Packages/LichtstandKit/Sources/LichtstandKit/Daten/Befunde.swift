import Foundation

/// Angaben zu einem abgelegten Dokument. Der Inhalt liegt als PDF in einer eigenen Datei (`DocumentStore`), hier steht nie Text daraus.
public struct HealthDocument: Codable, Sendable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case blood, body, letter, other
        public var title: String {
            switch self { case .blood: "Laborbericht"; case .body: "Körperanalyse"; case .letter: "Arztbrief"; case .other: "Sonstiges" }
        }
    }

    public let id: UUID
    public var title: String, kind: Kind
    /// Datum, das auf dem Dokument steht. `nil`: nicht bekannt. Nie wird stattdessen heute angenommen.
    public var day: DayKey?
    public let added: Date
    /// `nil` nur bei wiedergefundenen.
    public let pages: Int?
    /// Erkennt dieselbe Datei wieder. Aus dem Original, nicht aus dem PDF daraus. Fehlt bei Scans.
    public let checksum: String?

    public init(id: UUID = UUID(), title: String, kind: Kind = .other, day: DayKey? = nil, added: Date, pages: Int?, checksum: String? = nil) {
        self.id = id; self.title = title; self.kind = kind; self.day = day; self.added = added; self.pages = pages; self.checksum = checksum
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id); title = try c.decode(String.self, forKey: .title)
        // Eine Art aus einer neueren Fassung macht nicht die ganze Liste unlesbar.
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .other
        day = try c.decodeIfPresent(DayKey.self, forKey: .day); added = try c.decode(Date.self, forKey: .added)
        pages = try c.decodeIfPresent(Int.self, forKey: .pages); checksum = try c.decodeIfPresent(String.self, forKey: .checksum)
    }

    /// Wonach die Liste ordnet.
    public var sortDay: DayKey { day ?? DayKey(added) }
}

/// Dokumente eines Monats, neueste zuerst.
public struct DocumentMonth: Identifiable, Sendable, Equatable {
    public let first: DayKey
    public var documents: [HealthDocument]
    public var id: Int { first.id }

    public static func all(_ documents: [HealthDocument]) -> [DocumentMonth] {
        let sorted = documents.sorted { ($0.sortDay, $0.added) > ($1.sortDay, $1.added) }
        return sorted.reduce(into: []) { months, document in
            let first = DayKey(year: document.sortDay.year, month: document.sortDay.month, day: 1)
            if months.last?.first == first { months[months.count - 1].documents.append(document) } else { months.append(DocumentMonth(first: first, documents: [document])) }
        }
    }
}

public extension [HealthDocument] {
    /// Dateinamen für den Export: Datum und Titel, ohne Zeichen, die in Dateinamen stören, und keiner doppelt.
    var exportNames: [UUID: String] {
        var names: [UUID: String] = [:], used: Set<String> = []
        for document in self {
            let allowed = document.title.unicodeScalars.filter { !CharacterSet(charactersIn: "/\\:?*\"<>|").union(.controlCharacters).union(.newlines).contains($0) }
            let title = String(String(String.UnicodeScalarView(allowed)).trimmingCharacters(in: .whitespaces).prefix(80))
            let base = [document.day?.description, title.isEmpty ? "Dokument" : title].compactMap { $0 }.joined(separator: " ")
            var name = base, number = 2
            while !used.insert(name.lowercased()).inserted { name = "\(base) \(number)"; number += 1 }
            names[document.id] = name + ".pdf"
        }
        return names
    }

    /// Dieselbe Datei liegt schon da.
    func twin(of checksum: String?) -> HealthDocument? { checksum.flatMap { sum in first { $0.checksum == sum } } }
}

/// Die PDF-Dateien der Dokumente, eine je Kennung. Sie stehen in keinem Ordner, den Widgets oder Uhr lesen.
///
/// Reihenfolge überall: zuerst die Datei, dann der Eintrag. Bricht etwas dazwischen ab, liegt höchstens eine Datei ohne Eintrag da. Die kommt beim
/// nächsten Start zurück in die Liste und wird nie von selbst gelöscht, denn auch eine beschädigte Liste sieht so aus.
public struct DocumentStore: Sendable {
    public let folder: URL
    public init(folder: URL) { self.folder = folder }

    public func url(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".pdf") }

    public func add(_ pdf: Data, as id: UUID) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: Self.attributes)
        try pdf.write(to: url(id), options: Self.options)
    }

    /// Fehlt die Datei schon, ist das kein Fehler.
    public func remove(_ id: UUID) throws {
        if FileManager.default.fileExists(atPath: url(id).path) { try FileManager.default.removeItem(at: url(id)) }
    }

    /// Dateien, zu denen kein Eintrag da ist, als neue Einträge.
    public func unlisted(in documents: [HealthDocument], now: Date = Date()) -> [HealthDocument] {
        let known = Set(documents.map(\.id))
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file in
            guard file.pathExtension == "pdf", let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent), !known.contains(id) else { return nil }
            return HealthDocument(id: id, title: "Wiedergefundenes Dokument", added: now, pages: nil)
        }
        .sorted { $0.id.uuidString < $1.id.uuidString }
    }

    public func erase() throws { if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) } }

    // Nur bei entsperrtem iPhone lesbar, strenger als die übrigen Einträge: Im Hintergrund braucht sie niemand.
    #if os(iOS)
    private static let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
    private static let options: Data.WritingOptions = [.atomic, .completeFileProtection]
    #else
    private static let attributes: [FileAttributeKey: Any] = [:]
    private static let options: Data.WritingOptions = [.atomic]
    #endif
}

#if DEBUG
public extension HealthDocument {
    /// Erfundene Dokumente für die Beispieldaten. Die Seiten dazu zeichnet die App.
    static func samples(today: DayKey) -> [HealthDocument] {
        func sample(_ number: Int, _ title: String, _ kind: Kind, daysAgo: Int, pages: Int = 1) -> HealthDocument {
            let day = today.adding(-daysAgo)
            return HealthDocument(id: UUID(uuidString: "00000000-0000-4000-8000-00000000010\(number)") ?? UUID(), title: title, kind: kind, day: day, added: day.start(), pages: pages)
        }
        return [sample(1, "Körperscan im Studio", .body, daysAgo: 12), sample(2, "Großes Blutbild", .blood, daysAgo: 20, pages: 2), sample(3, "Bericht vom Hausarzt", .letter, daysAgo: 75)]
    }
}
#endif
