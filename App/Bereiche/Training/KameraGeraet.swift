@preconcurrency import AVFoundation

/// Eine Stufe des Zooms, wie iOS sie in seiner Kamera nennt: 0,5, 1 oder 2.
struct KameraZoom: Hashable, Sendable, Identifiable {
    /// `factor`: Wert für das Gerät. Bei mehreren Linsen zählt er von der weitesten an, deshalb ist er nicht `shown`.
    let shown: Double, factor: Double
    var id: Double { shown }
}

/// Die Kamera selbst, ohne Oberfläche. Alles daran läuft nacheinander in `queue`, deshalb hält sie weder die Seite noch die Uhr des Trainings an.
/// Kein Ton: Musik und der Ton am Pausenende bleiben, wie sie sind.
final class KameraGeraet: NSObject, @unchecked Sendable {
    struct Facts: @unchecked Sendable { let device: AVCaptureDevice, zooms: [KameraZoom], hasFlash: Bool, canSwitch: Bool }

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "trainingskamera")
    private var device: AVCaptureDevice?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var isWanted = false
    private var stops = 0
    private var shot: (done: @Sendable (Data?) -> Void, data: Data?)?

    override init() {
        super.init()
        session.automaticallyConfiguresApplicationAudioSession = false
        // Bricht iOS die Kamera ab, etwa weil ein anderer Dienst neu startet, geht sie von selbst weiter.
        NotificationCenter.default.addObserver(self, selector: #selector(restart), name: AVCaptureSession.runtimeErrorNotification, object: session)
    }

    /// `nil`: Es gibt keine Kamera, oder sie läuft nicht an.
    func start(isFront: Bool) async -> Facts? {
        await withCheckedContinuation { answer in
            queue.async {
                self.isWanted = true
                guard self.connect(isFront: isFront), let device = self.device else { answer.resume(returning: nil); return }
                if !self.session.isRunning { self.session.startRunning() }
                guard self.session.isRunning else { answer.resume(returning: nil); return }
                answer.resume(returning: Facts(device: device, zooms: isFront ? [] : Self.zooms(of: device), hasFlash: self.output.supportedFlashModes.contains(.on), canSwitch: Self.find(isFront: !isFront) != nil))
            }
        }
    }

    /// Eine laufende Aufnahme kommt noch an, erst danach hält die Kamera an: Wer gleich nach dem Auslösen schließt, verlöre sonst das Foto. Liefert iOS nichts, ist nach fünf Sekunden Schluss.
    func stop() {
        queue.async {
            self.isWanted = false; self.stops += 1
            guard self.shot != nil else { self.halt(); return }
            let stop = self.stops
            self.queue.asyncAfter(deadline: .now() + 5) { if !self.isWanted, self.stops == stop { self.halt(); self.finish() } }
        }
    }

    func zoom(to factor: Double) { queue.async { self.set(factor) } }

    /// Die Bilddaten, wie iOS sie liefert, noch mit allen Zusatzangaben. `nil`: Es hat nicht geklappt.
    func shoot(flash: Bool) async -> Data? {
        await withCheckedContinuation { answer in
            queue.async {
                // Ohne laufende Verbindung bräche iOS mit einer Ausnahme ab.
                guard self.shot == nil, self.session.isRunning, let link = self.output.connection(with: .video), link.isActive, link.isEnabled else { answer.resume(returning: nil); return }
                if let angle = self.rotation?.videoRotationAngleForHorizonLevelCapture, link.isVideoRotationAngleSupported(angle) { link.videoRotationAngle = angle }
                let settings = AVCapturePhotoSettings(), mode: AVCaptureDevice.FlashMode = flash ? .on : .off
                if self.output.supportedFlashModes.contains(mode) { settings.flashMode = mode }
                self.shot = (done: { answer.resume(returning: $0) }, data: nil)
                self.output.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    // MARK: In der Warteschlange

    @objc private func restart() { queue.async { if self.isWanted, !self.session.isRunning { self.session.startRunning() } } }

    private func halt() { if session.isRunning { session.stopRunning() } }

    /// Antwortet genau einmal, auch wenn die Seite mitten in der Aufnahme schließt.
    private func finish() {
        guard let shot else { return }
        self.shot = nil
        if !isWanted { halt() }
        shot.done(shot.data)
    }

    private func connect(isFront: Bool) -> Bool {
        if let device, !session.inputs.isEmpty, (device.position == .front) == isFront { return true }
        guard let new = Self.find(isFront: isFront), let input = try? AVCaptureDeviceInput(device: new) else { return false }
        session.beginConfiguration()
        let old = session.inputs
        for part in old { session.removeInput(part) }
        if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        guard session.canAddInput(input) else {
            // Die bisherige Kamera bleibt an.
            for part in old where session.canAddInput(part) { session.addInput(part) }
            session.commitConfiguration()
            return false
        }
        session.addInput(input)
        if !session.outputs.contains(output) {
            guard session.canAddOutput(output) else { session.commitConfiguration(); return false }
            session.addOutput(output)
        }
        session.commitConfiguration()
        device = new
        rotation = AVCaptureDevice.RotationCoordinator(device: new, previewLayer: nil)
        if let normal = Self.zooms(of: new).first(where: { $0.shown == 1 }) { set(normal.factor) }
        return true
    }

    private func set(_ factor: Double) {
        guard let device, (try? device.lockForConfiguration()) != nil else { return }
        device.videoZoomFactor = min(max(CGFloat(factor), device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
        device.unlockForConfiguration()
    }

    /// Hinten zuerst, was mehrere Linsen zusammenfasst: Damit wechselt iOS beim Zoomen von selbst die passende.
    private static func find(isFront: Bool) -> AVCaptureDevice? {
        let kinds: [AVCaptureDevice.DeviceType] = isFront ? [.builtInTrueDepthCamera, .builtInWideAngleCamera] : [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        let position: AVCaptureDevice.Position = isFront ? .front : .back
        for kind in kinds { if let found = AVCaptureDevice.default(kind, for: .video, position: position) { return found } }
        return nil
    }

    private static func zooms(of device: AVCaptureDevice) -> [KameraZoom] {
        let scale = Double(device.displayVideoZoomFactorMultiplier), range = Double(device.minAvailableVideoZoomFactor)...Double(device.maxAvailableVideoZoomFactor)
        guard scale > 0 else { return [] }
        return [0.5, 1, 2].map { KameraZoom(shown: $0, factor: $0 / scale) }.filter { range.contains($0.factor) }
    }
}

extension KameraGeraet: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { self.shot?.data = data }
    }
    /// Kommt immer als Letztes, auch nach einem Fehler.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) { queue.async { self.finish() } }
}
