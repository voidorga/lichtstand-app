#if DEBUG
import ImageIO
import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Nur für Tests im Simulator: selbst gezeichnete Fotos mit Ort und Aufnahmedaten statt der Mediathek.
/// Start: `-bild-probe berge|see|breit|gedreht|gross|kaputt|hell`, auch mehrere nacheinander (`berge,see`). `-foto-voll`: Beim Sichern fehlt der Platz.
enum FotoBeispiel: String {
    case berge, see, breit, gedreht, gross, kaputt, hell

    /// Steht in den Aufnahmedaten jedes Beispiels und darf in keinem gesicherten Bild vorkommen.
    static let mark = "Kanarienort"

    private static let samples: [FotoBeispiel] = {
        let args = Pruefansicht.arguments
        guard let i = args.firstIndex(of: "-bild-probe"), args.indices.contains(i + 1) else { return [] }
        return args[i + 1].split(separator: ",").compactMap { FotoBeispiel(rawValue: String($0)) }
    }()
    static let isOn = !samples.isEmpty
    /// Nur fast weiße Fotos, auch an Beispieltrainings: Darauf ist zu messen, ob der Text einen Schatten hat.
    static let isBright = samples.first == .hell
    static let isFull = Pruefansicht.arguments.contains("-foto-voll")
    /// `-sichern-haelt`: Das Sichern in die Fotos-App wartet auf `Halt.bild`, seine Frist auf `Halt.frist`.
    static let holdsSaving = Pruefansicht.arguments.contains("-sichern-haelt")
    /// `-auswahl-haelt`: Ein ausgewähltes Foto lädt erst mit `Halt.bild` fertig, wie eines, das noch in iCloud liegt.
    private static let holdsChoice = Pruefansicht.arguments.contains("-auswahl-haelt")
    /// `-ausloeser-haelt`: Nach dem Auslösen ist das Foto erst mit `Halt.bild` da.
    private static let holdsShot = Pruefansicht.arguments.contains("-ausloeser-haelt")
    /// `-fotos-verboten`: Die Person hat Lichtstand verboten, Bilder in ihre Fotos zu legen.
    static let deniesLibrary = Pruefansicht.arguments.contains("-fotos-verboten")
    /// Fotos zu Beispieltrainings liegen für sich und bei jedem Start leer, nie zwischen eigenen.
    static let trainings: PhotoStore = {
        let store = PhotoStore(folder: URL.temporaryDirectory.appending(path: "beispielfotos", directoryHint: .isDirectory))
        try? store.erase()
        return store
    }()
    /// Statt des laufenden Bilds der Kamera.
    @MainActor static var live: some View { Image(uiImage: berge.drawn).resizable().aspectRatio(contentMode: .fill) }
    @MainActor private static var taken = 0
    /// Jede Auswahl bekommt das nächste Foto, das letzte bleibt.
    @MainActor static func next() -> FotoBeispiel? {
        defer { taken += 1 }
        return samples.isEmpty ? nil : samples[min(taken, samples.count - 1)]
    }

    private var size: CGSize {
        switch self {
        case .breit: CGSize(width: 6000, height: 500)
        case .gross: CGSize(width: 4800, height: 3600)
        default: CGSize(width: 1600, height: 1200)
        }
    }

    /// So lädt die Fotoseite ein ausgewähltes Foto.
    func loaded() async -> Data? {
        if Self.holdsChoice { await Halt.bild.wait() }
        return data
    }

    /// So liefert es die Kamera.
    func shot() async -> Data? {
        if Self.holdsShot { await Halt.bild.wait() }
        return data
    }

