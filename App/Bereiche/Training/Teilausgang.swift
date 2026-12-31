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

    /// Datei für das Blatt von iOS oder die Fotos-App, danach mit `remove` löschen. Der Name verrät weder Training noch Zeit.
    static func file(_ picture: CleanPhoto) throws -> Teildatei {
        let id = UUID(), place = folder.appending(path: id.uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let file = Teildatei(id: id, url: place.appending(path: picture.isPNG ? "Lichtstand.png" : "Lichtstand.jpg"), picture: picture)
        do { try picture.data.write(to: file.url, options: .atomic) } catch { remove(file); throw error }
        return file
    }
    /// Nur diese Datei: Daneben kann noch ein anderes Bild auf dem Weg in die Fotos-App sein.
    static func remove(_ file: Teildatei) { try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent()) }
    /// Beim Start und mit „Alle eigenen Daten löschen“: Endete die App mitten im Teilen, liegt sonst noch eine Kopie da.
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

    final class Coordinator { var opened: Teildatei? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        guard let file, context.coordinator.opened != file else { return }
        context.coordinator.opened = file
        let sheet = UIActivityViewController(activityItems: [file.url], applicationActivities: nil), done = self.done
        sheet.completionWithItemsHandler = { [weak sheet] activity, completed, _, _ in
            if completed || activity == nil { done(file, completed); return }
            // Wer in einer App abbricht, steht meist wieder im Blatt und braucht die Datei noch. Erst danach ist es zu.
            Task { [weak sheet] in
                while sheet?.presentingViewController != nil { try? await Task.sleep(for: .milliseconds(200)) }
                done(file, false)
            }
        }
        sheet.popoverPresentationController?.sourceView = host.view
        // Nicht mitten im Zeichnen der Seite öffnen.
        DispatchQueue.main.async {
            // Die Seite kann inzwischen zu sein, oder eine andere liegt darüber. Dann öffnet sich nichts, und niemand meldete das Ende.
            if host.viewIfLoaded?.window == nil || host.presentedViewController != nil { done(file, false) } else { host.present(sheet, animated: true) }
        }
    }

    /// Mit der Seite geht auch ihre letzte Datei.
    static func dismantleUIViewController(_ host: UIViewController, coordinator: Coordinator) { if let file = coordinator.opened { Teilausgang.remove(file) } }
}
