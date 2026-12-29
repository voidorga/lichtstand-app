import LichtstandUI
import SwiftUI

/// Himmel hinter der Übersicht, passend zu Wetter und Tageszeit. Läuft nach unten in das Graphit der Seite aus.
struct SkyBackdrop: View {
    /// SF Symbol des aktuellen Wetters, `nil` ohne Wetterdaten.
    let weather: String?
    let daytime: Daytime

    private var image: ImageResource {
        let sky = weather ?? ""
        if ["rain", "snow", "sleet", "drizzle", "fog", "bolt", "hail"].contains(where: sky.contains) || sky == "cloud.fill" { return daytime == .night ? .himmelNacht : .himmelBedeckt }
        switch daytime { case .night: return .himmelNacht; case .morning, .evening: return .himmelAbend; case .day: return .himmelKlar }
    }

    var body: some View { Backdrop(image: image, height: 480, shade: daytime == .night ? 0.05 : 0.34) }
}

/// Bild am oberen Rand, das nach unten in das Graphit der Seite ausläuft.
struct Backdrop: View {
    let image: ImageResource, height: CGFloat, shade: Double
    /// Farbe der Seite, in die das Bild unten ausläuft.
    var ground = Theme.page
    /// `false`: Unter dem Bild scheint durch, was dahinterliegt, etwa ein `PageGradient`.
    var isFilled = true
    var body: some View {
        ZStack(alignment: .top) {
            isFilled ? ground : Color.clear
            Color.clear.frame(height: height)
                .overlay { Image(image).resizable().scaledToFill() }.clipped()
                .overlay { ground.opacity(shade) }
                .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.9), location: 0.35), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        }.ignoresSafeArea().accessibilityHidden(true)
    }
}

/// Farbe über die ganze Seite: oben kräftig, nach unten ruhiger und bis ans Ende noch zu sehen. Steht beim Rollen still und geht auch ohne Bild.
struct PageGradient: View {
    let tint: Color
    var ground = Theme.page
    /// Deckkraft ganz oben.
    var strength = 0.35
    /// Anteil davon, der am unteren Rand bleibt. 0 für Blätter mit einer festen Leiste in der Farbe des Grunds.
    var rest = 0.26
    var body: some View {
        ground
            .overlay {
                LinearGradient(stops: [.init(color: tint.opacity(strength), location: 0), .init(color: tint.opacity(strength * (rest + (1 - rest) * 0.5)), location: 0.5),
                                       .init(color: tint.opacity(strength * rest), location: 0.86)], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea().accessibilityHidden(true)
    }
}

/// Einzelne Sterne, die langsam heller und wieder dunkler werden. Still bei „Bewegung reduzieren“, im Stromsparmodus, weggerollt und in Bedientests.
struct TwinklingStars: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.isBackdropInView) private var isInView

    private struct Star { let x: Double, y: Double, radius: Double, seconds: Double, start: Double }
    /// `x` als Anteil der Breite, `y` in Punkten. Sie liegen neben Titel, Datum, Mond und Bergen.
    private static let stars: [Star] = [(0.055, 20, 1.1, 5.1), (0.29, 14, 1.3, 6.3), (0.40, 50, 0.9, 4.3), (0.58, 20, 1.2, 7.1), (0.66, 50, 1.0, 5.7), (0.76, 14, 1.0, 4.7), (0.965, 22, 1.3, 6.7),
                                        (0.035, 120, 1.2, 5.9), (0.13, 152, 1.0, 4.9), (0.21, 116, 0.9, 6.1), (0.80, 118, 1.0, 5.3), (0.95, 124, 1.3, 7.3)]
        .enumerated().map { Star(x: $1.0, y: $1.1, radius: $1.2, seconds: $1.3, start: Double($0) * 0.37) }

    private var isStill: Bool {
        #if DEBUG && targetEnvironment(simulator)
        guard Pruefansicht.twinkles else { return true }
        #endif
        return reducesMotion || !isInView || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: isStill)) { time in
            let seconds = isStill ? 0 : time.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for star in Self.stars {
                    let wave = 0.5 + 0.5 * sin((seconds / star.seconds + star.start) * 2 * .pi), light = 0.15 + 0.85 * wave * wave
                    let center = CGPoint(x: star.x * size.width, y: star.y), halo = star.radius * 4
                    context.fill(Path(ellipseIn: CGRect(x: center.x - halo, y: center.y - halo, width: halo * 2, height: halo * 2)),
                                 with: .radialGradient(Gradient(colors: [Theme.text.opacity(0.35 * light), Theme.text.opacity(0)]), center: center, startRadius: 0, endRadius: halo))
                    context.fill(Path(ellipseIn: CGRect(x: center.x - star.radius, y: center.y - star.radius, width: star.radius * 2, height: star.radius * 2)), with: .color(Theme.text.opacity(light)))
                }
            }
        }
        .frame(height: 170).frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// Ob von der Kulisse hinter einer rollenden Seite noch der Himmel zu sehen ist.
    @Entry var isBackdropInView = true
}
