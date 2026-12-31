import AVFoundation
import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

/// Zustand der Aufnahmeseite. Im Simulator gibt es keine Kamera, dort liefert `FotoBeispiel` die Fotos, nur im Debug-Bau.
@MainActor @Observable final class Kamera {
    enum Phase { case starting, live, denied, broken }

    private(set) var phase = Phase.starting
    private(set) var zooms: [KameraZoom] = []
    private(set) var zoom: KameraZoom?
    private(set) var hasFlash = false
    private(set) var canSwitch = false
    private(set) var isFront = false
    private(set) var isShooting = false
    var usesFlash = false
    @ObservationIgnored let device = KameraGeraet()
    /// Die Linse, die gerade läuft. An ihr richtet sich das laufende Bild aus.
    private(set) var lens: AVCaptureDevice?
    /// Die Seite ist zu. Eine Antwort danach startet nichts mehr.
    @ObservationIgnored private var isClosed = false

    /// Beim Öffnen und nach der Rückkehr aus den Einstellungen.
    func open() async {
        isClosed = false
        #if DEBUG
        if Probefoto.deniesCamera { phase = .denied; return }
        if FotoBeispiel.isOn {
            if zooms.isEmpty { zooms = [0.5, 1, 2].map { KameraZoom(shown: $0, factor: $0) }; zoom = zooms[1] }
            hasFlash = true; canSwitch = true; phase = .live
            return
        }
        #endif
        guard await EssenFotoKamera.isAllowed() else { phase = .denied; return }
        if await !start(front: isFront), !isClosed { phase = .broken }
    }

    /// Hält an, bis `open` wieder ruft.
    func close() { isClosed = true; device.stop() }

    /// `false`: Die andere Kamera startet nicht. Dann läuft die bisherige weiter, und nur wenn auch die nicht mehr geht, ist die Seite gesperrt.
    func switchSide() async -> Bool {
        guard !isShooting else { return true }
        let old = isFront
        #if DEBUG
        if FotoBeispiel.isOn { isFront.toggle(); return true }
        #endif
        if await start(front: !old) || isClosed { return true }
        if await !start(front: old), !isClosed { phase = .broken }
        return false
    }

    func choose(_ zoom: KameraZoom) { self.zoom = zoom; device.zoom(to: zoom.factor) }

    /// Die Bilddaten und ihre Zeit. `nil`: Es hat nicht geklappt.
    func shoot() async -> (data: Data, date: Date)? {
        guard phase == .live, !isShooting else { return nil }
        isShooting = true
        defer { isShooting = false }
        let date = Date()
        #if DEBUG
        if FotoBeispiel.isOn { return await FotoBeispiel.next()?.shot().map { (data: $0, date: date) } }
        #endif
        return await device.shoot(flash: usesFlash).map { (data: $0, date: date) }
    }

    private func start(front: Bool) async -> Bool {
        let facts = await device.start(isFront: front)
        guard !isClosed else { device.stop(); return false }
        guard let facts else { return false }
        // Dieselbe Linse behält ihre Stufe. Gesetzt wird sie jedes Mal, damit Anzeige und Gerät nie auseinanderlaufen.
        let kept = lens === facts.device ? facts.zooms.first { $0 == zoom } : nil
        isFront = front; lens = facts.device
        zooms = facts.zooms.count > 1 ? facts.zooms : []
        zoom = kept ?? facts.zooms.first { $0.shown == 1 }
        if let zoom { device.zoom(to: zoom.factor) }
        hasFlash = facts.hasFlash; canSwitch = facts.canSwitch
        if !hasFlash { usesFlash = false }
        phase = .live
        return true
    }
}

/// Das laufende Bild der Kamera.
struct KameraBild: UIViewRepresentable {
    let session: AVCaptureSession, lens: AVCaptureDevice?

    final class Flaeche: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var watch: NSKeyValueObservation?

        /// Nicht jede Kamera liefert von sich aus ein aufrechtes Bild, etwa die vordere der neuesten iPhones.
        func follow(_ lens: AVCaptureDevice?) {
            guard let lens, lens != rotation?.device else { return }
            let new = AVCaptureDevice.RotationCoordinator(device: lens, previewLayer: layer)
            rotation = new
            watch = new.observe(\.videoRotationAngleForHorizonLevelPreview) { [weak self] _, _ in DispatchQueue.main.async { self?.turn() } }
            turn()
        }
        private func turn() {
            guard let angle = rotation?.videoRotationAngleForHorizonLevelPreview, let link = preview?.connection, link.isVideoRotationAngleSupported(angle) else { return }
            link.videoRotationAngle = angle
        }
    }
    func makeUIView(context: Context) -> Flaeche {
        let view = Flaeche()
        view.preview?.videoGravity = .resizeAspectFill
        view.preview?.session = session
        return view
    }
    func updateUIView(_ view: Flaeche, context: Context) { view.follow(lens) }
}
