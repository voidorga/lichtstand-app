import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Der einzige Weg, auf dem ein Bild vom Training die App über „Teilen“ oder „Kopieren“ verlässt (`Scripts/pruefe.sh`).
/// Hinaus geht nur das fertige Bild: neu gezeichnet, ohne Aufnahmedaten und Ort, ohne Text daneben, unter dem Namen „Lichtstand“.
@MainActor enum Teilausgang {
    /// Zeichnet das Bild in voller Größe. Ohne Foto wird es ein durchsichtiges PNG.
    static func picture(_ view: Teilbild) async -> CleanPhoto? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(ShareFormat.pixelsPerPoint)
        renderer.proposedSize = ProposedViewSize(width: view.format.width, height: view.format.height)
        renderer.isOpaque = view.photo != nil
        guard let drawn = renderer.uiImage else { return nil }
        let isClear = view.photo == nil
        return await Task.detached(priority: .userInitiated) {
            isClear ? drawn.pngData().flatMap { CleanPhoto(png: $0) } : drawn.jpegData(compressionQuality: 0.92).flatMap { CleanPhoto($0) }
        }.value
    }

    private static let folder = URL.temporaryDirectory.appending(path: "teilen", directoryHint: .isDirectory)

    /// Datei für das Blatt von iOS. Der Name verrät weder Training noch Zeit.
    static func file(_ picture: CleanPhoto) throws -> Teildatei {
        clean()
        let id = UUID(), place = folder.appending(path: id.uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let url = place.appending(path: picture.isPNG ? "Lichtstand.png" : "Lichtstand.jpg")
        try picture.data.write(to: url, options: .atomic)
        return Teildatei(id: id, url: url, picture: picture)
    }
    /// Nach dem Teilen liegt keine Kopie mehr herum.
    static func clean() { try? FileManager.default.removeItem(at: folder) }

    static func copy(_ picture: CleanPhoto) {
        UIPasteboard.general.setData(picture.data, forPasteboardType: (picture.isPNG ? UTType.png : UTType.jpeg).identifier)
    }
}

/// Ein fertiges Bild auf dem Weg ins Blatt von iOS.
struct Teildatei: Identifiable, Equatable { let id: UUID, url: URL, picture: CleanPhoto }

/// Öffnet das Teilen-Blatt von iOS, sobald eine Datei da ist. Nimmt selbst keinen Platz ein. `done`: ob die Person wirklich geteilt hat.
struct TeilenBlatt: UIViewControllerRepresentable {
    let file: Teildatei?, done: (Teildatei, Bool) -> Void

    final class Coordinator { var opened: UUID? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        guard let file, context.coordinator.opened != file.id else { return }
        context.coordinator.opened = file.id
        let sheet = UIActivityViewController(activityItems: [file.url], applicationActivities: nil), done = self.done
        sheet.completionWithItemsHandler = { activity, completed, _, _ in
            // Wer in einer App abbricht, steht wieder im Blatt. Erst danach ist es zu.
            if completed || activity == nil { done(file, completed) }
        }
        sheet.popoverPresentationController?.sourceView = host.view
        // Nicht mitten im Zeichnen der Seite öffnen.
        DispatchQueue.main.async { host.present(sheet, animated: true) }
    }
}
