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
    /// Wo das Licht steht, siehe `GlassTilt`. Liest nur die Kante, sonst zeichnete sich mit jeder Neigung mehr neu.
    fileprivate(set) var place = 0.0
    /// 0 ist mattes Graphit, 1 volles Glas.
    fileprivate(set) var glow = 1.0
}

/// Kante aus Glas: eine ruhige Linie rundherum, darauf Licht, das von oben kommt und nach unten ausläuft.
/// Mit „Transparenz reduzieren“ bleibt eine klare, gleichmäßige Linie.
struct GlassRim<Outline: InsettableShape>: View {
    let shape: Outline, line: Color, strength: Double
    @Environment(\.accessibilityReduceTransparency) private var isPlain
    @Namespace private var id

    var body: some View {
        if isPlain {
            shape.strokeBorder(.white.opacity(0.24), lineWidth: 1)
        } else {
            shape.strokeBorder(line, lineWidth: 1).overlay { LitRim(shape: shape, strength: strength) }
                #if os(iOS)
                .onAppear { GlassMotion.shared.show(id) }
                .onDisappear { GlassMotion.shared.hide(id) }
                #endif
        }
    }
}

/// Der einzige Teil einer Karte, der sich mit der Neigung neu zeichnet.
private struct LitRim<Outline: InsettableShape>: View {
    let shape: Outline, strength: Double
    var body: some View { Gleam(shape: shape, strength: strength, place: GlassLight.shared.place).opacity(GlassLight.shared.glow).allowsHitTesting(false) }

    private struct Gleam: View, Animatable {
        let shape: Outline, strength: Double
        var place: Double
        var animatableData: Double { get { place } set { place = newValue } }
        var body: some View {
            shape.strokeBorder(EllipticalGradient(stops: [.init(color: .white.opacity(strength), location: 0), .init(color: .white.opacity(strength * 0.58), location: 0.3),
                                                          .init(color: .white.opacity(strength * 0.16), location: 0.65), .init(color: .white.opacity(0), location: 1)],
                                                  center: UnitPoint(x: GlassTilt.center(place), y: 0), startRadiusFraction: 0, endRadiusFraction: 1), lineWidth: 1)
        }
    }
}

/// Feiner Schein auf der oberen Fläche. Er liegt fast ganz im Rand über der ersten Zeile, damit blasse Schrift darauf bei 4,5 zu 1 bleibt.
struct GlassSheen<Outline: Shape>: View {
    let shape: Outline
    @Environment(\.accessibilityReduceTransparency) private var isPlain
    var body: some View {
        if !isPlain {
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
/// Bewegt das Licht: einmal beim Öffnen der App und danach mit der Neigung. Arbeitet nur, solange die App vorn ist und eine Glaskante zu sehen ist.
/// Ohne `livingGlass()` an der Wurzel, also in Widgets, tut es nichts und legt auch keinen `CMMotionManager` an.
@MainActor
private final class GlassMotion {
    static let shared = GlassMotion()
    /// Der einzige in der App, so verlangt es Apple.
    private lazy var manager = CMMotionManager()
    private var edges: Set<Namespace.ID> = []
    private var stage: LivingGlass.Stage?
    private var tilt = GlassTilt()
    /// Seit dem Öffnen der App ist das Glas schon einmal aufgeleuchtet.
    private var hasLit = false
    private var work: Task<Void, Never>?

    func show(_ edge: Namespace.ID) { edges.insert(edge); update() }
    func hide(_ edge: Namespace.ID) { edges.remove(edge); update() }
    func adapt(_ stage: LivingGlass.Stage) { self.stage = stage; update() }

    private func update() {
        guard let stage else { return }
        let light = GlassLight.shared
        if stage.isCalm {
            stop(); tilt = GlassTilt(); hasLit = stage.phase != .background
            if light.place != 0 { light.place = 0 }
            if light.glow != 1 { light.glow = 1 }
            return
        }
        if stage.phase == .background { hasLit = false }
        // Vor dem Aufleuchten: matt, das Licht wartet am rechten Rand.
        if !hasLit, light.glow != 0 { light.glow = 0; light.place = 0.9 }
        guard stage.phase == .active, !edges.isEmpty else { return stop() }
        guard work == nil else { return }
        work = Task {
            guard !Task.isCancelled else { return }
            if !hasLit {
                hasLit = true
                withAnimation(.smooth(duration: 0.6)) { light.glow = 1; light.place = tilt.place }
                // Die Neigung kommt erst danach, sonst bräche sie die Bewegung ab.
                try? await Task.sleep(for: .seconds(0.7))
            }
            if !Task.isCancelled { follow() }
        }
    }

    private func follow() {
        #if DEBUG && targetEnvironment(simulator)
        if let fixed = Self.fixedGravity { GlassLight.shared.place = GlassTilt.target(gravityX: fixed) }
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
        // Nach dem Anhalten kann noch eine Messung unterwegs sein.
        guard work != nil, tilt.take(gravityX: gravityX) else { return }
        GlassLight.shared.place = tilt.place
    }

    private func stop() {
        guard let work else { return }
        work.cancel(); self.work = nil
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// `-neigung 0.3`: feste Neigung für Bilder, der Simulator misst keine. Positiv heißt rechte Seite tiefer.
    private static let fixedGravity: Double? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let place = arguments.firstIndex(of: "-neigung"), arguments.indices.contains(place + 1) else { return nil }
        return Double(arguments[place + 1])
    }()
    #endif
}

private struct LivingGlass: ViewModifier {
    /// `isCalm`: „Bewegung reduzieren“, „Transparenz reduzieren“ oder Energiesparmodus. Dann steht das Licht ruhig oben.
    struct Stage: Equatable { let phase: ScenePhase, isCalm: Bool }
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
            .onChange(of: Stage(phase: phase, isCalm: reduceMotion || reduceTransparency || savesPower), initial: true) { _, stage in GlassMotion.shared.adapt(stage) }
    }
}

public extension View {
    /// Einmal an der Wurzel der iPhone-App: Die Glaskanten leuchten beim Öffnen auf und folgen danach der Neigung.
    func livingGlass() -> some View { modifier(LivingGlass()) }
}
#endif
#endif
