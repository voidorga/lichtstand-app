import SwiftUI
import UIKit

/// Das Plus neben der Leiste ist ein Schalter, kein Bereich. Vor jedem Wechsel fragt iOS nach, hier lautet die Antwort beim Plus nein, und stattdessen läuft `action`.
/// Wechselte iOS erst und die App danach zurück, nähme iOS 27 die Seite samt Menü für einige Bilder aus dem Fenster. Was nicht im Fenster ist, bewegt sich nicht: Das Menü war nach dem X einfach weg.
/// Gehört in jede Seite der Leiste, von dort führt der Weg zu ihr.
/// Wegwerf: `-plus-weg jetzt|spaeter|anstoss`
enum PlusWeg { static let name = UserDefaults.standard.string(forKey: "plus-weg") ?? "jetzt" }

struct PlusOhneWechsel: UIViewRepresentable {
    let action: () -> Void

    func makeUIView(context: Context) -> Sucher { Sucher() }
    func updateUIView(_ view: Sucher, context: Context) { view.action = action; view.install() }

    final class Sucher: UIView {
        var action: () -> Void = {}
        override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("nur im Code angelegt") }
        override func didMoveToWindow() { super.didMoveToWindow(); install() }

        /// SwiftUI kann seinen eigenen Zuhörer jederzeit neu setzen, deshalb bei jeder Änderung.
        func install() {
            var next: UIResponder? = self
            while let one = next, !(one is UITabBarController) { next = one.next }
            guard window != nil, let bar = next as? UITabBarController else { return }
            PlusWaechter.shared.action = action
            MenueWeg.shared.bar = bar
            guard bar.delegate !== PlusWaechter.shared else { return }
            PlusWaechter.shared.original = bar.delegate
            bar.delegate = PlusWaechter.shared
        }
    }
}

/// Beantwortet nur die Frage zum Plus, alles andere geht an den Zuhörer von SwiftUI.
private final class PlusWaechter: NSObject, UITabBarControllerDelegate {
    static let shared = PlusWaechter()
    var action: () -> Void = {}
    nonisolated(unsafe) weak var original: (any UITabBarControllerDelegate)?

    nonisolated override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || original?.responds(to: selector) == true }
    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector) }

    private func act() { if PlusWeg.name == "jetzt" { action() } else { let action = action; DispatchQueue.main.async { action() } } }
    /// So fragt iOS 27. Das Plus ist immer der letzte Eintrag.
    func tabBarController(_ bar: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if tab === bar.tabs.last { MenueWeg.shared.note("darf"); act(); return false }
        if let answer = original?.tabBarController?(bar, shouldSelectTab: tab) { return answer }
        guard let page = tab.viewController else { return true }
        return original?.tabBarController?(bar, shouldSelect: page) ?? true
    }
    /// So fragt iOS 26, dort ist `tabs` leer.
    func tabBarController(_ bar: UITabBarController, shouldSelect page: UIViewController) -> Bool {
        if page === bar.viewControllers?.last { MenueWeg.shared.note("darf"); act(); return false }
        return original?.tabBarController?(bar, shouldSelect: page) ?? true
    }
}
