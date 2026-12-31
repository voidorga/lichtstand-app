import LichtstandKit
import LichtstandUI
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// Woher ein neues Dokument kommt.
enum DokumentQuelle: Hashable {
    case scan, photos, file
    #if DEBUG
    /// Nur für Tests: ein selbst gezeichnetes PDF statt der Auswahl von iOS.
    case sample
    #endif
}

/// Menü zum Hinzufügen: Scan, Fotos oder Datei.
struct DokumentMenue<Title: View>: View {
    @Binding var source: DokumentQuelle?
    /// Bietet zusätzlich an, ein schon abgelegtes Dokument zu nehmen.
    var pick: (() -> Void)?
    @ViewBuilder let title: () -> Title

    var body: some View {
        Menu {
            // Im Simulator gibt es keinen Scanner.
            if VNDocumentCameraViewController.isSupported { Button("Scannen", systemImage: "doc.viewfinder") { Haptic.tap.play(); source = .scan } }
            Button("Fotos auswählen", systemImage: "photo.on.rectangle") { Haptic.tap.play(); source = .photos }
            Button("Datei auswählen", systemImage: "folder") { Haptic.tap.play(); source = .file }
            if let pick { Button("Abgelegtes Dokument", systemImage: "tray.full", action: { Haptic.tap.play(); pick() }) }
            #if DEBUG
            if Pruefansicht.addsSampleDocument || Pruefansicht.sampleReport != nil { Button("Probedokument", systemImage: "doc") { Haptic.tap.play(); source = .sample } }
            #endif
        } label: { title() }
    }
}

extension View {
    /// Öffnet, was zur Quelle gehört, und legt das Gewählte ab. `isWorking` ist wahr, solange das dauert.
    /// `takesKnown`: Liegt dasselbe Dokument schon da, gilt es als gewählt. Sonst kommt ein Hinweis.
    func dokumentAufnahme(_ source: Binding<DokumentQuelle?>, isWorking: Binding<Bool>, takesKnown: Bool = false, added: @escaping (HealthDocument) -> Void) -> some View {
        modifier(DokumentAufnahme(source: source, isWorking: isWorking, takesKnown: takesKnown, added: added))
    }
}

private struct DokumentAufnahme: ViewModifier {
    @Binding var source: DokumentQuelle?
    @Binding var isWorking: Bool
    let takesKnown: Bool
    let added: (HealthDocument) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var showsScanner = false
    @State private var showsPhotos = false
    @State private var showsFiles = false
    @State private var picked: [PhotosPickerItem] = []
    /// Abgelegt wird erst, wenn der Scanner zu ist.
    @State private var scanned: [UIImage] = []
    @State private var isDenied = false
    @State private var successes = 0
    /// So viele Seiten lagen übereinander, bevor die Auswahl aufging.
    @State private var depth = 0

    func body(content: Content) -> some View {
        content
            .onChange(of: source) { if let source { self.source = nil; open(source) } }
            .fullScreenCover(isPresented: $showsScanner, onDismiss: keepScan) {
                Dokumentscanner { pages in
                    showsScanner = false
                    if let pages { scanned = pages } else { tell("Der Scan ist fehlgeschlagen. Versuch es noch einmal oder wähle ein Foto aus.") }
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showsPhotos, selection: $picked, maxSelectionCount: 20, selectionBehavior: .ordered, matching: .images)
            .onChange(of: picked) { if !picked.isEmpty { let items = picked; picked = []; keepPhotos(items) } }
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.pdf, .image]) { result in
                switch result {
                case .success(let url): keep { try await Task.detached(priority: .userInitiated) { try Dokumentleser.file(url) }.value }
                case .failure: tell(DokumentFehler.unreadable.localizedDescription)
                }
            }
            .rueckfrage("Kein Zugriff auf die Kamera", isPresented: $isDenied) {
                Button("Einstellungen öffnen") { Haptic.tap.play(); if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); isDenied = false }
            } message: { Text("Erlaube sie in den iPhone-Einstellungen oder wähle ein Foto aus.") }
            .haptic(.success, trigger: successes)
    }

    /// Über allem, denn die Seite kann inzwischen zu sein, und eine Auswahl, die gerade schließt, verschluckt einen eigenen Hinweis.
    private func tell(_ text: String) { model.tell(text, title: "Nicht abgelegt", haptic: .warning) }

    private func open(_ source: DokumentQuelle) {
        depth = Self.covers.count
        switch source {
        case .scan: Task { if await EssenFotoKamera.isAllowed() { showsScanner = true } else { isDenied = true } }
        case .photos: showsPhotos = true
        case .file: showsFiles = true
        #if DEBUG
        case .sample:
            if let report = Pruefansicht.sampleReport { keep { try report.document() }; return }
            let sample = HealthDocument(title: "Probe", kind: .letter, added: Date(), pages: 1)
            keep { NeuesDokument(pdf: Musterdokument.pdf(sample), pages: 1, title: "Probedokument", checksum: "probe") }
        #endif
        }
    }

    /// Alles, was gerade über den Fenstern liegt.
    private static var covers: [UIViewController] {
        var all: [UIViewController] = []
        for window in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows) {
            var next = window.rootViewController?.presentedViewController
            while let cover = next { all.append(cover); next = cover.presentedViewController }
        }
        return all
    }

    /// Solange die Auswahl von iOS noch schließt, ginge das nächste Blatt nicht auf. Höchstens drei Sekunden.
    private func untilClosed() async {
        for _ in 0..<60 {
            let covers = Self.covers
            if covers.count <= depth, !covers.contains(where: { $0.isBeingDismissed || $0.isBeingPresented }) { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func keepScan() {
        guard !scanned.isEmpty else { return }
        let images = scanned; scanned = []
        keep {
            try await Task.detached(priority: .userInitiated) {
                try Dokumentleser.scan(images.map { image in
                    guard let page = autoreleasepool(invoking: { Dokumentleser.page(image) }) else { throw DokumentFehler.unreadable }
                    return page
                })
            }.value
        }
    }

    private func keepPhotos(_ items: [PhotosPickerItem]) {
        keep {
            var photos: [Data] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else { throw DokumentFehler.notLoaded }
                photos.append(data)
            }
            let all = photos
            return try await Task.detached(priority: .userInitiated) { try Dokumentleser.photos(all) }.value
        }
    }

    private func keep(_ read: @escaping @MainActor () async throws -> NeuesDokument) {
        guard !isWorking else { return }
        isWorking = true
        let generation = model.dataGeneration
        Task {
            defer { isWorking = false }
            do {
                let new = try await read(), known = takesKnown && model.dataGeneration == generation ? model.data.documents.twin(of: new.checksum) : nil
                let document: HealthDocument
                if let known { document = known } else { document = try await Dokumentmappe.shared.add(new, to: model, generation: generation) }
                await untilClosed()
                successes += 1
                added(document)
            } catch { tell((error as? DokumentFehler ?? .unreadable).localizedDescription) }
        }
    }
}

/// Dokumentenscanner von iOS. Leere Liste: abgebrochen, `nil`: Fehler.
private struct Dokumentscanner: UIViewControllerRepresentable {
    let done: ([UIImage]?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let scanner = VNDocumentCameraViewController()
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: VNDocumentCameraViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let done: ([UIImage]?) -> Void
        init(done: @escaping ([UIImage]?) -> Void) { self.done = done }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { done([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { done(nil) }
    }
}
