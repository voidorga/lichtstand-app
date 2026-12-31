import ImageIO
import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

enum FotoFehler: LocalizedError {
    case unreadable, notLoaded, notSaved, notRemoved, outdated, photosRemoved, full, trainingGone, notChanged, notTaken, notDrawn, notSwitched

    var errorDescription: String? {
        switch self {
        case .unreadable: "Dieses Foto ließ sich nicht lesen. Nimm bitte ein anderes."
        case .notLoaded: "Das Foto ließ sich nicht laden. Liegt es in iCloud, braucht dein iPhone dafür Internet."
        case .notSaved: "Das Bild ließ sich nicht sichern. Prüfe, ob auf deinem iPhone noch Platz ist."
        case .notRemoved: "Das Bild ließ sich nicht entfernen. Versuch es noch einmal."
        case .outdated: "Das Bild ist nicht gesichert, weil du inzwischen alle Daten gelöscht hast."
        case .photosRemoved: "Das Bild ist nicht gesichert, weil du inzwischen alle Trainingsfotos gelöscht hast."
        case .full: "An ein Training passen höchstens \(PhotoKind.training.most ?? 0) Fotos. Lösch eins, dann ist wieder Platz."
        case .trainingGone: "Das Foto ist nicht gesichert, weil es das Training nicht mehr gibt."
        case .notChanged: "Die Sicherung ließ sich nicht umstellen. Versuch es noch einmal."
        case .notTaken: "Das Foto hat nicht geklappt. Versuch es noch einmal."
        case .notDrawn: "Das Bild ließ sich nicht erstellen. Versuch es noch einmal."
        case .notSwitched: "Die andere Kamera startet nicht. Versuch es noch einmal."
        }
    }
}

/// Eigene Fotos, die bleiben sollen. Der einzige Speicher dafür ist `store`, jede Art hat dort ihren Ordner (`PhotoKind`).
/// Kein Foto daraus und auch nicht, dass es eins gibt, geht an Assistent, eigene KI, Server, Uhr, Widgets oder Mitteilungen.
@MainActor @Observable final class Fotomappe {
    static let shared = Fotomappe()

    /// Eigener Ordner der App, nicht der gemeinsame mit Widgets und Uhr.
    nonisolated static let store = PhotoStore(folder: URL.applicationSupportDirectory.appending(path: "fotos", directoryHint: .isDirectory))
    /// Es gibt nur ein Profil. Die Kennung steht auf den iPhones und darf sich nie ändern.
    nonisolated static let person = UUID(uuidString: "6F1D0C52-3B7A-4E0E-9C55-0A4B8E2D7711")!

    /// Fertig zum Zeichnen, damit keine Ansicht von der Platte liest.
    private(set) var portrait: UIImage?
    /// Vorher weiß die App nicht, ob es ein Bild gibt. Ein Buchstabe blitzte sonst kurz auf.
    private(set) var hasLooked = false
    @ObservationIgnored private var isRead = false
    /// Was während des Lesens gewählt oder gelöscht wird, geht vor.
    @ObservationIgnored private var changes = 0
    @ObservationIgnored private var erasures = 0

    private init() {}

    /// Liest das Profilbild einmal. War die Datei noch gesperrt, versucht es der nächste Aufruf wieder. Eine beschädigte gilt als kein Bild.
    func load() async {
        guard !isRead else { return }
        isRead = true
        let start = changes
        let file = await Task.detached(priority: .userInitiated) { Result { try Self.portraitFile().map { try Data(contentsOf: $0) } } }.value
        guard changes == start else { return }
        guard case .success(let data) = file else { isRead = false; hasLooked = true; return }
        let picture = await Self.ready(data)
        guard changes == start else { return }
        portrait = picture; hasLooked = true
    }

    /// `generation`: `AppModel.dataGeneration` von dem Moment, in dem die Person das Foto gewählt hat.
    func setPortrait(_ photo: CleanPhoto, _ model: AppModel, generation: Int) async throws {
        let start = erasures
        guard let picture = await Self.ready(photo.data) else { throw FotoFehler.unreadable }
        guard model.dataGeneration == generation, !model.isErasing, !model.showsSamples else { throw FotoFehler.outdated }
        let store = Self.store
        let stored: StoredPhoto
        do {
            #if DEBUG
            if FotoBeispiel.isFull { throw CocoaError(.fileWriteOutOfSpace) }
            #endif
            stored = try await Task.detached(priority: .userInitiated) { try store.replace(with: photo, for: Self.person, .profile, date: Date()) }.value
        } catch { throw FotoFehler.notSaved }
        // Das alte Bild ist hier schon weg. Entfernt wird das neue deshalb nur, wenn inzwischen alles gelöscht wird.
        guard !model.isErasing, erasures == start else { try? store.remove(stored); throw FotoFehler.outdated }
        show(picture)
    }

    func removePortrait() throws {
        do { try Self.store.removeAll(of: Self.person, .profile) } catch { throw FotoFehler.notRemoved }
        show(nil)
    }

    /// Nach dem Löschen aller Daten. Die Dateien löscht `LocalStore.erase`.
    func forget() { erasures += 1; show(nil); Trainingsfotos.shared.forget() }

    /// Datei des Profilbilds für den Export. `nil`: Es gibt keins.
    nonisolated static func portraitFile() throws -> URL? { try store.photos(of: person, .profile).last?.url }

    /// Was der Export mitnimmt, nach dem Namen im Ordner „Bilder“.
    nonisolated static func exportFiles() throws -> [String: URL] {
        var files = try store.exportFiles(.training, name: "Training", calendar: Calendar(identifier: .gregorian))
        if let portrait = try portraitFile() { files["Profilbild.jpg"] = portrait }
        return files
    }

    private func show(_ picture: UIImage?) { changes += 1; portrait = picture; isRead = true; hasLooked = true }

    private nonisolated static func ready(_ data: Data?) async -> UIImage? {
        guard let data, let picture = UIImage(data: data) else { return nil }
        return await picture.byPreparingForDisplay()
    }

    #if DEBUG
    /// Für die Kanarienprobe: ohne Umweg und auch mit Beispieldaten.
    func put(_ photo: CleanPhoto) throws {
        try Self.store.replace(with: photo, for: Self.person, .profile, date: Date())
        show(UIImage(data: photo.data))
    }
    #endif
}

/// Liest ein gewähltes Foto verkleinert und schneidet den Kreis aus.
enum Fotoleser {
    /// Klein genug für den Arbeitsspeicher, groß genug, um hineinzuzoomen, und schon richtig herum gedreht.
    static func small(_ data: Data, for kind: PhotoKind) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (facts[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue, let height = (facts[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: PhotoCrop.workingSide(width: width, height: height, target: Double(kind.longestSide))
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    /// Neu gezeichnet und gepackt, `CleanPhoto` wirft danach alles weg, was nicht zum Bild gehört.
    static func cut(_ image: UIImage, _ crop: PhotoCrop, for kind: PhotoKind) -> CleanPhoto? {
        let side = max(1, min(Double(kind.longestSide), crop.side.rounded(.down))), scale = side / crop.side
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true; format.preferredRange = .standard
        let size = CGSize(width: side, height: side)
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
            // Durchsichtiges wird so dunkel wie die Seite dahinter.
            UIColor(Theme.page).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.interpolationQuality = .high
            image.draw(in: CGRect(x: -crop.left * scale, y: -crop.top * scale, width: crop.width * scale, height: crop.height * scale))
        }
        return picture.jpegData(compressionQuality: 0.85).flatMap { CleanPhoto($0) }
    }
}
