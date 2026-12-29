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

    /// Wegwerf: was sonst noch auffällt, jedes nur einmal.
    weak var bar: UITabBarController?
    private var facts: [String] = [], isReset = false
    func fact(_ text: String) { if Self.isOn, !facts.contains(text) { facts.append(text) } }
    func report() -> String {
        let items = (bar?.tabBar.items ?? []).map { $0.title ?? "-" }.joined(separator: ","), tabs = (bar?.tabs ?? []).map(\.title).joined(separator: ",")
        let now = "gewaehlt\(bar?.selectedIndex ?? -9) items(\(items)) tabs(\(tabs)) zuhoerer:\(bar?.delegate.map { "\(type(of: $0))" } ?? "nil")"
        defer { facts = [] }
        return steps.joined(separator: " ") + " ‖ " + now + " ‖ " + facts.joined(separator: " ")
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
        if let bar { fact("sieht:\(bar.delegate.map { "\(type(of: $0))" } ?? "nil")") }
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
