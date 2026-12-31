#if canImport(SwiftUI)
import SwiftUI

/// Wie ein `ScoreRing` erscheint.
public enum RingEntrance: Sendable {
    /// Der Bogen füllt sich, die Zahl steht gleich da.
    case fills
    /// Bogen und Zahl zählen zusammen hoch, am Ende der Einrichtung.
    case counts
    /// Er steht sofort fertig da, z. B. als Kopie eines Rings, der schon zu sehen war.
    case stands
}

private struct RingEntranceKey: EnvironmentKey { static let defaultValue = RingEntrance.fills }

public extension EnvironmentValues {
    /// Gilt für jeden Ring darunter.
    var ringEntrance: RingEntrance { get { self[RingEntranceKey.self] } set { self[RingEntranceKey.self] = newValue } }
}

/// Ganze Zahl, die mit der Animation mitläuft.
struct RingCount: View, Animatable {
    var value: Double
    nonisolated var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text(verbatim: "\(Int(value.rounded()))") }
}
#endif
