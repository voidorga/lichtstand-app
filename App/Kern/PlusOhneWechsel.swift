import SwiftUI
import UIKit

/// Wegwerf: misst zwei Wege, den Tipp auf das X vor dem Bereichswechsel abzufangen. `-plus-weg zuhoerer|deckel|deckelspaet|ohne`
enum PlusWeg { static let name = UserDefaults.standard.string(forKey: "plus-weg") ?? "zuhoerer" }

struct PlusOhneWechsel: UIViewRepresentable {
    let isOpen: Bool, action: () -> Void

    func makeUIView(context: Context) -> Sucher { Sucher() }
    func updateUIView(_ view: Sucher, context: Context) { view.action = action; view.isOpen = isOpen; view.install("update") }

    final class Sucher: UIView {
        var action: () -> Void = {}, isOpen = false
        private var lid: UIControl?
        override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("nur im Code angelegt") }
        override func didMoveToWindow() { super.didMoveToWindow(); install("fenster") }

        func install(_ from: String) {
            var next: UIResponder? = self
            while let one = next, !(one is UITabBarController) { next = one.next }
            guard window != nil else { return }
            guard let bar = next as? UITabBarController else { MenueWeg.shared.fact("keinController"); return }
            MenueWeg.shared.bar = bar
            MenueWeg.shared.fact("\(from):\(type(of: bar)):\(bar.delegate.map { "\(type(of: $0))" } ?? "nil"):tabs\(bar.tabs.count):\(bar.tabs.last.map { "\(type(of: $0))" } ?? "-"):vcs\(bar.viewControllers?.count ?? -1)")
            switch PlusWeg.name {
            case "zuhoerer":
                PlusWaechter.shared.action = action
                guard bar.delegate !== PlusWaechter.shared else { return }
                PlusWaechter.shared.original = bar.delegate
                bar.delegate = PlusWaechter.shared
            case "deckel", "deckelspaet": cover(bar)
            default: break
            }
        }

        private func cover(_ bar: UITabBarController) {
            guard isOpen else { lid?.removeFromSuperview(); lid = nil; return }
            guard lid == nil else { return }
            var found: CGRect?
            func look(_ view: UIView, _ depth: Int) {
                let place = view.convert(view.bounds, to: bar.view)
                MenueWeg.shared.fact("\(depth)\(type(of: view))[\(Int(place.minX)),\(Int(place.minY)),\(Int(place.width)),\(Int(place.height))]\(view.accessibilityLabel ?? "")")
                if place.minX > bar.view.bounds.midX, place.width > 40, place.width < 90, abs(place.width - place.height) < 8, place.maxX > (found?.maxX ?? 0) { found = place }
                for child in view.subviews { look(child, depth + 1) }
            }
            look(bar.tabBar, 0)
            guard let found else { MenueWeg.shared.fact("keinKnopf"); return }
            let lid = UIControl(frame: found)
            lid.isAccessibilityElement = false
            lid.addAction(UIAction { [weak self] _ in MenueWeg.shared.note("deckel"); self?.action() }, for: .touchUpInside)
            bar.view.addSubview(lid); self.lid = lid
            MenueWeg.shared.fact("deckel[\(Int(found.minX)),\(Int(found.minY)),\(Int(found.width))]")
        }
    }
}

private final class PlusWaechter: NSObject, UITabBarControllerDelegate {
    static let shared = PlusWaechter()
    var action: () -> Void = {}
    nonisolated(unsafe) weak var original: (any UITabBarControllerDelegate)?

    nonisolated override func responds(to selector: Selector!) -> Bool {
        let answer = super.responds(to: selector) || original?.responds(to: selector) == true, name = NSStringFromSelector(selector)
        if name.hasPrefix("tabBarController") || name.hasPrefix("_tabBarController") { MainActor.assumeIsolated { MenueWeg.shared.fact("fragt:\(name)=\(answer)") } }
        return answer
    }
    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector) }

    func tabBarController(_ bar: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        MenueWeg.shared.note("darfTab"); MenueWeg.shared.fact("darfTab:\(tab.title):letzter\(tab === bar.tabs.last)")
        if tab === bar.tabs.last { action(); return false }
        if let answer = original?.tabBarController?(bar, shouldSelectTab: tab) { return answer }
        guard let page = tab.viewController else { return true }
        return original?.tabBarController?(bar, shouldSelect: page) ?? true
    }
    func tabBarController(_ bar: UITabBarController, shouldSelect page: UIViewController) -> Bool {
        MenueWeg.shared.note("darfSeite"); MenueWeg.shared.fact("darfSeite:\(bar.viewControllers?.firstIndex(of: page) ?? -1)")
        return original?.tabBarController?(bar, shouldSelect: page) ?? true
    }
}
