import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was unter Appearance für die Übersicht gewählt ist, auch hinter ihrem Platzhalter beim Laden.
struct UebersichtKulisse: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.data.settings.scenery {
        case .weather: TimelineView(.everyMinute) { time in SkyBackdrop(weather: weather?.symbol, daytime: daytime(at: time.date)) }
        // Etwas dunkler als hinter der Belastung, weil hier kleine graue Schrift auf dem Bild steht und mindestens 4,5 zu 1 Kontrast braucht. Darunter läuft es ins Graphit aus.
        case .dunes: Backdrop(image: .landschaftDuenen, height: 480, shade: 0.52)
        case .sky: Backdrop(image: .himmelKlar, height: 480, shade: 0.4)
        case .none: Theme.page.ignoresSafeArea().accessibilityHidden(true)
        }
    }

    private var weather: WeatherService.Current? { model.data.settings.weatherEnabled ? WeatherService.shared.current : nil }

    /// Mit Wetter nach der Sonne am Ort, sonst nach der Uhr. Die Begrüßung geht immer nach der Uhr.
    private func daytime(at now: Date) -> Daytime { weather.map { Daytime($0.sun.light(at: now)) } ?? .at(model.clock) }
}

/// Himmel, passend zu Wetter und Tageszeit. Läuft nach unten in das Graphit der Seite aus.
struct SkyBackdrop: View {
    /// SF Symbol des aktuellen Wetters, `nil` ohne Wetterdaten.
    let weather: String?
    let daytime: Daytime

    private var image: ImageResource {
        let sky = weather ?? ""
        if ["rain", "snow", "sleet", "drizzle", "fog", "bolt", "hail", "tropicalstorm", "hurricane"].contains(where: sky.contains) || sky == "cloud.fill" { return daytime == .night ? .himmelNacht : .himmelBedeckt }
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
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.isBackdropInView) private var isInView
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// `x` als Anteil der Breite, `y` in Punkten.
    private struct Star { let x: Double, y: Double, radius: Double, seconds: Double, start: Double }
    /// Sie liegen am Rand und über der Kopfleiste, neben Titel, Datum samt Pfeilen, Mond und Bergen.
    private static let stars = [
        Star(x: 0.055, y: 20, radius: 1.1, seconds: 5.1, start: 0), Star(x: 0.29, y: 14, radius: 1.3, seconds: 6.3, start: 0.4),
        Star(x: 0.40, y: 50, radius: 0.9, seconds: 4.3, start: 0.7), Star(x: 0.58, y: 20, radius: 1.2, seconds: 7.1, start: 0.1),
        Star(x: 0.66, y: 50, radius: 1.0, seconds: 5.7, start: 0.5), Star(x: 0.76, y: 14, radius: 1.0, seconds: 4.7, start: 0.9),
        Star(x: 0.965, y: 22, radius: 1.3, seconds: 6.7, start: 0.2), Star(x: 0.02, y: 120, radius: 1.2, seconds: 5.9, start: 0.6),
        Star(x: 0.09, y: 152, radius: 1.0, seconds: 4.9, start: 0.3), Star(x: 0.95, y: 124, radius: 1.3, seconds: 7.3, start: 0.8),
    ]

    private var reducesMotion: Bool {
        #if DEBUG
        if Pruefansicht.reducesMotion { return true }
        #endif
        return systemReducesMotion
    }

    private var isStill: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if !Pruefansicht.twinkles { return true }
        #endif
        return reducesMotion || savesPower || !isInView
    }

    var body: some View {
        Group {
            // Im Stillstand braucht es keinen Zeitgeber.
            if isStill {
                sky(at: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 12)) { time in sky(at: time.date.timeIntervalSinceReferenceDate) }
            }
        }
        .frame(height: 170).frame(maxHeight: .infinity, alignment: .top)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func sky(at seconds: Double) -> some View {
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
}

extension EnvironmentValues {
    /// Ob von der Kulisse hinter einer rollenden Seite noch der Himmel zu sehen ist.
    @Entry var isBackdropInView = true
}
