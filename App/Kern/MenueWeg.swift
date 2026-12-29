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
    func report() -> String {
        var shown: [String] = []
        func look(_ view: UIView) { if "\(type(of: view))".contains("TabButton") { shown.append(view.accessibilityLabel ?? "-") }; view.subviews.forEach(look) }
        if let bar { look(bar.tabBar) }
        return steps.joined(separator: " ") + " ‖ tabs(\((bar?.tabs ?? []).map(\.title).joined(separator: ","))) knoepfe(\(shown.joined(separator: ","))) gewaehlt\(bar?.selectedIndex ?? -9) da\(bar?.selectedTab?.title ?? "-")"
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
