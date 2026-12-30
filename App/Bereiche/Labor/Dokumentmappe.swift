import CryptoKit
import LichtstandKit
import LichtstandUI
import PDFKit
import SwiftUI

/// Ein Dokument, das noch nicht abgelegt ist: das fertige PDF und was sich daraus ohne Lesen des Inhalts sagen lässt.
struct NeuesDokument: Sendable {
    let pdf: Data, pages: Int, title: String, checksum: String?
}

enum DokumentFehler: LocalizedError {
    case unreadable, protected, tooLarge, alreadyThere(String), notSaved, notLoaded, outdated, missing

    var errorDescription: String? {
        switch self {
        case .unreadable: "Diese Datei ließ sich nicht lesen. Lichtstand nimmt PDFs und Bilder."
        case .protected: "Diese PDF hat ein Passwort. Sichere sie ohne Passwort und versuch es noch einmal."
        case .tooLarge: "Diese Datei ist zu groß. Möglich sind bis zu 50\u{A0}MB."
        case .alreadyThere(let title): "Dieses Dokument liegt schon da: \(title)."
        case .notSaved: "Das Dokument ließ sich nicht ablegen. Prüfe, ob auf deinem iPhone noch Platz ist."
        case .notLoaded: "Ein Foto ließ sich nicht laden. Liegt es in iCloud, braucht dein iPhone dafür Internet."
        case .outdated: "Das Dokument ist nicht abgelegt, weil du inzwischen die Daten gewechselt oder gelöscht hast."
        case .missing: "Die Datei zu diesem Dokument fehlt. Du kannst den Eintrag löschen."
        }
    }
}

/// Abgelegte Dokumente: Dateien schreiben, lesen und löschen. Nichts davon verlässt das iPhone, es sei denn, die Person teilt oder sichert es selbst.
@MainActor @Observable final class Dokumentmappe {
    static let shared = Dokumentmappe()

    /// Eigener Ordner der App, nicht der gemeinsame mit Widgets und Uhr. Er kommt wie alle eigenen Daten in die Gerätesicherung.
    nonisolated static let store = DocumentStore(folder: URL.applicationSupportDirectory.appending(path: "befunde", directoryHint: .isDirectory))

    #if DEBUG
    /// In Bedientests zu den Beispieldaten Hinzugefügtes. Es wird nie gespeichert.
    @ObservationIgnored private var samples: [UUID: Data] = [:]
    #endif
    /// Kleine Bilder für die Liste. iOS räumt sie weg, wenn der Speicher knapp wird.
    @ObservationIgnored private let pictures = NSCache<NSUUID, UIImage>()

    private init() {}

    /// Zuerst die Datei, dann der Eintrag, siehe `DocumentStore`. `generation`: `AppModel.dataGeneration` von dem Moment, in dem die Person gewählt hat.
    func add(_ new: NeuesDokument, to model: AppModel, generation: Int) async throws -> HealthDocument {
        guard model.dataGeneration == generation else { throw DokumentFehler.outdated }
        if let twin = model.data.documents.twin(of: new.checksum) { throw DokumentFehler.alreadyThere(twin.title) }
        let document = HealthDocument(title: new.title, added: Date(), pages: new.pages, checksum: new.checksum)
        #if DEBUG
        if model.showsSamples { samples[document.id] = new.pdf; model.update(\.documents, recompute: false) { $0.append(document) }; return document }
        #endif
        let store = Self.store
        do { try await Task.detached(priority: .userInitiated) { try store.add(new.pdf, as: document.id) }.value } catch { throw DokumentFehler.notSaved }
        guard model.dataGeneration == generation else { try? store.remove(document.id); throw DokumentFehler.outdated }
        model.update(\.documents, recompute: false) { $0.append(document) }
        return document
    }

