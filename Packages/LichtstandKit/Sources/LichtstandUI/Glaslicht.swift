#if canImport(SwiftUI)
import LichtstandKit
import SwiftUI
#if os(iOS)
import CoreMotion
#endif

/// Licht auf den Glaskanten. Uhr und Widgets bleiben beim Vorgabewert: ruhig und von oben.
@MainActor @Observable
final class GlassLight {
    static let shared = GlassLight()
    /// Wo das Licht steht, siehe `GlassTilt`. Damit beginnt jede neue Kante, danach führt `GlassMotion` ihren eigenen Platz.
    @ObservationIgnored fileprivate(set) var place = 0.0
    /// 0 ist mattes Graphit, 1 volles Glas.
    fileprivate(set) var glow = 1.0
    /// Die beiden Schalter unter Appearance. Nur `livingGlass` setzt sie, lesen lassen sie sich über `ActiveGlass`.
    fileprivate(set) var usesGlass = true
    fileprivate(set) var followsTilt = true
}

/// Einzige Quelle dafür, ob eine Fläche aus Glas ist: `@ActiveGlass private var glass`, dann `glass.isOn`. Uhr und Widgets kennen die Schalter nicht, dort zählt nur iOS.
@propertyWrapper public struct ActiveGlass: DynamicProperty {
    @Environment(\.accessibilityReduceTransparency) private var reducesTransparency
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.glassSample) private var sample
    public init() {}
    @MainActor public var wrappedValue: GlassLook {
        if let sample { return GlassLook(usesGlass: sample, reducesMotion: true) }
        return GlassLook(usesGlass: GlassLight.shared.usesGlass, followsTilt: GlassLight.shared.followsTilt,
                         reducesTransparency: reducesTransparency || Self.pretendsTransparency, reducesMotion: reducesMotion || Self.pretendsMotion)
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Dieselben Startzeichen wie in `Pruefansicht`: Im Simulator lassen sich die Einstellungen von iOS im Test nicht umlegen.
    private static let pretendsTransparency = ProcessInfo.processInfo.arguments.contains("-transparenz-reduziert")
    private static let pretendsMotion = ProcessInfo.processInfo.arguments.contains("-bewegung-reduziert")
    #else
    private static let pretendsTransparency = false, pretendsMotion = false
    #endif
}

public extension EnvironmentValues {
    /// Nur für die beiden Vorschauen unter Appearance: mit oder ohne Glas, egal was gerade gilt.
    @Entry var glassSample: Bool?
}

/// Das Licht einer einzelnen Kante. SwiftUI malt eine Kante bei jedem neuen Platz mit dem Prozessor auf dem Hauptthread, deshalb bekommt ihn nur, wer zu sehen ist.
@MainActor @Observable
private final class EdgeLight {
    var place = GlassLight.shared.place
    @ObservationIgnored var isVisible = true
    /// War verborgen, während sich das Licht bewegte, und gleitet jetzt nach.
    @ObservationIgnored private var isBehind = false

    func follow(_ target: Double) {
        guard isVisible else { isBehind = true; return }
        guard place != target else { isBehind = false; return }
        let way = target - place
        if isBehind, abs(way) > 0.01 { place += way * 0.2 } else { isBehind = false; place = target }
    }
}

/// Kante aus Glas: eine ruhige Linie rundherum, darauf Licht, das von oben kommt und nach unten ausläuft.
/// Ohne Glas gibt es keine Kante, außer `keepsLine`: Dann hat die Linie eine Bedeutung. Mit „Transparenz reduzieren“ bleibt eine klare, gleichmäßige Linie.
struct GlassRim<Outline: InsettableShape>: View {
    let shape: Outline, line: Color, strength: Double
    var keepsLine = false
    @ActiveGlass private var glass
    @State private var edge = EdgeLight()

    var body: some View {
        if glass.reducesTransparency {
            shape.strokeBorder(.white.opacity(0.24), lineWidth: 1)
        } else if !glass.isOn {
            if keepsLine { shape.strokeBorder(line, lineWidth: 1) }
        } else {
            shape.strokeBorder(line, lineWidth: 1).overlay { LitRim(shape: shape, strength: strength, edge: edge) }
                #if os(iOS)
                .onGeometryChange(for: Bool.self) { proxy in
                    guard let window = proxy.bounds(of: .scrollView) else { return true }
                    return window.intersects(CGRect(origin: .zero, size: proxy.size))
                } action: { edge.isVisible = $0 }
                .onAppear { GlassMotion.shared.show(edge) }
                .onDisappear { GlassMotion.shared.hide(edge) }
                #endif
        }
    }
}