    /// Wie aus der Mediathek: ein JPEG mit Ort, Kommentar und bei `gedreht` mit gedrehter Lage.
    var data: Data? {
        guard self != .kaputt else { return Data("Das ist kein Bild.".utf8) }
        guard let picture = drawn.cgImage else { return nil }
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let facts: [CFString: Any] = [
            kCGImagePropertyOrientation: self == .gedreht ? 6 : 1,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 1.5, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 2.5, kCGImagePropertyGPSLongitudeRef: "E"] as [CFString: Any],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: Self.mark] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFImageDescription: Self.mark] as [CFString: Any]
        ]
        CGImageDestinationAddImage(target, picture, facts as CFDictionary)
        return CGImageDestinationFinalize(target) ? data as Data : nil
    }

    /// Himmel, Sonne links oben und zwei Berge. So ist auf jedem Bild zu sehen, was wohin gerutscht ist.
    private var drawn: UIImage {
        let size = self.size, format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true; format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let width = size.width, height = size.height
            if self == .hell { UIColor(Theme.Fitness.notice).setFill(); context.fill(CGRect(origin: .zero, size: size)); return }
            UIColor(self == .see ? Theme.sleep : Theme.water).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(Theme.attention).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: width * 0.24, y: height * 0.14, width: height * 0.24, height: height * 0.24))
            let hills: [(Color, CGFloat, CGFloat)] = [(Theme.cardStrong, 0.18, 0.42), (self == .see ? Theme.food : Theme.accent, 0.42, 0.3)]
            for (color, left, top) in hills {
                UIColor(color).setFill()
                let hill = UIBezierPath()
                hill.move(to: CGPoint(x: width * left, y: height))
                hill.addLine(to: CGPoint(x: width * (left + 0.2), y: height * top))
                hill.addLine(to: CGPoint(x: width * (left + 0.4), y: height))
                hill.close(); hill.fill()
            }
        }
    }
}

/// Prüft, was der Rechenkern unter Linux nicht kann (`-pruefansicht fotomappe`): echte Fotos lesen und schneiden, und die Gerätesicherung umschalten.
/// Arbeitet in einem eigenen Ordner, das Profilbild bleibt unberührt.
struct FotomappeProbe: View {
    @State private var result = "läuft"
    @State private var files = "läuft"

    var body: some View {
        VStack {
            Text.ganz("Fotomappe: \(result)")
            Text.ganz("Export: \(files)")
        }
        .padding().task {
            files = await Task.detached(priority: .userInitiated) { Self.exported() }.value
            result = await Task.detached(priority: .userInitiated) { Self.check() }.value
        }
    }

    /// Schreibt den Ordner, den „Daten sichern“ anbietet, und nennt, was wirklich darin liegt. Das Profilbild wird dabei nur gelesen.
    private nonisolated static func exported() -> String {
        let folder = URL.temporaryDirectory.appending(path: "export-probe", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let pictures = try Fotomappe.exportFiles()
            guard !pictures.isEmpty else { return "ohne Bilder" }
            // Ein Dokument heißt im Speicher der App nach seiner Kennung, im Export nach seinem Titel.
            let paper = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
            defer { try? FileManager.default.removeItem(at: paper) }
            try Data("Probe".utf8).write(to: paper)
            let papers = ["Befund.pdf": paper], document = JSONDokument(data: Data("{}".utf8), papers: papers, pictures: pictures)
            try document.wrapper(as: .folder).write(to: folder, options: .atomic, originalContentsURL: nil)
            let names = try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted().joined(separator: ", ")
            for (place, files) in [("Dokumente", papers), ("Bilder", pictures)] {
                for (name, original) in files {
                    let copy = folder.appending(path: "\(place)/\(name)")
                    guard FileManager.default.fileExists(atPath: copy.path) else { return "\(name) fehlt, da ist: \(names)" }
                    guard try Data(contentsOf: copy) == Data(contentsOf: original) else { return "\(name) ist verändert" }
                }
            }
            return names
        } catch { return "Fehler: \(error.localizedDescription)" }
    }

