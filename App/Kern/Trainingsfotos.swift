import ImageIO
import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

/// Fotos aus einem Krafttraining. Sie liegen in `Fotomappe.store` unter der Kennung des Trainings, bleiben auf dem iPhone und gehen mit dem Training.
/// Nichts räumt sie von selbst auf: Ist eine Liste der Trainings einmal nicht lesbar, sind ihre Fotos deshalb nicht weg.
@MainActor @Observable final class Trainingsfotos {
    static let shared = Trainingsfotos()

    /// Je Training, älteste zuerst. Nur was schon einmal gelesen wurde.
    private var lists: [UUID: [StoredPhoto]] = [:]
    /// Belegter Platz aller Trainingsfotos. `nil`, bis er gezählt ist.
    private(set) var usage: PhotoUsage?
    private(set) var isBackedUp = false
    @ObservationIgnored private var erasures = 0
    /// Wie oft „Alle Trainingsfotos löschen“ schon lief.
    @ObservationIgnored private var sweeps = 0
    @ObservationIgnored private let pictures = NSCache<NSString, UIImage>()

    /// Ein ganzes Foto braucht zum Zeichnen rund 12 MB, eine Kachel unter 3 MB. Bei wenig Speicher räumt iOS zusätzlich auf.
    private init() { pictures.totalCostLimit = 96 * 1024 * 1024 }

    static var most: Int { PhotoKind.training.most ?? 0 }

    /// Der gemeinsame Speicher. Beispieltrainings haben ihren eigenen, nur im Debug-Bau.
    func store(_ model: AppModel) -> PhotoStore {
        #if DEBUG
        if model.showsSamples { return FotoBeispiel.trainings }
        #endif
        return Fotomappe.store
    }

    // MARK: Lesen

    /// Nur aufgenommene und ausgewählte Fotos, ohne geteilte Bilder.
    func photos(of training: UUID) -> [StoredPhoto] { (lists[training] ?? []).filter { !$0.isShared } }
    /// Geteilte Bilder, das neueste zuerst.
    func shared(of training: UUID) -> [StoredPhoto] { (lists[training] ?? []).filter(\.isShared).reversed() }
    /// Beides in der Reihenfolge, in der es am Training steht: Geteiltes zuerst.
    func all(of training: UUID) -> [StoredPhoto] { shared(of: training) + photos(of: training) }

    /// Lässt sich der Ordner gerade nicht lesen, heißt es ja: Lieber bleibt ein leeres Training stehen, als dass Fotos ihres verlieren.
    func mayHave(of training: UUID, _ model: AppModel) -> Bool { (try? store(model).photos(of: training, .training))?.isEmpty != true }

    /// Beendete Trainings mit mindestens einem Foto oder geteilten Bild.
    func trainings(_ model: AppModel) -> Set<UUID> {
        let store = self.store(model)
        return Set(model.finishedSessions.map(\.id).filter { (try? store.photos(of: $0, .training))?.isEmpty == false })
    }

    /// Bei einem Fehler, etwa vor dem ersten Entsperren, bleibt stehen, was schon da ist.
    func load(_ training: UUID, _ model: AppModel) {
        let store = self.store(model)
        isBackedUp = store.isBackedUp(.training)
        if let found = try? store.photos(of: training, .training), found != lists[training] { lists[training] = found }
    }

    /// Fertig zum Zeichnen, die längere Kante höchstens `side` Pixel.
    func picture(_ photo: StoredPhoto, side: Int) async -> UIImage? {
        let key = "\(photo.id.uuidString)-\(side)" as NSString, start = erasures
        if let known = pictures.object(forKey: key) { return known }
        let url = photo.url
        let read = await Task.detached(priority: .userInitiated) { Fotoleser.picture(at: url, side: side) }.value
        if let read, start == erasures { pictures.setObject(read, forKey: key, cost: read.cgImage.map { $0.bytesPerRow * $0.height } ?? 0) }
        return read
    }

    func readUsage(_ model: AppModel) async {
        let store = self.store(model), start = erasures
        isBackedUp = store.isBackedUp(.training)
        let found = await Task.detached(priority: .userInitiated) { try? store.usage(.training) }.value
        if start == erasures { usage = found ?? usage }
    }

    // MARK: Behalten

    /// Fehlt der Platz oder das Training, oder ist seit `moment` alles gelöscht, kommt ein Fehler und nichts bleibt liegen.
    @discardableResult
    func add(_ photo: CleanPhoto, to training: UUID, date: Date, _ model: AppModel, since moment: Moment) async throws -> StoredPhoto {
        try await write(to: training, model, since: moment) { try $0.add(photo, to: training, .training, date: date) }
    }

    /// Der Stand beim letzten Tipp der Person: „Behalten“, die Auswahl, der Auslöser, wenn danach niemand mehr fragt, „Bild sichern“, „Kopieren“ oder „Teilen“. Nie der beim Schreiben:
    /// Ein Foto aus iCloud lädt lange, und die Fotos-App antwortet manchmal erst viel später. Ist dazwischen etwas gelöscht worden, bleibt nichts liegen: `check` vergleicht jedes Feld, vor und nach dem Schreiben.
    struct Moment { fileprivate let generation: Int, erasures: Int, sweeps: Int }
    func moment(_ model: AppModel) -> Moment { Moment(generation: model.dataGeneration, erasures: erasures, sweeps: sweeps) }