    func remove(_ document: HealthDocument, from model: AppModel) throws {
        if !model.showsSamples { try Self.store.remove(document.id) }
        pictures.removeObject(forKey: document.id as NSUUID)
        model.update(\.documents, recompute: false) { $0.removeAll { $0.id == document.id } }
    }

    func pdf(_ document: HealthDocument, _ model: AppModel) async throws -> Data {
        if let known = sample(document, model) { return known }
        let url = Self.store.url(document.id)
        guard let data = try? await Task.detached(priority: .userInitiated, operation: { try Data(contentsOf: url) }).value else { throw DokumentFehler.missing }
        return data
    }

    /// Erste Seite, klein für die Liste oder groß für die Seite des Dokuments. Nur die kleinen bleiben im Speicher.
    func picture(_ document: HealthDocument, isLarge: Bool, _ model: AppModel) async -> UIImage? {
        if !isLarge, let known = pictures.object(forKey: document.id as NSUUID) { return known }
        let drawn = sample(document, model)
        let url = Self.store.url(document.id), size = isLarge ? CGSize(width: 1000, height: 1400) : CGSize(width: 260, height: 364)
        let picture = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            // Von der Platte liest PDFKit nur, was es für die Seite braucht.
            let pdf = if let drawn { PDFDocument(data: drawn) } else { PDFDocument(url: url) }
            return pdf?.page(at: 0)?.thumbnail(of: size, for: .cropBox)
        }.value
        if !isLarge, let picture { pictures.setObject(picture, forKey: document.id as NSUUID) }
        return picture
    }

    /// Die Seiten zu den Beispieldaten der Bedientests, sonst `nil`: Dann liegt die Datei im Ordner.
    private func sample(_ document: HealthDocument, _ model: AppModel) -> Data? {
        #if DEBUG
        if model.showsSamples { return samples[document.id] ?? Musterdokument.pdf(document) }
        #endif
        return nil
    }
}

/// Macht aus Scan, Foto oder Datei ein PDF. Gelesen wird der Inhalt dabei nicht.
enum Dokumentleser {
    static let largest = 50_000_000
    /// Längere Kante einer Seite in Pixeln, das sind rund 200 Punkte je Zoll auf A4.
    private static let side: CGFloat = 2400

    static func file(_ url: URL) throws -> NeuesDokument {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > largest { throw DokumentFehler.tooLarge }
        guard let data = try? Data(contentsOf: url) else { throw DokumentFehler.unreadable }
        guard data.count <= largest else { throw DokumentFehler.tooLarge }
        let title = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
        guard let pdf = PDFDocument(data: data) else { return try photos([data], title: title) }
        guard !pdf.isLocked else { throw DokumentFehler.protected }
        guard pdf.pageCount > 0 else { throw DokumentFehler.unreadable }
        return NeuesDokument(pdf: data, pages: pdf.pageCount, title: title, checksum: checksum([data]))
    }

    static func photos(_ photos: [Data], title: String = "Dokument") throws -> NeuesDokument {
        let pages = try photos.map { data in
            guard let page = small(data) else { throw DokumentFehler.unreadable }
            return page
        }
        return try combined(pages, title: title, checksum: checksum(photos))
    }

    static func scan(_ pages: [Data]) throws -> NeuesDokument { try combined(pages, title: "Dokument", checksum: nil) }

    /// Eine Seite vom Scanner. Neu gepackt, damit zwanzig Seiten nicht den Speicher füllen.
    static func page(_ image: UIImage) -> Data? { image.jpegData(compressionQuality: 0.9).flatMap(small) }

