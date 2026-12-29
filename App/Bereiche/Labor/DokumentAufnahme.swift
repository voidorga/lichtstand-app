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
    @ViewBuilder let title: () -> Title

    var body: some View {
        Menu {
            // Im Simulator gibt es keinen Scanner.
            if VNDocumentCameraViewController.isSupported { Button("Scannen", systemImage: "doc.viewfinder") { source = .scan } }
            Button("Fotos auswählen", systemImage: "photo.on.rectangle") { source = .photos }
            Button("Datei auswählen", systemImage: "folder") { source = .file }
            #if DEBUG
            if Pruefansicht.addsSampleDocument { Button("Probedokument", systemImage: "doc") { source = .sample } }
            #endif
        } label: { title() }
    }
}

extension View {
    /// Öffnet, was zur Quelle gehört, und legt das Gewählte ab. `isWorking` ist wahr, solange das dauert.
    func dokumentAufnahme(_ source: Binding<DokumentQuelle?>, isWorking: Binding<Bool>, added: @escaping (HealthDocument) -> Void) -> some View {
        modifier(DokumentAufnahme(source: source, isWorking: isWorking, added: added))
    }
}

private struct DokumentAufnahme: ViewModifier {
    @Binding var source: DokumentQuelle?
    @Binding var isWorking: Bool
    let added: (HealthDocument) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var showsScanner = false
    @State private var showsPhotos = false
    @State private var showsFiles = false
    @State private var picked: [PhotosPickerItem] = []
    /// Abgelegt wird erst, wenn der Scanner zu ist.
    @State private var scanned: [UIImage] = []
    @State private var problem: String?
    @State private var isDenied = false
    @State private var successes = 0

    func body(content: Content) -> some View {
        content
            .onChange(of: source) { if let source { self.source = nil; open(source) } }
            .fullScreenCover(isPresented: $showsScanner, onDismiss: keepScan) {
                Dokumentscanner { pages in
                    showsScanner = false
                    if let pages { scanned = pages } else { problem = "Der Scan ist fehlgeschlagen. Versuch es noch einmal oder wähle ein Foto aus." }
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showsPhotos, selection: $picked, maxSelectionCount: 20, selectionBehavior: .ordered, matching: .images)
            .onChange(of: picked) { if !picked.isEmpty { let items = picked; picked = []; keepPhotos(items) } }
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.pdf, .image]) { result in
                switch result {
                case .success(let url): keep { try await Task.detached(priority: .userInitiated) { try Dokumentleser.file(url) }.value }
                case .failure: problem = DokumentFehler.unreadable.errorDescription
                }
            }
            .rueckfrage("Das hat nicht geklappt", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }), presenting: problem) { _ in
                Button("OK", role: .cancel) { problem = nil }
            } message: { Text($0) }
            .rueckfrage("Kein Zugriff auf die Kamera", isPresented: $isDenied) {
                Button("Einstellungen öffnen") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Abbrechen", role: .cancel) { isDenied = false }
            } message: { Text("Erlaube sie in den iPhone-Einstellungen oder wähle ein Foto aus.") }
            .haptic(.warning, trigger: problem != nil) { _, new in new }
            .haptic(.success, trigger: successes)
    }

    private func open(_ source: DokumentQuelle) {
        Haptic.tap.play()
        switch source {
        case .scan: Task { if await EssenFotoKamera.isAllowed() { showsScanner = true } else { isDenied = true } }
        case .photos: showsPhotos = true
        case .file: showsFiles = true
        #if DEBUG
        case .sample:
            let sample = HealthDocument(title: "Probe", kind: .letter, added: Date(), pages: 1)
            keep { NeuesDokument(pdf: Musterdokument.pdf(sample), pages: 1, title: "Probedokument", checksum: "probe") }
        #endif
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
                guard let data = try? await item.loadTransferable(type: Data.self) else { throw DokumentFehler.unreadable }
                photos.append(data)
            }
            let all = photos
            return try await Task.detached(priority: .userInitiated) { try Dokumentleser.photos(all) }.value
        }
    }

    private func keep(_ read: @escaping @MainActor () async throws -> NeuesDokument) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let document = try await Dokumentmappe.shared.add(try await read(), to: model)
                successes += 1
                added(document)
            } catch { problem = (error as? DokumentFehler ?? .unreadable).errorDescription }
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