    /// Ein Bild, das die Person gerade geteilt, gesichert oder kopiert hat. Es gelten dieselben Regeln wie für die Fotos. Sind seit `moment` alle gelöscht, bleibt es dabei.
    @discardableResult
    func addShared(_ picture: CleanPhoto, to training: UUID, _ model: AppModel, since moment: Moment) async throws -> StoredPhoto {
        try await write(to: training, model, since: moment) { try $0.addShared(picture, to: training, .training, date: Date()) }
    }

    private func write(to training: UUID, _ model: AppModel, since moment: Moment, _ add: @escaping @Sendable (PhotoStore) throws -> StoredPhoto) async throws -> StoredPhoto {
        let store = self.store(model)
        try check(training, model, since: moment)
        let stored: StoredPhoto
        do {
            #if DEBUG
            if FotoBeispiel.isFull { throw CocoaError(.fileWriteOutOfSpace) }
            #endif
            stored = try await Task.detached(priority: .userInitiated) { try add(store) }.value
        } catch PhotoStore.Problem.full { throw FotoFehler.full } catch { throw FotoFehler.notSaved }
        // Während des Schreibens kann das Training verschwunden sein, oder die Person hat alle Trainingsfotos gelöscht. Dann geht auch dieses Foto, auch aus einer Liste, die es inzwischen gelesen hat.
        do { try check(training, model, since: moment) } catch {
            try? store.remove(stored)
            lists[training]?.removeAll { $0.id == stored.id }; usage = nil
            throw error
        }
        load(training, model); usage = nil
        return stored
    }

    private func check(_ training: UUID, _ model: AppModel, since moment: Moment) throws {
        guard model.dataGeneration == moment.generation, !model.isErasing, erasures == moment.erasures else { throw FotoFehler.outdated }
        guard sweeps == moment.sweeps else { throw FotoFehler.photosRemoved }
        guard model.data.sessions.contains(where: { $0.id == training }) else { throw FotoFehler.trainingGone }
    }

    // MARK: Löschen

    func remove(_ photo: StoredPhoto, of training: UUID, _ model: AppModel) throws {
        do { try store(model).remove(photo) } catch { throw FotoFehler.notRemoved }
        lists[training]?.removeAll { $0.id == photo.id }; usage = nil
    }

    /// Das Training ist verworfen oder gelöscht. `false`: Es blieb etwas liegen. `tells`: Dann sagt die App es.
    @discardableResult func removeAll(of training: UUID, _ model: AppModel, tells: Bool = true) -> Bool {
        do {
            try store(model).removeAll(of: training, .training)
            lists[training] = nil; usage = nil
            return true
        } catch {
            if tells { model.notice = "Das Training ist gelöscht, seine Fotos noch nicht. In den Einstellungen des Trainings kannst du unter „Trainingsfotos“ alle löschen." }
            return false
        }
    }

    /// Alle Fotos aller Trainings.
    func removeAll(_ model: AppModel) async throws {
        let store = self.store(model)
        sweeps += 1
        let result = await Task.detached(priority: .userInitiated) { Result { try store.removeAll(.training) } }.value
        let known = Array(lists.keys)
        lists = [:]; pictures.removeAllObjects()
        for training in known { load(training, model) }
        await readUsage(model)
        if case .failure = result { throw FotoFehler.notRemoved }
    }

    /// Nach dem Löschen aller Daten. Die Dateien löscht `LocalStore.erase`.
    func forget() { erasures += 1; lists = [:]; usage = nil; isBackedUp = false; pictures.removeAllObjects() }

    // MARK: Gerätesicherung

    func setBackup(_ isOn: Bool, _ model: AppModel) throws {
        do { try store(model).setBackup(isOn, for: .training) } catch { throw FotoFehler.notChanged }
        isBackedUp = isOn
    }
}

extension Fotoleser {
    /// Das ganze Foto, richtig herum und höchstens so groß wie seine Art. Neu gezeichnet und gepackt, `CleanPhoto` wirft danach alles weg, was nicht zum Bild gehört.
    static func whole(_ data: Data, for kind: PhotoKind) -> CleanPhoto? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let small = thumbnail(source, side: kind.longestSide) else { return nil }
        let size = CGSize(width: small.width, height: small.height), format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true; format.preferredRange = .standard
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(Theme.page).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(cgImage: small).draw(in: CGRect(origin: .zero, size: size))
        }
        return drawn.jpegData(compressionQuality: 0.85).flatMap { CleanPhoto($0) }
    }

    static func picture(at url: URL, side: Int) -> UIImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { thumbnail($0, side: side) }.map { UIImage(cgImage: $0) }
    }

    /// Wann ein ausgewähltes Foto aufgenommen wurde. Die Zeit geht nur in den Dateinamen, die übrigen Angaben fallen mit `whole` weg.
    static func takenAt(_ data: Data) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = facts[kCGImagePropertyExifDictionary] as? [CFString: Any], let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let reader = DateFormatter()
        reader.locale = Locale(identifier: "en_US_POSIX"); reader.calendar = Calendar(identifier: .gregorian); reader.timeZone = .current
        if let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String {
            reader.dateFormat = "yyyy:MM:dd HH:mm:ssZZZZZ"
            if let date = reader.date(from: text + offset) { return date }
        }
        reader.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return reader.date(from: text)
    }

    /// Verkleinert schon beim Lesen, vergrößert nie.
    private static func thumbnail(_ source: CGImageSource, side: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
