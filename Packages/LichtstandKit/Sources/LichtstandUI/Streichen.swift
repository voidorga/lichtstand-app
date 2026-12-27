#if canImport(SwiftUI) && os(iOS)
import Charts
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Was im Diagramm an der Fingerstelle steht.
public struct ScrubPoint: Equatable {
    let x: Date, y: Double?, lower: Double?, value: String, caption: String?, color: Color, lowerColor: Color, step: AnyHashable
    /// So viel Platz über dem Diagramm braucht der Wert, sonst liegt er auf dem, was dort steht. Was er in großer Schrift mehr braucht, hält `scrub(_:at:)` selbst frei.
    public static let labelRoom: CGFloat = 52

    /// `x`: Stelle des Strichs, bei Tagesbalken die Mitte des Tages. `y`: Höhe des Punkts, ohne Angabe gibt es nur den Strich. `lower`: zweiter Punkt, etwa der untere Wert beim Blutdruck, `lowerColor` seine Farbe, ohne Angabe `color`.
    /// `value`: fertiger Wert mit Einheit. `caption`: Tag oder Uhrzeit darüber.
    /// `step`: Beim Wechsel spielt die Haptik. Ohne Angabe ist es `x`; bei Abschnitten, etwa Schlafphasen, der Abschnitt selbst, sonst ratterte es bei jeder Bewegung.
    public init(x: Date, y: Double?, lower: Double? = nil, value: String, caption: String? = nil, color: Color = Theme.accent, lowerColor: Color? = nil, step: AnyHashable? = nil) {
        self.x = x; self.y = y; self.lower = lower; self.value = value; self.caption = caption; self.color = color; self.lowerColor = lowerColor ?? color; self.step = step ?? AnyHashable(x)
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
    /// Über dem Diagramm `ScrubPoint.labelRoom` Punkte frei lassen. Eine feste Höhe direkt an `Chart` vor `scrub` setzen, sonst geht der zusätzliche Platz in großer Schrift vom Diagramm ab.
    func scrub(_ selection: Binding<Date?>, at point: ScrubPoint?) -> some View { modifier(Scrub(selection: selection, point: point)) }
}

private struct Scrub: ViewModifier {
    @Binding var selection: Date?
    let point: ScrubPoint?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Was der Wert über `ScrubPoint.labelRoom` hinaus braucht. Ab der ersten Bedienungshilfe-Größe wächst er nicht weiter.
    private var extraRoom: CGFloat {
        switch typeSize { case ...DynamicTypeSize.large: 0; case .xLarge: 6; case .xxLarge: 11; case .xxxLarge: 18; default: 26 }
    }

    func body(content: Content) -> some View {
        content
            .chartOverlay { (proxy: ChartProxy) in
                GeometryReader { (geo: GeometryProxy) in
                    if let anchor = proxy.plotFrame { layer(proxy, plot: geo[anchor], width: geo.size.width) }
                }
            }
            .padding(.top, extraRoom)
            .haptic(.scrub, trigger: selection == nil ? nil : point?.step) { _, new in new != nil }
    }

    private func layer(_ proxy: ChartProxy, plot: CGRect, width: CGFloat) -> some View {
        let move: (CGFloat?) -> Void = { place in
            selection = place.flatMap { (x: CGFloat) -> Date? in proxy.value(atX: min(max(x, 0), plot.width), as: Date.self) }
        }
        return ZStack(alignment: .topLeading) {
            Color.clear.contentShape(.rect)
                .gesture(ScrubGesture(move: move))
                .frame(width: plot.width, height: plot.height).offset(x: plot.minX, y: plot.minY)
            if selection != nil, let point, let x = proxy.position(forX: point.x) {
                let dots = [(point.y, point.color), (point.lower, point.lowerColor)].compactMap { (value: Double?, color: Color) -> ScrubMark.Dot? in
                    value.flatMap { proxy.position(forY: $0) }.map { ScrubMark.Dot(y: plot.minY + $0, color: color) }
                }
                ScrubMark(point: point, x: plot.minX + min(max(x, 0), plot.width), dots: dots, plot: plot, width: width)
            }
        }
    }
}

/// Strich, Punkt und Wert. Der Wert steht über dem Diagramm und bleibt an den Rändern ganz zu sehen.
private struct ScrubMark: View {
    struct Dot { let y: CGFloat, color: Color }
    let point: ScrubPoint, x: CGFloat, dots: [Dot], plot: CGRect, width: CGFloat
    @State private var size = CGSize.zero

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule().fill(Theme.text.opacity(0.6)).frame(width: 1.5, height: plot.height + 4).offset(x: x - 0.75, y: plot.minY - 4)
            ForEach(dots.indices, id: \.self) { (index: Int) in
                Circle().fill(dots[index].color).overlay { Circle().strokeBorder(Theme.text, lineWidth: 2.5) }
                    .frame(width: 14, height: 14).shadow(color: .black.opacity(0.35), radius: 3, y: 1).offset(x: x - 7, y: dots[index].y - 7)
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

/// Streichen und Halten in einem: Waagerecht beginnt es sofort, still gehalten nach 0,3 Sekunden. Senkrecht gibt es auf, dann rollt die Seite, und ein kurzer Tipp geht an die Karte darunter.
private struct ScrubGesture: UIGestureRecognizerRepresentable {
    let move: (CGFloat?) -> Void

    final class Delegate: NSObject, UIGestureRecognizerDelegate {
        /// Vor dem Zurückwischen von iOS und vor dem Rollen: Beide warten, bis klar ist, dass niemand streicht.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Delegate { Delegate() }
    func makeUIGestureRecognizer(context: Context) -> ScrubRecognizer {
        let recognizer = ScrubRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }
    func handleUIGestureRecognizerAction(_ recognizer: ScrubRecognizer, context: Context) {
        move([.began, .changed].contains(recognizer.state) ? context.converter.localLocation.x : nil)
    }
}

private final class ScrubRecognizer: UIGestureRecognizer {
    private var finger: UITouch?
    private var start = CGPoint.zero
    private var hold: Task<Void, Never>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let touch = touches.first else { for touch in touches { ignore(touch, for: event) }; return }
        finger = touch
        start = touch.location(in: nil)
        hold = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self, self.state == .possible, self.finger != nil else { return }
            self.state = .began
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        guard state == .possible else { state = .changed; return }
        let place = finger.location(in: nil), x = abs(place.x - start.x), y = abs(place.y - start.y)
        if max(x, y) >= 8 { state = x > y ? .began : .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        state = state == .possible ? .failed : .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = state == .possible ? .failed : .cancelled }

    override func reset() {
        super.reset()
        hold?.cancel(); hold = nil; finger = nil
    }

    override func location(in view: UIView?) -> CGPoint { finger?.location(in: view) ?? super.location(in: view) }
}
#endif
