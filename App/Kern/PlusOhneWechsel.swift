import SwiftUI
import UIKit

/// Das Plus neben der Leiste ist ein Schalter, kein Bereich. Vor jedem Wechsel fragt iOS nach, hier lautet die Antwort beim Plus nein, und stattdessen läuft `action`.
/// Wechselte iOS erst und die App danach zurück, nähme iOS 27 die Seite samt Menü für einige Bilder aus dem Fenster. Was nicht im Fenster ist, bewegt sich nicht: Das Menü war nach dem X einfach weg.
/// Gehört in jede Seite der Leiste, von dort führt der Weg zu ihr.
struct PlusOhneWechsel: UIViewRepresentable {
    /// So lange überhört die App einen weiteren Tipp auf das Plus.
    let pause: () -> Duration, action: () -> Void

    func makeUIView(context: Context) -> Sucher { Sucher() }
    func updateUIView(_ view: Sucher, context: Context) { view.pause = pause; view.action = action; view.install() }

    final class Sucher: UIView {
        var pause: () -> Duration = { .zero }, action: () -> Void = {}
        override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("nur im Code angelegt") }
        override func didMoveToWindow() { super.didMoveToWindow(); install() }

        /// SwiftUI kann seinen eigenen Zuhörer jederzeit neu setzen, deshalb bei jeder Änderung.
        func install() {
            var next: UIResponder? = self
            while let one = next, !(one is UITabBarController) { next = one.next }
            guard window != nil, let bar = next as? UITabBarController else { return }
            PlusWaechter.shared.pause = pause; PlusWaechter.shared.action = action
            guard bar.delegate !== PlusWaechter.shared else { return }
            PlusWaechter.shared.original = bar.delegate
            bar.delegate = PlusWaechter.shared
        }
    }
}

/// Beantwortet nur die Frage zum Plus, alles andere geht an den Zuhörer von SwiftUI.
private final class PlusWaechter: NSObject, UITabBarControllerDelegate {
    static let shared = PlusWaechter()
    var pause: () -> Duration = { .zero }, action: () -> Void = {}
    private weak var lid: UIView?
    nonisolated(unsafe) weak var original: (any UITabBarControllerDelegate)?

    nonisolated override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || original?.responds(to: selector) == true }
    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector) }

    /// So fragt iOS 27. Das Plus ist immer der letzte Eintrag.
    func tabBarController(_ bar: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if tab === bar.tabs.last { press(bar); return false }
        if let answer = original?.tabBarController?(bar, shouldSelectTab: tab) { return answer }
        guard let page = tab.viewController else { return true }
        return original?.tabBarController?(bar, shouldSelect: page) ?? true
    }
    /// So fragt iOS 26, dort ist `tabs` leer.
    func tabBarController(_ bar: UITabBarController, shouldSelect page: UIViewController) -> Bool {
        if page === bar.viewControllers?.last { press(bar); return false }
        return original?.tabBarController?(bar, shouldSelect: page) ?? true
    }

    private func press(_ bar: UITabBarController) {
        #if DEBUG
        if pause() > .zero { MenueWeg.shared.note("ueberhoert") }
        #endif
        action()
        if !ProcessInfo.processInfo.arguments.contains("-ohne-deckel") { cover(bar) }
    }

    /// Fängt weitere Tipps auf das Plus ab, bevor die Leiste sie sieht, solange die App sie ohnehin überhört.
    /// Lehnt sie einen Tipp ab, auf den nichts folgt, lässt iOS 27 den runden Knopf manchmal vor den Bedienungshilfen versteckt (gemessen 7 von 20). Zu sehen war er, Bedientests fanden ihn aber nicht mehr, VoiceOver vermutlich auch nicht.
    private func cover(_ bar: UITabBarController) {
        guard lid == nil, let place = plusFrame(in: bar) else { return }
        let lid = UIControl(frame: place)
        lid.isAccessibilityElement = false
        bar.view.addSubview(lid); self.lid = lid
        lift(lid)
    }

    /// Die Pause kann länger werden, während das Menü aufgeht, deshalb jedes Mal neu gefragt.
    private func lift(_ lid: UIView) {
        let rest = pause()
        guard rest > .zero else { lid.removeFromSuperview(); return }
        Task { [weak self] in try? await Task.sleep(for: rest); if let self { self.lift(lid) } else { lid.removeFromSuperview() } }
    }

    /// iOS nennt den Ort des runden Knopfs nicht, deshalb an der Form erkannt: so breit wie hoch und ganz rechts. Findet er sich nicht, bleibt es beim bloßen Überhören.
    private func plusFrame(in bar: UITabBarController) -> CGRect? {
        var next: [UIView] = [bar.tabBar], found: CGRect?
        while !next.isEmpty {
            let view = next.removeFirst(), place = view.convert(view.bounds, to: bar.view)
            if place.minX > bar.view.bounds.midX, place.width > 40, abs(place.width - place.height) < 8, place.maxX > found?.maxX ?? 0 { found = place }
            next += view.subviews
        }
        return found
    }
}