    private nonisolated static func check() -> String {
        for sample in [FotoBeispiel.berge, .breit, .gedreht, .gross] {
            guard let data = sample.data, hasPlace(data) else { return "\(sample.rawValue) ohne Ort, Probe wertlos" }
            guard let small = Fotoleser.small(data, for: .profile) else { return "\(sample.rawValue) nicht lesbar" }
            let width = small.size.width, height = small.size.height
            guard max(width, height) <= 8192, min(width, height) >= 500 else { return "\(sample.rawValue) falsch verkleinert: \(width) × \(height)" }
            guard sample != .gedreht || height > width else { return "Gedrehtes Foto liegt quer" }
            guard var crop = PhotoCrop(width: width, height: height) else { return "Kein Ausschnitt" }
            crop.magnify(by: 1.3); crop.move(right: 0.1, down: -0.1)
            guard let photo = Fotoleser.cut(small, crop, for: .profile) else { return "\(sample.rawValue) nicht geschnitten" }
            guard photo.width == photo.height, photo.width <= PhotoKind.profile.longestSide, UIImage(data: photo.data) != nil else { return "\(sample.rawValue) falsch geschnitten: \(photo.width) × \(photo.height)" }
            guard !hasPlace(photo.data), photo.data.range(of: Data(FotoBeispiel.mark.utf8)) == nil else { return "Ort noch im Bild" }
            // Ein Trainingsfoto bleibt ganz, sonst gilt dasselbe.
            guard let whole = Fotoleser.whole(data, for: .training) else { return "\(sample.rawValue) nicht gelesen" }
            guard max(whole.width, whole.height) <= PhotoKind.training.longestSide, sample != .gedreht || whole.height > whole.width, UIImage(data: whole.data) != nil else { return "\(sample.rawValue) falsch gelesen: \(whole.width) × \(whole.height)" }
            guard !hasPlace(whole.data), whole.data.range(of: Data(FotoBeispiel.mark.utf8)) == nil else { return "Ort noch im Trainingsfoto" }
        }
        guard FotoBeispiel.kaputt.data.flatMap({ Fotoleser.small($0, for: .profile) }) == nil else { return "Kaputtes angenommen" }
        return backup() ?? "in Ordnung"
    }

    /// `nil`: Umschalten wirkt, auch auf Fotos, die schon da sind oder danach kommen.
    private nonisolated static func backup() -> String? {
        let store = PhotoStore(folder: URL.temporaryDirectory.appending(path: "fotomappe-probe", directoryHint: .isDirectory)), owner = UUID()
        try? store.erase()
        defer { try? store.erase() }
        guard let data = FotoBeispiel.berge.data, let small = Fotoleser.small(data, for: .profile), let crop = PhotoCrop(width: small.size.width, height: small.size.height),
              let photo = Fotoleser.cut(small, crop, for: .profile) else { return "Kein Bild für die Gerätesicherung" }
        do {
            try store.add(photo, to: owner, .profile, date: Date())
            guard store.isBackedUp(.profile) else { return "Nicht in der Gerätesicherung" }
            try store.setBackup(false, for: .profile)
            guard !store.isBackedUp(.profile) else { return "Ausschalten wirkt nicht" }
            try store.add(photo, to: owner, .profile, date: Date())
            guard !store.isBackedUp(.profile), try store.photos(of: owner, .profile).count == 2 else { return "Nach dem nächsten Foto wieder gesichert" }
            try store.setBackup(true, for: .profile)
            guard store.isBackedUp(.profile) else { return "Einschalten wirkt nicht" }
            // Eine Art, die nicht gesichert werden soll: Das Merkmal kommt mit dem Ordner an seinen Platz.
            try store.add(photo, to: owner, .probe, date: Date())
            guard !store.isBackedUp(.probe) else { return "Art ohne Sicherung wird gesichert" }
            try store.setBackup(true, for: .probe)
            try store.add(photo, to: owner, .probe, date: Date())
            return store.isBackedUp(.probe) ? nil : "Die Wahl hält nicht"
        } catch { return "Speicher: \(error.localizedDescription)" }
    }

    private nonisolated static func hasPlace(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return false }
        return facts[kCGImagePropertyGPSDictionary] != nil
    }
}
#endif
