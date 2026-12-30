import QuartzCore
import SwiftUI
import UIKit

#if DEBUG

/// Nur im Debug-Build mit `-menue-weg`: liest bei jedem Bild ab, wo die Oberkante des Menüs hinter dem Plus wirklich auf dem Bildschirm steht und wie dicht es ist.
/// Ein Bedientest prüft damit die Bewegung. Gelesen wird die gezeichnete Lage, nicht der Zustand: Ein Sprung fällt auch dann auf, wenn der Zustand stimmt.
@MainActor
final class MenueWeg: NSObject {
    static let shared = MenueWeg()
    static let isOn = ProcessInfo.processInfo.arguments.contains("-menue-weg")
    private weak var mark: UIView?
    private var link: CADisplayLink?
    private var start = CACurrentMediaTime(), steps: [String] = [], last = ""

    /// Ein neues Menü, die Aufzeichnung beginnt von vorn.
    fileprivate func follow(_ mark: UIView) {
        self.mark = mark; steps = UIAccessibility.isReduceMotionEnabled ? ["0:ruhig"] : []; last = ""; start = CACurrentMediaTime()
        guard link == nil else { return }
        link = CADisplayLink(target: self, selector: #selector(tick)); link?.add(to: .main, forMode: .common)
    }

    /// Ein Ereignis zwischen den Lagen, etwa „zu“.
    func note(_ text: String) { if Self.isOn { steps.append("\(time):\(text)") } }

    weak var bar: UITabBarController?
    /// Der runde Knopf rechts, an der Lage erkannt.
    private func plus(_ found: (UIView) -> Void) {
        guard let bar else { return }
        func look(_ view: UIView) {
            let place = view.convert(view.bounds, to: bar.view)
            if "\(type(of: view))".contains("TabButton"), place.minX > bar.view.bounds.midX, abs(place.width - place.height) < 8 { found(view) } else { view.subviews.forEach(look) }
        }
        look(bar.tabBar)
    }
    /// Fängt eine halbe Sekunde lang Tipps auf das Plus ab, bevor die Leiste sie sieht.
    func cover() {
        guard let bar else { return }
        plus { button in
            let lid = UIControl(frame: button.convert(button.bounds, to: bar.view)); lid.isAccessibilityElement = false
            lid.addAction(UIAction { _ in MenueWeg.shared.note("deckel") }, for: .touchDown)
            bar.view.addSubview(lid)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { lid.removeFromSuperview() }
        }
    }
    func repair() {
        switch PlusWeg.name {
        case "nachricht": UIAccessibility.post(notification: .layoutChanged, argument: nil)
        case "liste": bar?.tabBar.accessibilityElements = nil
        default: break
        }
    }
    /// Was die Leiste den Bedienungshilfen meldet: je Ansicht Art, Ort, Sichtbarkeit und Merkmale, dazu die Listen der Behälter.
    func tree() -> String {
        guard let bar else { return "keineLeiste" }
        var lines: [String] = []
        func name(_ thing: Any) -> String { "\(type(of: thing))/\((thing as? NSObject)?.accessibilityLabel ?? "-")" }
        func look(_ view: UIView, _ depth: Int) {
            let place = view.convert(view.bounds, to: bar.view)
            var line = "\(depth)\(name(view))[\(Int(place.minX)),\(Int(place.width))x\(Int(place.height))]"
            if view.isHidden { line += " HIDDEN" }
            if view.alpha < 1 { line += " alpha\(view.alpha)" }
            if !view.isUserInteractionEnabled { line += " taub" }
            if view.isAccessibilityElement { line += " AX" }
            if view.accessibilityElementsHidden { line += " AXWEG" }
            if view.accessibilityViewIsModal { line += " MODAL" }
            if let value = view.accessibilityValue { line += " wert=\(value)" }
            if let list = view.accessibilityElements { line += " liste(\(list.map { name($0) }.joined(separator: ";")))" }
            lines.append(line)
            if depth < 5 { view.subviews.forEach { look($0, depth + 1) } }
        }
        look(bar.tabBar, 0)
        return "suche\(bar.tabs.last.map { "\(type(of: $0)) an\($0.isEnabled) weg\($0.isHidden)" } ?? "-") klein\(bar.tabBar.traitCollection.verticalSizeClass.rawValue) | " + lines.joined(separator: " | ")
    }
    func report() -> String {
        var shown: [String] = []
        func look(_ view: UIView) { if "\(type(of: view))".contains("TabButton") { shown.append(view.accessibilityLabel ?? "-") }; view.subviews.forEach(look) }
        if let bar { look(bar.tabBar) }
        return steps.joined(separator: " ") + " ‖ tabs(\((bar?.tabs ?? []).map(\.title).joined(separator: ","))) knoepfe(\(shown.joined(separator: ","))) gewaehlt\(bar?.selectedIndex ?? -9) da\(bar?.selectedTab?.title ?? "-") ‖ " + tree()
    }

    private var time: Int { Int((CACurrentMediaTime() - start) * 1000) }

    @objc private func tick() {
        var now = "weg"
        if let mark, let window = mark.window {
            let shown = mark.layer.presentation() ?? mark.layer, top = shown.convert(shown.bounds, to: window.layer.presentation() ?? window.layer).minY
            var opacity: Float = 1, layer: CALayer? = mark.layer
            while let one = layer { opacity *= (one.presentation() ?? one).opacity; if one.isHidden { opacity = 0 }; layer = one.superlayer }
            now = "\(Int(top.rounded()))/\(Int((opacity * 100).rounded()))"
        }
        guard now != last else { return }
        last = now; steps.append("\(time):\(now)")
    }
}

/// Sitzt an der Oberkante des Glases.
private struct MenueMarke: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(); view.isUserInteractionEnabled = false
        MenueWeg.shared.follow(view)
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

/// Unsichtbar und nur für den Test zu lesen.
struct MenueWegAnzeige: View {
    var body: some View { if MenueWeg.isOn { Bericht().frame(width: 1, height: 1) } }

    private struct Bericht: UIViewRepresentable {
        func makeUIView(context: Context) -> Feld {
            let field = Feld()
            field.isAccessibilityElement = true; field.accessibilityIdentifier = "menueweg"; field.isUserInteractionEnabled = false
            return field
        }
        func updateUIView(_ field: Feld, context: Context) {}
    }

    private final class Feld: UIView {
        override var accessibilityLabel: String? {
            get { MainActor.assumeIsolated { MenueWeg.shared.report() } }
            set {}
        }
    }
}
#endif

extension View {
    /// Mit `-menue-weg` liest ein Bedientest die Bewegung dieser Ansicht mit, siehe `MenueWeg`.
    @ViewBuilder func menueMarke() -> some View {
        #if DEBUG
        if MenueWeg.isOn { overlay(alignment: .top) { MenueMarke().frame(height: 1) } } else { self }
        #else
        self
        #endif
    }
}
