import LichtstandKit
import LichtstandUI
import Photos
import SwiftUI

/// Legt ein Trainingsfoto oder ein geteiltes Bild auf Wunsch in die Fotos-App. Gefragt wird nur nach dem Recht, etwas hinzuzufügen: Die Mediathek selbst sieht Lichtstand nie.
/// Der einzige Weg dorthin (`Scripts/pruefe.sh`).
@MainActor @Observable final class Fotosicherung {
    private(set) var isBusy = false
    /// „Bild gesichert“ steht da. Hier und nicht in der Ansicht: Verschwindet die kurz unter einer anderen Seite, meldete sie sonst dasselbe Foto noch einmal.
    private(set) var showsSaved = false
    @ObservationIgnored private var notice: Task<Void, Never>?
    var isDenied = false
    var hasFailed = false

    enum Outcome { case saved, denied, failed, busy }
    static let deniedText = "Erlaub Lichtstand in den Einstellungen, Bilder zu deinen Fotos hinzuzufügen."
    static let failedText = "Das Bild ließ sich nicht sichern. Prüfe, ob auf deinem iPhone noch Platz ist."

    func save(_ photo: StoredPhoto) async {
        switch await save(photo.url, date: photo.date) { case .saved: tell(); case .failed: Haptic.warning.play(); case .denied, .busy: break }
    }

    /// `saved`: Das Bild liegt in der Fotos-App. Gemeldet wird es erst mit `tell`, falls danach noch etwas dazugehört.
    func save(_ file: URL, date: Date) async -> Outcome {
        guard !isBusy else { return .busy }
        isBusy = true
        defer { isBusy = false }
        guard await Self.isAllowed() else { isDenied = true; return .denied }
        do { try await Self.write(file, date: date); return .saved } catch { hasFailed = true; return .failed }
    }

    func tell() {
        Haptic.success.play()
        notice?.cancel()
        showsSaved = true
        AccessibilityNotification.Announcement("Bild gesichert").post()
        notice = Task {
            await Kurzmeldung.wait(.seconds(2.5))
            if !Task.isCancelled { showsSaved = false }
        }
    }

    private nonisolated static func isAllowed() async -> Bool {
        #if DEBUG
        if FotoBeispiel.holdsSaving { await Halt.bild.wait() }
        if FotoBeispiel.deniesLibrary { return false }
        #endif
        return switch await PHPhotoLibrary.requestAuthorization(for: .addOnly) { case .authorized, .limited: true; default: false }
    }

    private nonisolated static func write(_ url: URL, date: Date) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let asset = PHAssetCreationRequest.forAsset()
            asset.creationDate = date
            // Der eigene Dateiname nennt Zeit und Kennung, die gehen niemanden etwas an.
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = "Lichtstand.\(url.pathExtension)"
            asset.addResource(with: .photo, fileURL: url, options: options)
        }
    }
}

/// „Bild gesichert“, verschwindet von selbst.
struct FotosicherungMeldung: View {
    let saving: Fotosicherung
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack {
            if saving.showsSaved {
                FotoMeldung(text: "Bild gesichert") {
                    Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.Fitness.onSign).padding(.leading, Theme.Space.xs)
                }
                .transition(.opacity)
            }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.25), value: saving.showsSaved).allowsHitTesting(false)
    }
}

/// Was dasteht, wenn es nicht ging.
struct FotosicherungFrage: ViewModifier {
    @Bindable var saving: Fotosicherung
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .rueckfrage("Kein Zugriff auf Fotos", isPresented: $saving.isDenied) {
                Button("Einstellungen öffnen") { Haptic.tap.play(); if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); saving.isDenied = false }
            } message: { Text(Fotosicherung.deniedText) }
            .rueckfrage("Nicht gesichert", isPresented: $saving.hasFailed) {
                Button("OK", role: .cancel) { Haptic.tap.play(); saving.hasFailed = false }
            } message: { Text(Fotosicherung.failedText) }
    }
}
