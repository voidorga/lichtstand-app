import AVFoundation

/// Kurzer Ton am Ende der Pause, solange das Training zu sehen ist. Sonst meldet sich die Mitteilung.
/// Er mischt sich unter laufende Musik und schweigt, wenn das iPhone stumm ist.
@MainActor
enum KraftTon {
    private static var player: AVAudioPlayer?

    static func play() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        if player == nil { player = try? AVAudioPlayer(data: sound) }
        player?.currentTime = 0
        player?.play()
    }

    /// Zwei ansteigende Töne, selbst berechnet: So braucht es keine Datei und keine fremden Rechte.
    private static let sound: Data = {
        let rate = 22_050.0, tones: [Double] = [880, 1175], length = 0.18
        var samples: [Int16] = []
        for tone in tones {
            let count = Int(rate * length)
            for i in 0..<count {
                let time = Double(i) / rate, rise = min(1, time / 0.008), fall = min(1, (length - time) / 0.09)
                samples.append(Int16(sin(2 * .pi * tone * time) * rise * fall * 0.45 * Double(Int16.max)))
            }
        }
        var data = Data()
        func text(_ value: String) { data.append(contentsOf: Array(value.utf8)) }
        func number<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        // Kopf einer WAV-Datei: eine Spur, 16 Bit.
        text("RIFF"); number(36 + bytes); text("WAVEfmt "); number(UInt32(16)); number(UInt16(1)); number(UInt16(1))
        number(UInt32(rate)); number(UInt32(rate) * 2); number(UInt16(2)); number(UInt16(16)); text("data"); number(bytes)
        for sample in samples { number(sample) }
        return data
    }()
}
