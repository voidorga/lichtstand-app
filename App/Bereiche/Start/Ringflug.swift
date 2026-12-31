import LichtstandKit
import LichtstandUI
import SwiftUI

/// Beim ersten Öffnen fliegen die drei Ringe von der letzten Seite der Einrichtung auf ihren Platz in der Übersicht, darum herum baut sich die Seite auf.
/// Es fliegen Kopien. Die Ringe der Übersicht sind so lange unsichtbar und stehen danach an derselben Stelle.
@MainActor @Observable final class Ringflug {
    static let shared = Ringflug()

    enum Phase { case off
        /// Die Übersicht entsteht noch, die Kopien stehen über den Ringen der Einrichtung.
        case waiting
        case flying
        /// Ohne Flug: Die Einrichtung blendet aus.
        case fading
    }
    private(set) var phase = Phase.off
    private(set) var flies = false
    private(set) var rings: RingSet?
    private(set) var target: ClosedRange<Double>?
    private(set) var from: [RingKind: CGRect] = [:]
    private(set) var to: [RingKind: CGRect] = [:]
    @ObservationIgnored private var seen: [RingKind: CGRect] = [:]
    /// Beginn des Flugs.
    private(set) var began = Date.distantPast
    /// Nur im Bedientest: An welcher Stelle er gerade steht, ab 1.
    private(set) var stop: Int?

    /// Die Einrichtung liegt noch über der Übersicht.
    var isOn: Bool { phase != .off }
    var showsCopies: Bool { flies && (phase == .waiting || phase == .flying) }

    /// Wo ein Ring der Einrichtung gerade steht.
    func leaves(_ kind: RingKind, from frame: CGRect) { seen[kind] = frame }
    /// Wo derselbe Ring in der Übersicht steht.
    func arrives(_ kind: RingKind, at frame: CGRect) { if phase == .waiting { to[kind] = frame } }

    func hold(_ rings: RingSet, target: ClosedRange<Double>?, flies: Bool) {
        self.rings = rings; self.target = target; from = seen; to = [:]
        self.flies = flies && from.count == RingKind.allCases.count
        phase = .waiting
    }

    /// Fliegt, sobald die Plätze in der Übersicht feststehen. Gibt es dort keine Ringe, etwa weil noch gelesen wird, blendet die Einrichtung nur aus.
    func land() async {
        var last: [RingKind: CGRect] = [:]
        if flies {
            for _ in 0..<16 {
                try? await Task.sleep(for: .milliseconds(50))
                if to.count == RingKind.allCases.count, to == last { break }
                last = to
            }
        }
        if flies, to.count == RingKind.allCases.count {
            began = Date(); phase = .flying
            #if DEBUG
            if Pruefansicht.holdsFlight { await pause() }
            #endif
            try? await Task.sleep(for: .seconds(Self.duration + 0.02 - Date().timeIntervalSince(began)))
        } else {
            flies = false; phase = .fading
            try? await Task.sleep(for: .milliseconds(400))
        }
        phase = .off; flies = false; rings = nil; seen = [:]; from = [:]
    }

    static let flight = 1.25, stagger = 0.09
    static var duration: Double { flight + stagger * 2 }
    /// Namen unter den Ringen auf der letzten Seite. `Theme.textSoft` käme auf dem hellen Himmel nur auf 3,3 : 1.
    static let label = Theme.text.opacity(0.92)

    /// Sekunden seit dem Start. Der Flug hängt nur daran, deshalb steht im Test wirklich die Bewegung still.
    func elapsed(at date: Date) -> Double {
        #if DEBUG
        if let stop { return Self.stops[stop - 1] }
        #endif
        return max(0, date.timeIntervalSince(began))
    }

    #if DEBUG
    /// Mitten im Schwung nach unten, mitten im Weg nach oben, angekommen.
    static let stops = [0.35, 0.85, duration]

    private func pause() async {
        for (index, time) in Self.stops.enumerated() {
            try? await Task.sleep(for: .seconds(max(0, time - Date().timeIntervalSince(began))))
            stop = index + 1; await Halt.flug.wait()
            began = Date().addingTimeInterval(-time); stop = nil
        }
    }
    #endif
}

