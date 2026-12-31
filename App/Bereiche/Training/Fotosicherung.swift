import LichtstandKit
import LichtstandUI
import Photos
import SwiftUI

/// Ein Auftrag an die Fotos-App, gemeinsam für alle Seiten. Solange er keine Antwort hat, beginnt kein zweiter, sonst läge das Bild am Ende doppelt in den Fotos.
@MainActor @Observable private final class Sicherungslauf {
    static let shared = Sicherungslauf()
    var isRunning = false
    /// Die Frist ist um, die Antwort steht noch aus.
    var isLate = false
}

/// Ob die Seite, auf der jemand „Sichern“ getippt hat, noch offen ist. Das Sichern läuft nach dem Schließen weiter, ein Merker der Ansicht selbst gilt dann nicht mehr.
@MainActor final class Seitenstand {
    private(set) var isClosed = false
    private var last: (text: String, time: ContinuousClock.Instant)?

    /// Solange die Seite offen ist, steht der Satz schon da (`FotosicherungFrage`, `isLate`). Ist sie zu, steht er als Hinweis über der App.
    func note(_ text: String, _ model: AppModel) { if isClosed { model.notice = text } else { last = (text, .now) } }
    func open() { isClosed = false }
    /// Gleitet die Seite gerade zu, gilt sie noch als offen. Ein Grund aus diesem Moment war kaum zu lesen und steht deshalb danach noch einmal über der App.
    /// `isCovered`: Sie liegt nur unter der Kamera oder einem großen Foto und kommt mit ihrem Grund wieder.
    func close(_ model: AppModel, isCovered: Bool = false) {
        isClosed = true
        if !isCovered, let last, last.time.duration(to: .now) < .seconds(1.5) { model.notice = last.text }
    }
}

/// Legt ein Trainingsfoto oder ein geteiltes Bild auf Wunsch in die Fotos-App. Gefragt wird nur nach dem Recht, etwas hinzuzufügen: Die Mediathek selbst sieht Lichtstand nie.
/// Der einzige Weg dorthin (`Scripts/pruefe.sh`).
@MainActor @Observable final class Fotosicherung {
    /// Gerade wird gesichert. Nach der Frist nicht mehr, dann lässt sich die Seite wieder bedienen, und dafür steht `lateText` da.
    var isBusy: Bool { run.isRunning && !run.isLate }
    var isLate: Bool { run.isLate }
    private var run: Sicherungslauf { .shared }
    /// „Bild gesichert“ steht da. Hier und nicht in der Ansicht: Verschwindet die kurz unter einer anderen Seite, meldete sie sonst dasselbe Foto noch einmal.
    private(set) var showsSaved = false
    @ObservationIgnored private var notice: Task<Void, Never>?
    var isDenied = false
    var hasFailed = false

    enum Outcome { case saved, denied, failed, busy }
    static let deniedText = "Erlaub Lichtstand in den Einstellungen, Bilder zu deinen Fotos hinzuzufügen."
    static let failedText = "Das Bild ließ sich nicht sichern. Prüfe, ob auf deinem iPhone noch Platz ist."
    /// Nicht „nicht gesichert“: iOS hat den Auftrag noch, und zurücknehmen lässt er sich nicht.
    static let lateText = "Das Sichern dauert ungewöhnlich lange. Das Bild kann noch in deinen Fotos ankommen. Kommt es nicht, starte Lichtstand neu."

    /// Läuft auch nach dem Schließen von `page` zu Ende. Was nicht ging, steht dann über der App.
    func save(_ photo: StoredPhoto, on page: Seitenstand, _ model: AppModel) async {
        switch await save(photo.url, date: photo.date, whenLate: { page.note(Self.lateText, model) }) {
        case .saved: tell()
        case .denied: page.note(Self.deniedText, model)
        case .failed: if !page.isClosed { Haptic.warning.play() }; page.note(Self.failedText, model)
        case .busy: break
        }
        // Liegt die Seite nur unter einer anderen, fragte sie beim Wiederkommen sonst noch einmal.
        if page.isClosed { isDenied = false; hasFailed = false }
    }

    /// `saved`: Das Bild liegt in der Fotos-App. Gemeldet wird es erst mit `tell`, falls danach noch etwas dazugehört.
    /// Endet erst mit der Antwort von iOS, auch lange nach der Frist. `whenLate`: Die Frist ist um.
    func save(_ file: URL, date: Date, whenLate: @escaping @MainActor () -> Void = {}) async -> Outcome {
        guard !run.isRunning else {
            if run.isLate { tellLate() }
            return .busy
        }
        run.isRunning = true
        let limit = Task {
            await Self.limit()
            guard !Task.isCancelled else { return }
            run.isLate = true
            tellLate(); whenLate()
        }
        defer { limit.cancel(); run.isRunning = false; run.isLate = false }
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

    private func tellLate() {
        Haptic.warning.play()
        AccessibilityNotification.Announcement(Self.lateText).post()
    }

    /// Zwanzig Sekunden, in denen Lichtstand vorn ist. Fragt iOS nach der Erlaubnis, ist die App so lange nicht aktiv: Wer die Frage liest, verbraucht nichts davon.
    private static func limit() async {
        #if DEBUG
        if FotoBeispiel.holdsSaving { await Halt.frist.wait(); return }
        #endif
        var left = 20
        while left > 0, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            if UIApplication.shared.applicationState == .active { left -= 1 }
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

/// „Wird gesichert“, solange es läuft, danach „Bild gesichert“, das verschwindet von selbst.
struct FotosicherungMeldung: View {
    let saving: Fotosicherung
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack {
            if saving.isBusy { notice("Wird gesichert", symbol: "square.and.arrow.down") } else if saving.showsSaved { notice("Bild gesichert", symbol: "checkmark") }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.25), value: saving.showsSaved).animation(reducesMotion ? nil : .easeOut(duration: 0.25), value: saving.isBusy)
        .allowsHitTesting(false)
    }

    private func notice(_ text: String, symbol: String) -> some View {
        FotoMeldung(text: text) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.Fitness.onSign).padding(.leading, Theme.Space.xs)
        }
        .transition(.opacity)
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