    /// Neu gezeichnet, damit Ort und Aufnahmedaten nicht mitkommen.
    private static func small(_ data: Data) -> Data? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: picture).jpegData(compressionQuality: 0.75)
    }

    private static func combined(_ pages: [Data], title: String, checksum: String?) throws -> NeuesDokument {
        let images = pages.compactMap { UIImage(data: $0) }
        guard !images.isEmpty, images.count == pages.count else { throw DokumentFehler.unreadable }
        // So breit wie A4, so hoch wie das Bild es braucht.
        let width: CGFloat = 595
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: width, height: 842)).pdfData { context in
            for image in images {
                let bounds = CGRect(x: 0, y: 0, width: width, height: width * image.size.height / max(image.size.width, 1))
                context.beginPage(withBounds: bounds, pageInfo: [:])
                image.draw(in: bounds)
            }
        }
        guard pdf.count <= largest else { throw DokumentFehler.tooLarge }
        return NeuesDokument(pdf: pdf, pages: images.count, title: title, checksum: checksum)
    }

    private static func checksum(_ parts: [Data]) -> String {
        var hash = SHA256()
        for part in parts { hash.update(data: part) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

#if DEBUG
/// Zeichnet die erfundenen Seiten zu den Beispieldokumenten.
enum Musterdokument {
    static func pdf(_ document: HealthDocument) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            for number in 0..<max(document.pages ?? 1, 1) {
                context.beginPage()
                UIColor(Theme.text).setFill(); context.cgContext.fill(page)
                draw(document, number: number, in: context.cgContext)
            }
        }
    }

    private static func draw(_ document: HealthDocument, number: Int, in context: CGContext) {
        func write(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat = 13, weight: UIFont.Weight = .regular) {
            (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: UIColor(Theme.onAccent)])
        }
        write("Beispiel", x: 50, y: 40, size: 11)
        write(document.title, x: 50, y: 60, size: 24, weight: .semibold)
        if let day = document.day { write(LaborFormat.dayWithYear(day), x: 50, y: 94) }
        for (index, row) in rows(document.kind, page: number).enumerated() {
            let y = 150 + CGFloat(index) * 34
            for (column, cell) in row.enumerated() { write(cell, x: [50, 270, 350, 440][min(column, 3)], y: y, weight: index == 0 && row.count > 1 ? .semibold : .regular) }
            if row.count > 1 { UIColor(Theme.textSoft).setFill(); context.fill(CGRect(x: 50, y: y + 24, width: 495, height: 0.5)) }
        }
    }

    private static func rows(_ kind: HealthDocument.Kind, page: Int) -> [[String]] {
        let head = ["Untersuchung", "Ergebnis", "Einheit", "Bereich"]
        switch kind {
        case .blood where page == 0:
            return [head, ["Leukozyten", "6,2", "Tsd./µl", "4,0 - 10,0"], ["Erythrozyten", "5,0", "Mio./µl", "4,4 - 5,9"], ["Hämoglobin", "15,1", "g/dl", "13,5 - 17,5"],
                    ["Hämatokrit", "45", "%", "40 - 52"], ["Thrombozyten", "245", "Tsd./µl", "150 - 400"], ["Glukose", "91", "mg/dl", "70 - 99"], ["HbA1c", "5,3", "%", "< 5,6"]]
        case .blood:
            return [head, ["LDL-Cholesterin", "128", "mg/dl", "< 116"], ["HDL-Cholesterin", "56", "mg/dl", "> 40"], ["Triglyceride", "98", "mg/dl", "< 150"],
                    ["Ferritin", "96", "µg/l", "30 - 400"], ["Vitamin D", "24", "ng/ml", "30 - 60"]]
        case .body:
            return [["Messung", "Ergebnis", "Einheit", "Bereich"], ["Gewicht", "78,4", "kg", "62 - 82"], ["Muskelmasse", "37,2", "kg", "31 - 38"],
                    ["Körperfett", "12,9", "kg", "8,5 - 17"], ["Körperfettanteil", "16,5", "%", "10 - 20"]]
        case .letter, .other:
            return [["Guten Tag,"], ["Kontrolle ohne Auffälligkeiten."], ["Nächster Termin in sechs Monaten."], ["Mit freundlichen Grüßen"]]
        }
    }
}
#endif