/// Die fliegenden Kopien, über allem anderen.
struct RingflugEbene: View {
    let flight: Ringflug

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            ForEach(Array(RingKind.allCases.enumerated()), id: \.element) { index, kind in
                if let rings = flight.rings, let from = flight.from[kind] {
                    let to = flight.to[kind] ?? from, wait = Ringflug.stagger * Double(index), side = Double(index - 1) * 6, way = CGPoint(x: to.midX - from.midX, y: to.minY - from.minY)
                    RingTile(kind.name, ring: rings[kind], ramp: kind.ramp, target: kind == .load ? flight.target : nil, size: 109,
                             label: flight.phase == .flying ? Theme.textSoft : Ringflug.label)
                        .animation(.easeInOut(duration: 0.6), value: flight.phase == .flying)
                        .accessibilityIdentifier("flug-\(flight.stop ?? 0)-\(kind.name)")
                        .frame(width: from.width, height: from.height, alignment: .top)
                        .modifier(Flugbahn(flight: flight, path: KeyframeTimeline(initialValue: Flugplatz()) {
                            KeyframeTrack(\Flugplatz.x) { track(wait, 0, side, way.x, way.x) }
                            KeyframeTrack(\Flugplatz.y) { track(wait, 0, way.y + 215, way.y - 7, way.y) }
                            KeyframeTrack(\Flugplatz.scale) { track(wait, 1, 1.1, 1.02 * to.width / from.width, to.width / from.width) }
                        }))
                        .frame(width: from.width, height: from.height)
                        .position(x: from.midX - origin.x, y: from.midY - origin.y)
                }
            }
        }
        .environment(\.ringEntrance, .stands).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(flight.stop == nil)
    }

    /// Erst weiter Schwung nach unten, dann schnell knapp über das Ziel hinaus und zurück.
    @KeyframeTrackContentBuilder<Double> private func track(_ wait: Double, _ start: Double, _ swing: Double, _ over: Double, _ end: Double) -> some KeyframeTrackContent<Double> {
        LinearKeyframe(start, duration: max(wait, 0.001))
        LinearKeyframe(swing, duration: Ringflug.flight * 0.42, timingCurve: .bezier(startControlPoint: .init(x: 0.3, y: 0), endControlPoint: .init(x: 0.2, y: 1)))
        LinearKeyframe(over, duration: Ringflug.flight * 0.42, timingCurve: .bezier(startControlPoint: .init(x: 0.5, y: 0), endControlPoint: .init(x: 0.15, y: 1)))
        LinearKeyframe(end, duration: Ringflug.flight * 0.16 + Ringflug.stagger * 2 - wait, timingCurve: .easeOut)
    }
}

private struct Flugplatz { var x = 0.0, y = 0.0, scale = 1.0 }

/// Setzt eine Kopie dorthin, wo sie nach der Uhr des Flugs gerade ist.
private struct Flugbahn: ViewModifier {
    let flight: Ringflug, path: KeyframeTimeline<Flugplatz>

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: flight.phase != .flying || flight.stop != nil)) { time in
            let place = flight.phase == .flying ? path.value(time: min(flight.elapsed(at: time.date), path.duration)) : Flugplatz()
            content.scaleEffect(place.scale, anchor: .top).offset(x: place.x, y: place.y)
        }
    }
}

/// Teile der Übersicht steigen beim ersten Öffnen nacheinander auf. Danach ohne Wirkung.
private struct Aufbau: ViewModifier {
    let delay: Double
    @State private var flight = Ringflug.shared

    func body(content: Content) -> some View {
        let isIn = flight.phase != .waiting, isFlying = flight.phase == .flying, wait = delay + 0.75
        content.opacity(isIn ? 1 : 0).animation(isFlying ? .easeInOut(duration: 0.5).delay(wait) : nil, value: isIn)
            .offset(y: isIn ? 0 : 34).animation(isFlying ? .timingCurve(0.2, 1.1, 0.35, 1, duration: 0.8).delay(wait) : nil, value: isIn)
    }
}

extension View {
    func aufbau(_ delay: Double) -> some View { modifier(Aufbau(delay: delay)) }
}
