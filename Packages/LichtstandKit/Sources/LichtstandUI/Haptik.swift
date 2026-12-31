#if canImport(SwiftUI)
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Einziges Vokabular für Haptik: je Art der Bedienung genau eine. Jeder Tipp spielt sofort, und zwar genau eine, darüber wacht `HapticTouch`.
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

    #if !os(iOS)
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
    #endif

    /// Spielt sofort, außer dieselbe Berührung hat schon gespielt, siehe `HapticTouch`. Auf dem iPhone gehen alle Wege hier durch.
    @MainActor public func play() {
        #if os(iOS)
        guard HapticTouch.allows(self) else { return }
        playOnItsOwn()
        #endif
    }

    /// Für etwas, das zu keiner Berührung gehört, etwa das Ende einer Pause. Spielt auch, wenn gerade jemand tippt.
    @MainActor public func playOnItsOwn() {
        #if os(iOS)
        #if DEBUG
        HapticTouch.report?(self)
        #endif
        switch self {
        case .tap: Self.light.impactOccurred(intensity: 0.8)
        case .select, .scrub: Self.selection.selectionChanged()
        case .toggle: Self.medium.impactOccurred(intensity: 0.8)
        case .slide: Self.rigid.impactOccurred(intensity: 0.45)
        case .success: Self.outcome.notificationOccurred(.success)
        case .warning: Self.outcome.notificationOccurred(.warning)
        }
        #endif
    }

    #if os(iOS)
    // Einmal angelegt: Ein neuer Geber je Tipp müsste erst anlaufen und käme spät.
    @MainActor private static let light = UIImpactFeedbackGenerator(style: .light)
    @MainActor private static let medium = UIImpactFeedbackGenerator(style: .medium)
    @MainActor private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    @MainActor private static let selection = UISelectionFeedbackGenerator()
    @MainActor private static let outcome = UINotificationFeedbackGenerator()
    /// Weckt den Geber, sobald ein Finger aufliegt.
    @MainActor static func wake() { light.prepare(); selection.prepare() }
    #endif
}

#if os(iOS)
/// Die Berührung, zu der eine Haptik gehört. Je Berührung zählt nur die erste für Tipp, Auswahl und Schalter: So wird nie etwas doppelt,
/// auch wenn Stil, Handlung und die neue Seite jede für sich spielen wollen. `Tippwache` in der App meldet Anfang und Ende.
@MainActor
public enum HapticTouch {
    private static var isDown = false
    private static var ended: TimeInterval = 0
    private static var played: (kind: Haptic, at: TimeInterval)?
    /// Die `Tippwache` hat gespielt, die App ist damit still, auch wenn ihr Teil auf einem langsamen iPhone später kommt.
    private static var isSettled = false
    #if DEBUG
    /// Zählt für Bedientests mit.
    public static var report: ((Haptic) -> Void)?
    #endif

    /// So lange nach dem Loslassen gehört noch alles zu dieser Berührung.
    static let echo: TimeInterval = 0.5
    private static var now: TimeInterval { CACurrentMediaTime() }

    public static func began() { isDown = true; played = nil; isSettled = false; Haptic.wake() }
    public static func finished() { isDown = false; ended = now }
    /// Für einen Tipp, den iOS bedient. Hat die App schon gespielt, bleibt es dabei.
    public static func settle(with kind: Haptic) {
        guard played == nil else { return }
        kind.play(); isSettled = true
    }

    static func allows(_ kind: Haptic) -> Bool {
        let time = now
        // Ohne Berührung, etwa mit VoiceOver oder wenn ein Ergebnis spät kommt, spielt alles.
        guard isDown || time - ended < echo else { return true }
        guard let last = played else {
            if [.tap, .select, .toggle].contains(kind) { played = (kind, time) }
            return true
        }
        switch kind {
        // Ein Fehler ist immer eine eigene Nachricht. Streichen und Schieben spielen je Schritt.
        case .warning, .scrub, .slide: return true
        // Plus und Minus gedrückt halten: jeder Schritt einmal.
        case .select:
            guard !isSettled, last.kind == .select, time - last.at > 0.05 else { return false }
            played = (kind, time)
            return true
        case .tap, .toggle, .success: return false
        }
    }
}
#endif

public extension Binding {
    /// Für `Picker`, `Stepper` und `DisclosureGroup`: spielt bei jeder Wahl und jedem Schritt. Setzt die App den Wert selbst, bleibt es still.
    @MainActor func haptic(_ kind: Haptic) -> Binding<Value> {
        Binding(get: { wrappedValue }, set: { new in
            MainActor.assumeIsolated { kind.play() }
            wrappedValue = new
        })
    }
}

public extension Binding where Value == Date {
    /// Für `DatePicker`: spielt, wenn jemand einen anderen Tag wählt. Bei der Uhrzeit spielt das Rad von iOS selbst.
    @MainActor func dayHaptic() -> Binding<Date> {
        Binding(get: { wrappedValue }, set: { new in
            if !Calendar.current.isDate(new, inSameDayAs: wrappedValue) { MainActor.assumeIsolated { Haptic.select.play() } }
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
    func haptic(_ kind: Haptic, trigger: some Equatable) -> some View { haptic(kind, trigger: trigger) { _, _ in true } }

    /// Spielt sie nur, wenn `isWanted` für den alten und neuen Wert zustimmt.
    func haptic<Value: Equatable>(_ kind: Haptic, trigger: Value, when isWanted: @escaping (Value, Value) -> Bool) -> some View {
        #if os(iOS)
        onChange(of: trigger) { old, new in if isWanted(old, new) { kind.play() } }
        #else
        sensoryFeedback(kind.feedback, trigger: trigger, condition: isWanted)
        #endif
    }

    /// An einen `Link`: Er hat keine Handlung, und ein eigener Stil verkleinerte in Listen die Tippfläche auf den Text.
    func linkHaptic() -> some View {
        environment(\.openURL, OpenURLAction { _ in MainActor.assumeIsolated { Haptic.tap.play() }; return .systemAction })
    }

    /// An etwas von iOS, das beim Tipp eine Seite öffnet und dafür keine Handlung hat, etwa `PhotosPicker` oder ein `Picker` mit eigener Seite.
    func openingHaptic() -> some View { simultaneousGesture(TapGesture().onEnded { Haptic.tap.play() }) }

    /// An das Ziel eines `NavigationLink`, den iOS zeichnet: Die Zeile hat keine Handlung, also spielt die Seite beim Aufgehen.
    func arrivalHaptic() -> some View { modifier(ArrivalHaptic()) }

    /// Für eigene Knopfstile: spielt beim Drücken. `nil` nur, wo `haptic(_:trigger:)` jeden Schritt spielt.
    func pressHaptic(_ kind: Haptic? = .tap, isPressed: Bool) -> some View {
        #if os(iOS)
        onChange(of: isPressed) { _, new in if new { kind?.play() } }
        #else
        sensoryFeedback(trigger: isPressed) { _, new in new ? kind?.feedback : nil }
        #endif
    }
}
#endif