/// Der einzige Teil einer Karte, der sich mit der Neigung neu zeichnet.
private struct LitRim<Outline: InsettableShape>: View {
    let shape: Outline, strength: Double, edge: EdgeLight
    var body: some View { Gleam(shape: shape, strength: strength, place: edge.place).opacity(GlassLight.shared.glow).allowsHitTesting(false) }

    private struct Gleam: View, Animatable {
        let shape: Outline, strength: Double
        var place: Double
        var animatableData: Double { get { place } set { place = newValue } }
        var body: some View {
            #if DEBUG
            let _ = Zeichenzaehler.rims += Zeichenzaehler.isRolling ? 1 : 0
            #endif
            shape.strokeBorder(EllipticalGradient(stops: [.init(color: .white.opacity(strength), location: 0), .init(color: .white.opacity(strength * 0.58), location: 0.3),
                                                          .init(color: .white.opacity(strength * 0.16), location: 0.65), .init(color: .white.opacity(0), location: 1)],
                                                  center: UnitPoint(x: GlassTilt.center(place), y: 0), startRadiusFraction: 0, endRadiusFraction: 1), lineWidth: 1)
        }
    }
}

/// Feiner Schein auf der oberen Fläche. Er liegt fast ganz im Rand über der ersten Zeile, damit blasse Schrift darauf bei 4,5 zu 1 bleibt.
struct GlassSheen<Outline: Shape>: View {
    let shape: Outline
    @ActiveGlass private var glass
    var body: some View {
        if glass.isOn {
            shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.05), location: 0), .init(color: .white.opacity(0.025), location: 0.2),
                                              .init(color: .white.opacity(0.01), location: 0.36), .init(color: .white.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom))
                .opacity(GlassLight.shared.glow).allowsHitTesting(false)
        }
    }
}

extension GlassSheen where Outline == UnevenRoundedRectangle {
    /// Für Karten und Zeilen: immer gleich hoch, egal wie lang die Karte ist. Gehört mit `alignment: .top` auf die Fläche.
    static func top(radius: CGFloat) -> some View {
        GlassSheen(shape: UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)).frame(maxHeight: 44)
    }
}

#if os(iOS)
/// Bewegt das Licht: einmal beim Öffnen der App und danach mit der Neigung. Solange eine Seite rollt, ruht es: Die Hand kippt dabei immer ein wenig, und jede neu gemalte Kante hielte das Rollen auf. Arbeitet nur, solange die App vorn ist und eine Glaskante zu sehen ist.
/// Ohne `livingGlass` an der Wurzel, also in Widgets, tut es nichts und legt auch keinen `CMMotionManager` an.
@MainActor
private final class GlassMotion {
    static let shared = GlassMotion()
    /// Der einzige in der App, so verlangt es Apple.
    private lazy var manager = CMMotionManager()
    private var edges: [ObjectIdentifier: EdgeLight] = [:]
    private var stage: LivingGlass.Stage?
    private var tilt = GlassTilt()
    /// Seit dem Öffnen der App ist das Glas schon einmal aufgeleuchtet.
    private var hasLit = false
    private var work: Task<Void, Never>?

    func show(_ edge: EdgeLight) {
        // Unter einer anderen Seite hat sie alles verpasst, auch ein ruhig gestelltes Licht.
        if edge.place != GlassLight.shared.place { edge.place = GlassLight.shared.place }
        edges[ObjectIdentifier(edge)] = edge; update()
    }
    func hide(_ edge: EdgeLight) { edges[ObjectIdentifier(edge)] = nil; update() }
    func adapt(_ stage: LivingGlass.Stage) {
        let before = self.stage
        self.stage = stage
        if let before, before.followsTilt != stage.followsTilt {
            // Hält auch den Sensor an. `update` beginnt danach neu, ohne Neigung bleibt es beim Aufleuchten.
            stop()
            if !stage.followsTilt { tilt = GlassTilt(); withAnimation(stage.isCalm ? nil : .smooth(duration: 0.4)) { turn(to: 0) } }
        }
        update()
    }

