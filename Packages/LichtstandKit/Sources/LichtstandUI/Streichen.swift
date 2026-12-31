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
    /// `asPicture`: Solange die Seite rollt (`reportsRolling`), zeigt das Diagramm ein fertiges Bild von sich. Swift Charts baute es sonst in den ersten Sekunden
    /// nach dem Öffnen oft bei jedem Schritt neu auf, und die Seite ruckelte. Nur für Diagramme, deren Beschreibung für VoiceOver außen steht (`chartSummary`).
    func scrub(_ selection: Binding<Date?>, at point: ScrubPoint?, asPicture: Bool = false) -> some View {
        Scrub(chart: self, selection: selection, point: point, turn: asPicture ? UUID() : nil)
    }
}

private struct Scrub<Plot: View>: View {
    /// Rechnet die Stelle unter dem Finger in die Zeit um, auch solange nur das Bild da ist. Eine Klasse, damit neue Zeiten nichts neu zeichnen.
    @MainActor final class Axis {
        private var start: Date?, end: Date?, width: CGFloat = 0
        func read(_ proxy: ChartProxy, width: CGFloat) {
            self.width = width; start = proxy.value(atX: 0, as: Date.self); end = proxy.value(atX: width, as: Date.self)
        }
        func date(at x: CGFloat) -> Date? {
            guard let start, let end, width > 0 else { return nil }
            return start.addingTimeInterval(end.timeIntervalSince(start) * Double(min(max(x / width, 0), 1)))
        }
    }
    /// Ändert sich etwas davon, passt das Bild nicht mehr.
    struct Look: Equatable { let turn: UUID?, size: CGSize, typeSize: DynamicTypeSize, scale: CGFloat }
    struct Step: Equatable { let look: Look, isRolling: Bool, isTouched: Bool }

    let chart: Plot
    @Binding var selection: Date?
    let point: ScrubPoint?
    /// Neu, sobald der Aufrufer das Diagramm neu baut, also bei jedem neuen Wert. Ohne Angabe bleibt das Diagramm immer lebendig.
    let turn: UUID?
    @State private var axis = Axis()
    @State private var plot = CGRect.zero
    @State private var size = CGSize.zero
    @State private var picture: (image: UIImage, look: Look)?
    @Environment(\.pageRoll) private var roll
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.displayScale) private var scale
    @Environment(\.locale) private var locale
    @Environment(\.legibilityWeight) private var weight
    @Environment(\.colorScheme) private var scheme

    /// Punkte und Zeichen am Rand ragen über das Diagramm hinaus.
    private static var bleed: CGFloat { 24 }

    /// Was der Wert über `ScrubPoint.labelRoom` hinaus braucht. Ab der ersten Bedienungshilfe-Größe wächst er nicht weiter.
    private var extraRoom: CGFloat {
        switch typeSize { case ...DynamicTypeSize.large: 0; case .xLarge: 6; case .xxLarge: 11; case .xxxLarge: 18; default: 26 }
    }
    private var isRolling: Bool { turn != nil && roll?.isRolling == true }
    private var look: Look { Look(turn: turn, size: size, typeSize: typeSize, scale: scale) }

    var body: some View {
        ZStack {
            if let picture, isRolling, selection == nil, picture.look == look || roll?.isMoving == true {
                Color.clear.frame(height: picture.look.size.height).overlay { Image(uiImage: picture.image) }.transition(.identity)
            } else { live.transition(.identity) }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .overlay(alignment: .topLeading) { touchArea }
        .task(id: Step(look: look, isRolling: isRolling, isTouched: selection != nil)) { await takePicture() }
        .padding(.top, extraRoom)
        .haptic(.scrub, trigger: selection == nil ? nil : point?.step) { _, new in new != nil }
    }

    private var live: some View {
        chart.chartOverlay { (proxy: ChartProxy) in
            GeometryReader { (geo: GeometryProxy) in
                #if DEBUG
                let _ = Zeichenzaehler.charts += Zeichenzaehler.isRolling ? 1 : 0
                #endif
                if let anchor = proxy.plotFrame {
                    let frame = geo[anchor]
                    let _ = axis.read(proxy, width: frame.width)
                    mark(proxy, plot: frame, width: geo.size.width)
                }
            }
            .onGeometryChange(for: CGRect.self) { (geo: GeometryProxy) in
                guard let anchor = proxy.plotFrame else { return .zero }
                // Ohne die winzigen Rechenfehler, die mit der Lage auf dem Bildschirm schwanken.
                func even(_ value: CGFloat) -> CGFloat { (value * 100).rounded() / 100 }
                let raw = geo[anchor]
                return CGRect(x: even(raw.minX), y: even(raw.minY), width: even(raw.width), height: even(raw.height))
            } action: { plot = $0 }
            .allowsHitTesting(false)
        }
    }

    /// Bleibt beim Wechsel zwischen Bild und Diagramm dieselbe, sonst bräche das Streichen beim ersten Punkt ab.
    @ViewBuilder private var touchArea: some View {
        if plot.width > 0 {
            Color.clear.contentShape(.rect)
                .gesture(ScrubGesture { x in selection = x.flatMap { axis.date(at: $0) } })
                .frame(width: plot.width, height: plot.height).offset(x: plot.minX, y: plot.minY)
        }
    }

    @ViewBuilder private func mark(_ proxy: ChartProxy, plot: CGRect, width: CGFloat) -> some View {
        if selection != nil, let point, let x = proxy.position(forX: point.x) {
            let dots = [(point.y, point.color), (point.lower, point.lowerColor)].compactMap { (value: Double?, color: Color) -> ScrubMark.Dot? in
                value.flatMap { proxy.position(forY: $0) }.map { ScrubMark.Dot(y: plot.minY + $0, color: color) }
            }
            ScrubMark(point: point, x: plot.minX + min(max(x, 0), plot.width), dots: dots, plot: plot, width: width)
        }
    }

    /// Das Bild entsteht im Stand auf Vorrat. Beim Rollen bleibt es, wie es ist, auch wenn ein neuer Wert kommt: Danach ist ohnehin wieder das Diagramm da.
    private func takePicture() async {
        guard turn != nil, selection == nil, size.width > 0, size.height > 0 else { return }
        if picture?.look == look { return }
        if isRolling, picture == nil || roll?.isMoving == true { if picture != nil { return } } else {
            picture = nil
            // Erst nach dem Öffnen und dem Übergang zu einem anderen Tag, sonst stockten diese.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
        }
        let renderer = ImageRenderer(content: chart.frame(width: size.width, height: size.height).padding(Self.bleed)
            .environment(\.dynamicTypeSize, typeSize).environment(\.locale, locale).environment(\.legibilityWeight, weight).environment(\.colorScheme, scheme))
        renderer.scale = scale
        #if DEBUG
        Zeichenzaehler.pictures += 1
        #endif
        if let image = renderer.uiImage { picture = (image, look); roll?.hasPicture() }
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
