#if canImport(SwiftUI)
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Einziges Vokabular für Haptik: je Art der Bedienung genau eine. Knopfstile bringen `tap` von selbst mit, alles andere hängt `haptic(_:trigger:)` an.
/// Schalter und Regler von iOS (`Toggle`, `Slider`) werden dort ergänzt, wo sie nicht schon selbst etwas spielen.
public enum Haptic: Sendable, CaseIterable {
    /// Knopf oder Karte gedrückt.
    case tap
    /// Eine von mehreren Möglichkeiten gewählt, ein Tag gewechselt, ein Schritt mit Plus oder Minus.
    case select
    /// Selbst gezeichneter Schalter oder Haken umgelegt.
    case toggle
    /// Ein Schritt am Schieberegler.
    case slide
    /// Im Diagramm auf den nächsten Punkt gestrichen. Spielt `scrub(_:at:)` von selbst.
    case scrub
    /// Ein Wert schlägt beim Berechnen in der Einrichtung in die Kugel ein. Kräftiger als alles, was ein Tipp auslöst.
    case strike
    /// Danach füllt die Kugel den Bildschirm: der stärkste Schlag der App.
    case burst
    /// Gespeichert, geschafft.
    case success
    /// Etwas ging nicht oder braucht Aufmerksamkeit.
    case warning

    var feedback: SensoryFeedback {
        switch self {
        case .tap: .impact(weight: .light, intensity: 0.8)
        case .select, .scrub: .selection
        case .toggle: .impact(flexibility: .solid, intensity: 0.8)
        case .slide: .impact(flexibility: .rigid, intensity: 0.45)
        case .strike: .impact(weight: .heavy, intensity: 0.8)
        case .burst: .impact(weight: .heavy, intensity: 1)
        case .success: .success
        case .warning: .warning
        }
    }

    /// Spielt sofort. Für Handlungen von Knöpfen, die iOS selbst zeichnet: Ein eigener Stil änderte dort Aussehen und Tippfläche.
    /// Dieselben Muster wie in `feedback`, nur ohne Ansicht.
    @MainActor public func play() {
        #if os(iOS)
        switch self {
        case .tap: UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.8)
        case .select, .scrub: UISelectionFeedbackGenerator().selectionChanged()
        case .toggle: UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.8)
        case .slide: UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.45)
        case .strike: UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.8)
        case .burst:
            // Stärker als `.heavy` mit voller Kraft gibt es nicht. Zwei so dicht hintereinander fühlen sich wie ein einziger, wuchtigerer Schlag an.
            let hammer = UIImpactFeedbackGenerator(style: .heavy)
            hammer.impactOccurred(intensity: 1)
            Task { try? await Task.sleep(for: .milliseconds(60)); hammer.impactOccurred(intensity: 1) }
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        #endif
    }
}

public extension View {
    /// Spielt die Haptik, sobald sich `trigger` ändert.
    func haptic(_ kind: Haptic, trigger: some Equatable) -> some View { sensoryFeedback(kind.feedback, trigger: trigger) }

    /// Spielt sie nur, wenn `isWanted` für den alten und neuen Wert zustimmt.
    func haptic<Value: Equatable>(_ kind: Haptic, trigger: Value, when isWanted: @escaping (Value, Value) -> Bool) -> some View {
        sensoryFeedback(kind.feedback, trigger: trigger, condition: isWanted)
    }

    /// Für eigene Knopfstile: spielt beim Drücken. `nil`, wo die Auswahl selbst schon etwas spielt, sonst käme es doppelt.
    func pressHaptic(_ kind: Haptic? = .tap, isPressed: Bool) -> some View {
        sensoryFeedback(trigger: isPressed) { _, new in new ? kind?.feedback : nil }
    }
}
#endif
