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
    /// Die eine Seite, auf der `lateText` steht. `nil`: Er stand als Hinweis über der App.
    var latePage: Seitenstand?
}

/// Ob eine Seite mit „Sichern“ gerade zu sehen ist, gemeldet vom `Seitenmelder`. Was dort läuft, geht nach dem Schließen weiter, ein Merker der Ansicht selbst gilt dann nicht mehr.
@MainActor final class Seitenstand {
    private var isOpen = true
    /// Etwas liegt darüber, ein Blatt genauso wie eine ganze Seite. Unter einem Blatt gilt die Seite für SwiftUI weiter als offen, und eine Rückfrage daran erschiene nicht.
    fileprivate var isCovered = false
    private var last: (text: String, time: ContinuousClock.Instant)?
    var isSeen: Bool { isOpen && !isCovered }

    /// `true`: Die Seite ist zu sehen und zeigt `text` selbst, mit eigener Haptik und Ansage. Sonst steht er schon als Hinweis über der App, und der bringt beides mit.
    func shows(_ text: String, _ model: AppModel) -> Bool {
        guard isSeen else { model.notice = text; return false }
        last = (text, .now)
        return true
    }
    /// Der Grund gilt nicht mehr, etwa weil die Person es noch einmal versucht.
    func forget() { last = nil }
    fileprivate func open() { isOpen = true }
    /// Gleitet die Seite gerade zu, gilt sie noch als offen. Ein Grund aus diesem Moment war kaum zu lesen und steht deshalb danach noch einmal über der App.
    /// Unter etwas anderem nicht: Dann kommt sie mit ihrem Grund wieder.
    fileprivate func close(_ model: AppModel) {
        isOpen = false
        if !isCovered, let last, last.time.duration(to: .now) < .seconds(1.5) { model.notice = last.text }
    }
}

/// Gehört an jede Seite mit `Seitenstand`. `isCovered`: alles, was diese Seite über sich öffnet, auch eine Rückfrage: Eine zweite zeigte iOS darüber nicht.
struct Seitenmelder: ViewModifier {
    let page: Seitenstand, isCovered: Bool
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .onAppear { page.open() }.onDisappear { page.close(model) }
            .onChange(of: isCovered, initial: true) { _, isCovered in page.isCovered = isCovered }
    }
}

/// Legt ein Trainingsfoto oder ein geteiltes Bild auf Wunsch in die Fotos-App. Gefragt wird nur nach dem Recht, etwas hinzuzufügen: Die Mediathek selbst sieht Lichtstand nie.
/// Der einzige Weg dorthin (`Scripts/pruefe.sh`).
@MainActor @Observable final class Fotosicherung {
    /// Gerade wird gesichert. Nach der Frist nicht mehr, dann lässt sich die Seite wieder bedienen, und dafür steht `lateText` da.
    var isBusy: Bool { run.isRunning && !run.isLate }
    /// Ob `lateText` auf dieser Seite steht. Alle Seiten teilen sich den Auftrag, der Satz steht trotzdem nur an einer Stelle.
    func isLate(on page: Seitenstand) -> Bool { run.latePage === page }
    private var run: Sicherungslauf { .shared }
    /// „Bild gesichert“ steht da. Hier und nicht in der Ansicht: Verschwindet die kurz unter einer anderen Seite, meldete sie sonst dasselbe Foto noch einmal.
    private(set) var showsSaved = false
    @ObservationIgnored private var notice: Task<Void, Never>?
    var isDenied = false
    var hasFailed = false

    private enum Outcome { case saved, denied, failed, busy }
    static let deniedText = "Erlaub Lichtstand in den Einstellungen, Bilder zu deinen Fotos hinzuzufügen."
    static let failedText = "Das Bild ließ sich nicht sichern. Prüfe, ob auf deinem iPhone noch Platz ist."
    /// Nicht „nicht gesichert“: iOS hat den Auftrag noch, und zurücknehmen lässt er sich nicht.
    static let lateText = "Das Sichern dauert ungewöhnlich lange. Das Bild kann noch in deinen Fotos ankommen. Kommt es nicht, starte Lichtstand neu."

    func save(_ photo: StoredPhoto, on page: Seitenstand, _ model: AppModel) async { await save(photo.url, date: photo.date, on: page, model) { true } }

    /// Läuft auch nach dem Schließen von `page` zu Ende, endet erst mit der Antwort von iOS, auch lange nach der Frist. Was nicht ging, steht genau einmal da: auf `page` oder, wenn sie nicht zu sehen ist, über der App.
    /// `keep`: was nach dem Sichern noch dazugehört. `false`: Es hat nicht geklappt und steht schon da, dann heißt es nicht „Bild gesichert“.
    func save(_ file: URL, date: Date, on page: Seitenstand, _ model: AppModel, then keep: @MainActor () async -> Bool) async {
        switch await hand(file, date: date, on: page, model) {
        case .saved: if await keep() { tell() }
        // Nur auf einer Seite, die zu sehen ist. Sonst fragte sie beim Wiederkommen noch einmal.
        case .denied: if page.shows(Self.deniedText, model) { isDenied = true; Haptic.warning.play() }
        case .failed: if page.shows(Self.failedText, model) { hasFailed = true; Haptic.warning.play() }
        case .busy: break
        }
    }

    private func hand(_ file: URL, date: Date, on page: Seitenstand, _ model: AppModel) async -> Outcome {
        guard !run.isRunning else {
            if run.isLate { tellLate(on: page, model) }
            return .busy
        }
        run.isRunning = true
        let limit = Task {
            await Self.limit()
            guard !Task.isCancelled else { return }
            run.isLate = true
            tellLate(on: page, model)
        }
        defer { limit.cancel(); run.isRunning = false; run.isLate = false; run.latePage = nil }
        guard await Self.isAllowed() else { return .denied }
        do { try await Self.write(file, date: date); return .saved } catch { return .failed }
    }

    private func tell() {
        Haptic.success.play()
        notice?.cancel()
        showsSaved = true
        AccessibilityNotification.Announcement("Bild gesichert").post()
        notice = Task {
            await Kurzmeldung.wait(.seconds(2.5))
            if !Task.isCancelled { showsSaved = false }
        }
    }

    /// Wer noch einmal „Sichern“ tippt, solange die Antwort aussteht, bekommt den Satz dorthin.
    private func tellLate(on page: Seitenstand, _ model: AppModel) {
        guard page.shows(Self.lateText, model) else { return }
        run.latePage = page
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
