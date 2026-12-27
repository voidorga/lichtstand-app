#if canImport(SwiftUI) && os(iOS)
import Charts
import SwiftUI
import UIKit

/// Was im Diagramm an der Fingerstelle steht.
public struct ScrubPoint: Equatable {
    let x: Date, y: Double?, value: String, caption: String?, color: Color, step: AnyHashable

    /// `x`: Stelle des Strichs, bei Tagesbalken die Mitte des Tages. `y`: Höhe des Punkts, ohne Angabe gibt es nur den Strich.
    /// `value`: fertiger Wert mit Einheit. `caption`: Tag oder Uhrzeit darüber.
    /// `step`: Beim Wechsel spielt die Haptik. Ohne Angabe ist es `x`; bei Abschnitten, etwa Schlafphasen, der Abschnitt selbst, sonst ratterte es bei jeder Bewegung.
    public init(x: Date, y: Double?, value: String, caption: String? = nil, color: Color = Theme.accent, step: AnyHashable? = nil) {
        self.x = x; self.y = y; self.value = value; self.caption = caption; self.color = color; self.step = step ?? AnyHashable(x)
    }

    /// Lücke an der Fingerstelle: Strich ohne Punkt.
    public static func missing(at x: Date, caption: String? = nil, value: String = "Nicht gemessen") -> ScrubPoint {
        ScrubPoint(x: x, y: nil, value: value, caption: caption, step: "Lücke")
    }
}

public extension View {
    /// Streichen im Diagramm, überall gleich: senkrechter Strich, Punkt, Wert darüber und Haptik. Direkt an `Chart` mit einer Zeitachse hängen, statt `chartXSelection`.
    /// `selection` ist die Stelle unter dem Finger und nach dem Loslassen wieder `nil`. `point` rechnet der Aufrufer daraus, meist der nächste Messwert.
    /// Senkrechtes Rollen und ein kurzer Tipp gehen durch: Das Diagramm darf auf einer Karte liegen, die beim Antippen etwas öffnet.
    func scrub(_ selection: Binding<Date?>, at point: ScrubPoint?) -> some View { modifier(Scrub(selection: selection, point: point)) }
}

private struct Scrub: ViewModifier {
    @Binding var selection: Date?
    let point: ScrubPoint?

    func body(content: Content) -> some View {
        content
            .chartOverlay { (proxy: ChartProxy) in
                GeometryReader { (geo: GeometryProxy) in
                    if let anchor = proxy.plotFrame { layer(proxy, plot: geo[anchor], width: geo.size.width) }
                }
            }
            .haptic(.scrub, trigger: selection == nil ? nil : point?.step) { _, new in new != nil }
    }

    private func layer(_ proxy: ChartProxy, plot: CGRect, width: CGFloat) -> some View {
        let move: (CGFloat?) -> Void = { place in
            selection = place.flatMap { (x: CGFloat) -> Date? in proxy.value(atX: min(max(x, 0), plot.width), as: Date.self) }
        }
        return ZStack(alignment: .topLeading) {
            Color.clear.contentShape(.rect)
                .gesture(ScrubPan(move: move)).simultaneousGesture(ScrubHold(move: move))
                .frame(width: plot.width, height: plot.height).offset(x: plot.minX, y: plot.minY)
            if selection != nil, let point, let x = proxy.position(forX: point.x) {
                ScrubMark(point: point, x: plot.minX + min(max(x, 0), plot.width), y: point.y.flatMap { proxy.position(forY: $0) }.map { plot.minY + $0 }, plot: plot, width: width)
            }
        }
    }
}

/// Strich, Punkt und Wert. Der Wert steht über dem Diagramm und bleibt an den Rändern ganz zu sehen.
private struct ScrubMark: View {
    let point: ScrubPoint, x: CGFloat, y: CGFloat?, plot: CGRect, width: CGFloat
    @State private var size = CGSize.zero

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule().fill(Theme.text.opacity(0.6)).frame(width: 1.5, height: plot.height + 4).offset(x: x - 0.75, y: plot.minY - 4)
            if let y {
                Circle().fill(point.color).overlay { Circle().strokeBorder(Theme.text, lineWidth: 2.5) }
                    .frame(width: 14, height: 14).shadow(color: .black.opacity(0.35), radius: 3, y: 1).offset(x: x - 7, y: y - 7)
            }
            label.fixedSize().onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .offset(x: min(max(x - size.width / 2, 0), max(width - size.width, 0)), y: plot.minY - 6 - size.height)
                .opacity(size == .zero ? 0 : 1)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var label: some View {
        VStack(spacing: 0) {
            if let caption = point.caption { Text.ganz(caption).font(.caption2.weight(.medium)).foregroundStyle(Theme.textSoft) }
            Text.ganz(point.value).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text)
        }
        .lineLimit(1).padding(.horizontal, Theme.Space.m).padding(.vertical, 6)
        .background(Theme.cardStrong, in: .rect(cornerRadius: Theme.Radius.small, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).strokeBorder(GlassEdge.gradient, lineWidth: 1) }
        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Waagerechtes Streichen. Senkrecht gibt es sofort auf, dann rollt die Seite.
private struct ScrubPan: UIGestureRecognizerRepresentable {
    let move: (CGFloat?) -> Void

    final class Delegate: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let way = pan.translation(in: pan.view), speed = pan.velocity(in: pan.view)
            return way == .zero ? abs(speed.x) > abs(speed.y) : abs(way.x) > abs(way.y)
        }
        /// Vor dem Zurückwischen von iOS und vor dem Rollen: Beide warten, bis klar ist, dass niemand streicht.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Delegate { Delegate() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1; pan.delegate = context.coordinator
        return pan
    }
    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        move([.began, .changed].contains(recognizer.state) ? context.converter.localLocation.x : nil)
    }
}

/// Gedrückt halten zeigt den Wert auch ohne Bewegung.
private struct ScrubHold: UIGestureRecognizerRepresentable {
    let move: (CGFloat?) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0.3
        return hold
    }
    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        move([.began, .changed].contains(recognizer.state) ? context.converter.localLocation.x : nil)
    }
}
#endif