    private func update() {
        guard let stage else { return }
        let light = GlassLight.shared
        if stage.isCalm {
            stop(); tilt = GlassTilt(); hasLit = stage.phase != .background
            turn(to: 0)
            if light.glow != 1 { light.glow = 1 }
            return
        }
        if stage.phase == .background { hasLit = false }
        // Vor dem Aufleuchten: matt, das Licht wartet am rechten Rand.
        if !hasLit, light.glow != 0 { light.glow = 0; turn(to: 0.9) }
        guard stage.phase == .active, !edges.isEmpty else { return stop() }
        guard work == nil else { return }
        work = Task {
            guard !Task.isCancelled else { return }
            if !hasLit {
                hasLit = true
                withAnimation(.smooth(duration: 0.6)) { light.glow = 1; turn(to: tilt.place) }
                // Die Neigung kommt erst danach, sonst bräche sie die Bewegung ab.
                try? await Task.sleep(for: .seconds(0.7))
            }
            if !Task.isCancelled, self.stage?.followsTilt == true { follow() }
        }
    }

    /// Alle Kanten auf einmal, auch die verborgenen.
    private func turn(to place: Double) {
        GlassLight.shared.place = place
        for edge in edges.values where edge.place != place { edge.place = place }
    }

    private func follow() {
        #if DEBUG && targetEnvironment(simulator)
        if let fixed = Self.fixedGravity { turn(to: GlassTilt.target(gravityX: fixed)) }
        if Self.wobbles { wobble() }
        #endif
        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1 / GlassTilt.rate
        // Auf der Hauptschleife, weil dort gezeichnet wird: 25 kurze Rechnungen in der Sekunde.
        manager.startDeviceMotionUpdates(to: .main) { motion, _ in
            guard let x = motion?.gravity.x else { return }
            MainActor.assumeIsolated { GlassMotion.shared.take(x) }
        }
    }

    private func take(_ gravityX: Double) {
        // Nach dem Anhalten kann noch eine Messung unterwegs sein, auch wenn der Schalter gerade erst aus ist.
        guard work != nil, stage?.followsTilt == true else { return }
        // In dieser Betriebsart läuft die Hauptschleife vom ersten Rollen bis zum Stillstand, in jeder rollenden Fläche.
        if RunLoop.main.currentMode == .tracking {
            #if DEBUG
            Zeichenzaehler.tilts += 1
            #endif
            return
        }
        _ = tilt.take(gravityX: gravityX)
        GlassLight.shared.place = tilt.place
        for edge in edges.values { edge.follow(tilt.place) }
    }

    private func stop() {
        guard let work else { return }
        work.cancel(); self.work = nil
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// `-wackeln`: kippt 25-mal in der Sekunde hin und her, wie eine Hand beim Rollen.
    private static let wobbles = ProcessInfo.processInfo.arguments.contains("-wackeln")
    private func wobble() {
        Task {
            var time = 0.0
            while work != nil, stage?.followsTilt == true { time += 1 / GlassTilt.rate; take(0.12 * sin(time * 4)); try? await Task.sleep(for: .seconds(1 / GlassTilt.rate)) }
        }
    }

    /// `-neigung 0.3`: feste Neigung für Bilder, der Simulator misst keine. Positiv heißt rechte Seite tiefer.
    private static let fixedGravity: Double? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let place = arguments.firstIndex(of: "-neigung"), arguments.indices.contains(place + 1) else { return nil }
        return Double(arguments[place + 1])
    }()
    #endif
}

private struct LivingGlass: ViewModifier {
    /// `isCalm`: „Bewegung reduzieren“, „Transparenz reduzieren“, Energiesparmodus oder ohne Glas. Dann steht das Licht ruhig oben.
    /// Ohne `followsTilt` leuchtet es noch auf, folgt aber nicht der Neigung.
    struct Stage: Equatable { let phase: ScenePhase, isCalm: Bool, followsTilt: Bool }
    let usesGlass: Bool, followsTilt: Bool
    @Environment(\.scenePhase) private var phase
    @ActiveGlass private var glass
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
            .onChange(of: usesGlass, initial: true) { _, isOn in GlassLight.shared.usesGlass = isOn }
            .onChange(of: followsTilt, initial: true) { _, isOn in GlassLight.shared.followsTilt = isOn }
            .onChange(of: Stage(phase: phase, isCalm: !glass.isOn || glass.reducesMotion || savesPower, followsTilt: glass.followsTilt), initial: true) { _, stage in GlassMotion.shared.adapt(stage) }
    }
}

public extension View {
    /// Einmal an der Wurzel der iPhone-App: Die Glaskanten leuchten beim Öffnen auf und folgen danach der Neigung.
    /// `usesGlass` und `followsTilt` sind die Schalter unter Appearance.
    func livingGlass(usesGlass: Bool, followsTilt: Bool) -> some View { modifier(LivingGlass(usesGlass: usesGlass, followsTilt: followsTilt)) }
}
#endif
#endif
