import LichtstandUI
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Sieht jeder Berührung zu und nimmt keine an sich. Sie sagt der Haptik, welche Berührung gerade läuft, damit keine doppelt kommt (`HapticTouch`),
/// und spielt für das, was iOS ohne Handlung der App bedient: Zurück, ein Menü öffnen, ein Textfeld, das Datum aufklappen, die Suche.
private final class Tippwache: UIGestureRecognizer {
    private var start = CGPoint.zero, began: TimeInterval = 0, system: Haptic?
    private weak var finger: UITouch?

    init() {
        super.init(target: nil, action: nil)
        name = "tippwache"
        cancelsTouchesInView = false; delaysTouchesBegan = false; delaysTouchesEnded = false
    }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        // Zwei Finger zugleich sind eine Berührung. Liegt einer nur auf, zählt der Tipp des anderen für sich.
        guard let touch = touches.first, finger == nil || touch.timestamp - began > 0.05 else { return }
        finger = touch; start = touch.location(in: nil); began = touch.timestamp
        // Schon jetzt nachsehen: Beim Loslassen hat das Feld den Cursor vielleicht schon.
        system = Self.playedByIOS(touch.view, at: start)
        HapticTouch.began()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let system, let touch = finger, touches.contains(touch), touch.timestamp - began < 0.8 {
            let end = touch.location(in: nil)
            if hypot(end.x - start.x, end.y - start.y) < 10 { HapticTouch.settle(with: system) }
        }
        finish(touches, event)
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(touches, event) }

    private func finish(_ touches: Set<UITouch>, _ event: UIEvent) {
        // Ein anderer Finger, der noch aufliegt, hält die Berührung nicht offen.
        if let finger, touches.contains(finger) { HapticTouch.finished() }
        let isOver = (event.touches(for: self) ?? []).allSatisfy { $0.phase == .ended || $0.phase == .cancelled }
        guard isOver else { return }
        state = .failed
    }
    /// Ruft iOS nach jeder Berührung, auch wenn es sie ohne Ende verwirft.
    override func reset() {
        super.reset()
        if finger != nil { HapticTouch.finished() }
        finger = nil; system = nil
    }

    /// Was hier spielen soll, weil die App von dem Tipp nichts erfährt. Hat der Knopf doch eine Handlung, bleibt sie danach still.
    private static func playedByIOS(_ view: UIView?, at place: CGPoint) -> Haptic? {
        var current = view, isOnControl = false, isOnButton = false
        while let view = current {
            switch view {
            // Im offenen Feld versetzt ein Tipp nur die Schreibmarke, das X darin löscht.
            case let field as UITextField: return field.isEnabled && (isOnButton || !field.isEditing) ? .tap : nil
            case let text as UITextView: return text.isEditable && !text.isFirstResponder ? .tap : nil
            case is UISearchBar: return isOnButton ? .tap : nil
            // Ein Tag im Kalender spielt über `dayHaptic()`, das Rad von selbst. Bleiben das Feld zum Aufklappen und die Pfeile für den Monat.
            case let picker as UIDatePicker: return picker.isEnabled && (picker.datePickerStyle == .compact || isOnButton) ? .tap : nil
            // Auch auf dem schon gewählten Teil, dort meldet iOS der App nichts.
            case let segments as UISegmentedControl: return segments.isEnabled ? .select : nil
            case let control as UIControl where control.showsMenuAsPrimaryAction: return control.isEnabled ? .tap : nil
            // Zurück und Knöpfe ohne Handlung, etwa „Teilen“.
            case let bar as UINavigationBar: return isOnControl || isBack(place, in: bar) ? .tap : nil
            default: break
            }
            if let control = view as? UIControl {
                guard control.isEnabled else { return nil }
                isOnControl = true
            }
            if view is UIButton { isOnButton = true }
            current = view.superview
        }
        return nil
    }

    /// iOS nennt den Knopf nirgends. Er steht immer ganz am Anfang der Leiste.
    private static func isBack(_ place: CGPoint, in bar: UINavigationBar) -> Bool {
        guard bar.backItem != nil, let page = bar.topItem, !page.hidesBackButton else { return false }
        let spot = bar.convert(place, from: nil), isMirrored = bar.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let distance = isMirrored ? bar.bounds.maxX - bar.safeAreaInsets.right - spot.x : spot.x - bar.safeAreaInsets.left
        return distance < 72 && spot.y < 60
    }
}

private struct Wachposten: UIViewRepresentable {
    final class Ansicht: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, !(window.gestureRecognizers ?? []).contains(where: { $0 is Tippwache }) else { return }
            window.addGestureRecognizer(Tippwache())
        }
    }
    func makeUIView(context: Context) -> Ansicht {
        let view = Ansicht()
        view.isUserInteractionEnabled = false; view.isAccessibilityElement = false
        return view
    }
    func updateUIView(_ view: Ansicht, context: Context) {}
}

extension View {
    /// Einmal an der Wurzel der App. Blätter, Menüs und Rückfragen liegen im selben Fenster.
    func tippwache() -> some View { background { Wachposten() } }
}
