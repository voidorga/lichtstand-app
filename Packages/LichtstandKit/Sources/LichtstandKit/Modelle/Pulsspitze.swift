import Foundation

/// Höchster Puls, der in einem Training mindestens eine Minute lang gehalten wurde. Der Verlauf aus Apple Health reicht nur 60 Tage zurück,
/// deshalb merkt sich die App diesen einen Wert je Training.
public struct PulsePeak: Codable, Sendable, Identifiable, Hashable {
    /// Kennung des Trainings.
    public var id: UUID, date: Date, bpm: Double
    /// Von der Person verworfen, etwa nach einem Messfehler. Bleibt gemerkt, sonst käme der Wert beim nächsten Lesen zurück.
    public var isDismissed: Bool
    public init(id: UUID, date: Date, bpm: Double, isDismissed: Bool = false) { self.id = id; self.date = date; self.bpm = bpm; self.isDismissed = isDismissed }
}

public extension [PulsePeak] {
    /// So viele nicht verworfene bleiben höchstens, die höchsten zuerst. Ältere niedrige ändern den Maximalpuls nie.
    internal static var limit: Int { 200 }

    /// Neu gelesene Werte dazu. Dasselbe Training steht nur einmal da, der neue Wert gilt, ein verworfenes bleibt verworfen,
    /// auch wenn es später mit anderer Kennung aus einer zweiten App kommt.
    func merged(with fresh: [PulsePeak]) -> [PulsePeak] {
        var known: [UUID: PulsePeak] = [:]
        for peak in self { known[peak.id] = peak }
        let dismissed = filter(\.isDismissed).map(\.date)
        for var peak in fresh {
            peak.isDismissed = known[peak.id]?.isDismissed ?? dismissed.contains { abs($0.timeIntervalSince(peak.date)) < 300 }
            known[peak.id] = peak
        }
        let sorted = known.values.sorted { ($0.bpm, $1.date, $0.id.uuidString) > ($1.bpm, $0.date, $1.id.uuidString) }
        let kept = Array(sorted.filter { !$0.isDismissed }.prefix(Self.limit)) + sorted.filter(\.isDismissed)
        return kept.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
    }

    /// Der höchste, der bis `end` erreicht war. Bei gleichen zählt der frühere.
    func highest(before end: Date = .distantFuture) -> PulsePeak? {
        filter { !$0.isDismissed && $0.date < end && HeartZones.plausiblePeak.contains($0.bpm) }.max { ($0.bpm, $1.date) < ($1.bpm, $0.date) }
    }

    mutating func dismiss(_ peak: PulsePeak) {
        var gone = peak; gone.isDismissed = true
        if let index = firstIndex(where: { $0.id == peak.id }) { self[index] = gone } else { append(gone) }
    }
    mutating func restoreDismissed() { for index in indices { self[index].isDismissed = false } }
}
