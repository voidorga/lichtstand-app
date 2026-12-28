#if canImport(SwiftUI)
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Einziges Vokabular für Haptik: je Art der Bedienung genau eine. Eine Handlung, eine Haptik.
/// Knopfstile bringen `tap` von selbst mit. Knöpfe, die iOS zeichnet (Kopfleiste, Menü, Rückfrage, Formularzeile, `.glass`), rufen in ihrer Handlung `play()`.
/// Alles andere hängt `haptic(_:trigger:)` an. `Toggle`, `Slider` und Auswahlräder von iOS spielen laut Apple selbst, dort nichts ergänzen.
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
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        #endif
    }
}

public extension Binding where Value: Equatable {
    /// Für `Picker` und Kalender: spielt, wenn jemand etwas anderes wählt. Setzt die App den Wert selbst, bleibt es still.
    @MainActor func haptic(_ kind: Haptic) -> Binding<Value> {
        Binding(get: { wrappedValue }, set: { new in
            if new != wrappedValue { MainActor.assumeIsolated { kind.play() } }
            wrappedValue = new
        })
    }
}

/// Die Seite ist noch nie erschienen. Kommt jemand von weiter hinten zurück, bleibt es still.
private struct ArrivalHaptic: ViewModifier {
    @State private var hasArrived = false
    func body(content: Content) -> some View { content.haptic(.tap, trigger: hasArrived).onAppear { hasArrived = true } }
}

public extension View {
    /// Spielt die Haptik, sobald sich `trigger` ändert.
    func haptic(_ kind: Haptic, trigger: some Equatable) -> some View { sensoryFeedback(kind.feedback, trigger: trigger) }

    /// Spielt sie nur, wenn `isWanted` für den alten und neuen Wert zustimmt.
    func haptic<Value: Equatable>(_ kind: Haptic, trigger: Value, when isWanted: @escaping (Value, Value) -> Bool) -> some View {
        sensoryFeedback(kind.feedback, trigger: trigger, condition: isWanted)
    }

    /// An das Ziel eines `NavigationLink`, den iOS zeichnet: Die Zeile hat keine Handlung, also spielt die Seite beim Aufgehen.
    func arrivalHaptic() -> some View { modifier(ArrivalHaptic()) }

    /// Für eigene Knopfstile: spielt beim Drücken. `nil`, wo die Auswahl selbst schon etwas spielt, sonst käme es doppelt.
    func pressHaptic(_ kind: Haptic? = .tap, isPressed: Bool) -> some View {
        sensoryFeedback(trigger: isPressed) { _, new in new ? kind?.feedback : nil }
    }
}
#endif
