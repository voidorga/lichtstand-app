#if canImport(SwiftUI)
import LichtstandKit
import SwiftUI

/// Einzige Quelle für Farben, Abstände und Schrift. Literale Farben außerhalb dieser Datei stoppt die CI.
public enum Theme {
    // Flächen: neutrales Graphit, von hinten nach vorn
    public static let page = hex(0x1F2023)
    /// Kopfbereich, der sich von der Seite abhebt (Journal, Leisten).
    public static let raised = hex(0x292B30)
    public static let card = hex(0x33353C)
    /// Ruhige Zeile in langen Listen.
    public static let cardFlat = hex(0x2E3037)
    /// Fläche auf einer Karte: Kapseln, Auswahl, runde Knöpfe.
    public static let cardStrong = hex(0x43454D)
    /// Vertiefung: leere Ringe und Balken.
    public static let track = hex(0x222429)
    public static let line = hex(0x41434A)
    /// Rand einer festen Fläche, die ohne Glas an Stelle einer gläsernen steht.
    public static let solidEdge = hex(0x50525A)
    // Text
    public static let text = hex(0xF7F7F9)
    public static let textSoft = hex(0xB2B3BB)
    public static let textFaint = hex(0x9E9FA8)
    // Die drei Hauptwerte als einzelner Ton. Für Ringe und Balken gibt es die Verläufe in `Ramp`.
    public static let load = hex(0xF7B04E)
    public static let recovery = hex(0xA9DB45)
    public static let sleep = hex(0x8C9FF0)
    public static let energy = hex(0x86C540)
    // Bedeutung
    public static let good = hex(0x7BC98F)
    public static let attention = hex(0xF4A049)
    public static let alert = hex(0xF0705A)
    public static let neutral = hex(0xE8DC57)
    // Bereiche
    /// Knöpfe, Auswahl, Bewegung.
    public static let accent = hex(0x59BBA4)
    public static let today = hex(0x90B4FF)
    public static let strength = hex(0xF2A842)
    public static let food = hex(0xF278A8)
    public static let nutrition = hex(0x9A90F5)
    public static let water = hex(0x6CB6F5)
    public static let carbs = hex(0xF7AE45), protein = hex(0xF278A8), fat = hex(0x86A2F8)
    /// Haken an erledigten Tagen.
    public static let gold = hex(0xA18742), goldEdge = hex(0xCDB061)
    /// Text und Zeichen auf hellen, kräftigen Flächen.
    public static let onAccent = hex(0x17181B)
    /// Helle Kapsel der gewählten Auswahl.
    public static let selected = hex(0xF4F4F6)
    /// Schraffur des Zielbereichs.
    public static let hatch = hex(0x8A6732), hatchLight = hex(0xA8926A)
    // Nachtflächen der Schlafseite
    public static let nightTop = hex(0x2A3152), nightPage = hex(0x151929), nightCard = hex(0x23283E), nightLine = hex(0x333A58), nightTrack = hex(0x181C2E)
    // Glaskugel des Begleiters
    public static let orbTop = hex(0x646778), orbBottom = hex(0x26272D)

    /// Krafttraining auf der Uhr, Werte aus demselben Entwurf. Hauptknopf und Kopfzeit nehmen `strength` und `Fitness`.
    public enum Uhr {
        // Lichtschein oben: Satz läuft, angehalten. Vor dem Satz `strength`, in der Pause `Fitness.restSign`, gesichert `good`.
        public static let work = Theme.hex(0xFF8A4C), paused = Theme.hex(0x8B8C94)
        /// Zeilen unter dem Namen der Übung.
        public static let soft = Theme.hex(0xC9CAD1)
        /// „Beenden“ und „Verwerfen“, Schrift darauf `Fitness.finishText`.
        public static let quit = Theme.hex(0x5A3A35)
        // Flächen über Schwarz: Feld, sein Rand, offener Satz, leerer Ring, „Übernehmen“.
        public static let field = Color.white.opacity(0.122), fieldRim = Color.white.opacity(0.08), open = Color.white.opacity(0.18)
        public static let track = Color.white.opacity(0.14), plain = Color.white.opacity(0.16)
        // Bernstein als Fläche: gewähltes Feld, heutige Einheit und laufende Übung, Rand, „Pause“.
        public static let chosen = Theme.strength.opacity(0.15), today = Theme.strength.opacity(0.2), todayRim = Theme.strength.opacity(0.35), hold = Theme.strength.opacity(0.25)
        // Always-On: Name, Unterzeile, Zeit im Satz, Restzeit der Pause.
        public static let dimText = Theme.hex(0xB9BAC1), dimSoft = Theme.hex(0x9B9CA4), dimWork = Theme.hex(0xC98F45), dimRest = Theme.hex(0x7F9FCF)
    }

    /// Bereich Fitness, Werte aus dem freigegebenen Entwurf, siehe `docs/ARCHITEKTUR.md`, „Krafttraining“.
    public enum Fitness {
        /// Hauptknopf: grau statt weiß, nur in diesem Bereich. `second`: der Knopf darunter.
        public static let button = Theme.hex(0x6F707E), second = Theme.hex(0x53555F)
        /// Schrift auf Knöpfen und in Menüs, die etwas löschen.
        public static let danger = Theme.hex(0xFFA08A)
        // Text neben `Theme.text`, von hell nach ruhig: Zeichen in Zeilen, Sätze, Einheiten, Unterzeilen.
        public static let bright = Theme.hex(0xDFE0E5), mid = Theme.hex(0xC3C4CB), unit = Theme.hex(0xB4B5BC), soft = Theme.hex(0xA9AAB2)
        /// Farbe des Trainings: Hantel, leere Seite. `tintText`: Schrift darauf, `tintFill`: Fläche dahinter.
        public static let tint = Theme.hex(0xFFA62B), tintText = Theme.hex(0xFFC069), tintFill = Theme.hex(0xFFA62B).opacity(0.18)
        /// Blatt von unten und die Tastenleiste über der Tastatur.
        public static let sheet = Theme.hex(0x2B2C33), keys = Theme.hex(0x3A3B43), field = Theme.hex(0x3B3D45)
        /// Bild oder Zeichen einer Übung.
        public static let picture = Theme.hex(0x3B3D45), pictureSign = Theme.hex(0xD3D4DA)
        // Grund und Leiste der Trainingsseite: braun im Satz, blau vor dem Satz und in der Pause, grau angehalten.
        public static let pauseGround = Theme.hex(0x2F3036)
        public static let workGround = Theme.hex(0x3A2822), workBar = Theme.hex(0x6A5650), workSign = Theme.hex(0xFFB95E)
        public static let restGround = Theme.hex(0x1F303C), restBar = Theme.hex(0x4B5863), restSign = Theme.hex(0x7DB1FF)
        public static let heart = Theme.hex(0xFF6A3D)
        /// Live-Aktivität: Grund auf dem Sperrbildschirm, Restzeit der Pause und Schrift auf dem orangen Knopf.
        public static let lockGround = Theme.hex(0x1B1C21).opacity(0.93), restClock = Theme.hex(0x9CC3FF), onSign = Theme.hex(0x1F2024)
        /// „Fertig“.
        public static let finish = Theme.hex(0x5D4843), finishText = Theme.hex(0xFFAB8A)
        /// Erledigter Satz. `doneSign`: Haken auf `doneMark`.
        public static let done = Theme.hex(0x2B4A3A), doneText = Theme.hex(0x8FD8AB), doneMark = Theme.hex(0x5FB981), doneSign = Theme.hex(0x14261C)
        /// Uhr-Knopf, solange er an ist, und die geschlossene Kette.
        public static let active = Theme.hex(0x6C6E7A), chain = Theme.hex(0x5A4A34)
        // Flächen und Ränder über dem Grund, von zart nach kräftig.
        public static let inner = Color.white.opacity(0.02), rimSoft = Color.white.opacity(0.04), card = Color.white.opacity(0.05), group = Color.white.opacity(0.07)
        public static let chip = Color.white.opacity(0.09), line = Color.white.opacity(0.09), knob = Color.white.opacity(0.1), rim = Color.white.opacity(0.11)
        public static let glass = Color.white.opacity(0.12), open = Color.white.opacity(0.14), barRim = Color.white.opacity(0.15), buttonRim = Color.white.opacity(0.17)
        /// `grip`: Griff oben an der Trainingsseite. `current`: Rand des Satzes, der gerade läuft oder dran ist.
        public static let grip = Color.white.opacity(0.24), current = Color.white.opacity(0.55)
        /// Schatten unter der Leiste.
        public static let shade = Color.black.opacity(0.28)
        /// Die laufende Pause.
        public static let restFill = Color.white
        // Nach dem Training: Grund der Frage nach der Anstrengung und des Abschlusses, dazu der Ring der Belastung.
        public static let effortTop = Theme.hex(0x26272D), effortGround = Theme.hex(0x4A3524), finishTop = Theme.hex(0x453D35)
        public static let load = Theme.hex(0xF1A842), loadText = Theme.hex(0xFFBF66)
        /// Bogen der Anstrengung von 1 bis 10, ein Stück je Schritt.
        public static let effort: [Color] = [0x7DB1FF, 0x6FC0D6, 0x7BC290, 0xA9CF6A, 0xE6C65A, 0xF1AC52, 0xF08F4E, 0xEB724C, 0xE2574A].map { Theme.hex($0) }
        /// Konfetti nach dem Training.
        public static let confetti: [Color] = [0xFFA62B, 0x7BC290, 0x6D8DF6, 0xF7F7F9, 0xEA854B].map { Theme.hex($0) }
        // Routinen und Übungen. `segment`: Grund eines Umschalters, `tile`: Kachel eines Satzes.
        public static let segment = Theme.hex(0x17181B), tile = Theme.hex(0x43454D)
        public static let link = Theme.hex(0x7DB1FF), curve = Theme.hex(0xEA854B)
        // Fotos: Grund der Kamera und des großen Fotos, Flächen über dem Bild, der helle Hinweis danach und der Knopf zu den Fotos.
        public static let camera = Theme.hex(0x0D0E10), cameraGlass = Theme.hex(0x17181B).opacity(0.8), cameraKnob = Color.black.opacity(0.4)
        public static let notice = Theme.hex(0xF4F4F6), noticeShade = Color.black.opacity(0.4), albumTop = Theme.hex(0x6A6F7E), albumEnd = Theme.hex(0x33363E)
        // Startseite, Kalender und Verlauf: Kapsel eines Tages, Text unter einer großen Zahl, Fläche des Kalenders, „Heute“ und ein Muskel mit weniger Sätzen.
        public static let day = Theme.hex(0x3B3C43), caption = Theme.hex(0xD5D6DC), calendar = Theme.hex(0x2E3038), toToday = Theme.hex(0xB3D0FF), lessSets = Theme.hex(0xC98D3F)
        // Teilen: Karo hinter einem Bild ohne Foto, der Platz daneben, Punkte darunter, Rand eines ausgeschalteten Werts und der Schatten.
        public static let checkLight = Theme.hex(0x3B3D45), checkDark = Theme.hex(0x30323A), pane = Color.white.opacity(0.06), dot = Color.white.opacity(0.32)
        public static let offRim = Color.white.opacity(0.2), pictureShade = Color.black.opacity(0.35), textShade = Color.black.opacity(0.45)
        /// Muskelkarte: Umriss, Muskel in Ruhe, Hauptmuskel und was mithilft.
        public static let body = Theme.hex(0x3C3E47), muscle = Theme.hex(0x5B5E69), mainMuscle = Theme.hex(0xF1A842), helper = Theme.hex(0xA87C42)
    }

    /// Planseiten und die Seite vor dem Start, Werte aus dem freigegebenen Entwurf.
    public enum Plan {
        // Oberes Ende des Verlaufs: laufend, angehalten, vor dem Start. `unitGround`: worin der letzte endet.
        public static let running = Theme.hex(0x3A5542), resting = Theme.hex(0x3B3D47), unit = Theme.hex(0x453D35), unitGround = Theme.hex(0x2D2F37)
        /// Bogen und Ring: Spur, erledigt, erledigt in einem angehaltenen Plan, offen, ausgelassen. `tick`: der gestrichelte Kreis innen.
        public static let track = Theme.hex(0x17181B), done = Theme.hex(0x5EBBA0), doneResting = Theme.hex(0x8D909C), open = Theme.hex(0x3B3C42), skipped = Theme.hex(0x6C6E79), tick = Color.white.opacity(0.08)
        /// Hantel im Bogen, Schrift zur laufenden Woche, Sport ohne Hantel.
        public static let sign = Theme.hex(0x5ED0A2), word = Theme.hex(0x5FD3A7), move = Theme.hex(0x25C4A0)
        // Balken einer Woche.
        public static let barDone = Theme.hex(0x7BC290), barSkipped = Theme.hex(0x8B8C94), barOpen = Theme.hex(0x474950)
        /// Gewählte Zeile in einem Blatt und die Zeile „Gerät“.
        public static let chosen = Theme.hex(0x454852), device = Theme.hex(0x52545E)
        // Zeilen im Zeitplan.
        public static let restRow = Color.white.opacity(0.03), restMark = Color.white.opacity(0.05), line = Color.white.opacity(0.05), dashed = Color.white.opacity(0.19)
        // „Plan erstellen“: Grund der Fragen, oberes Ende beim Entstehen und in der Vorschau, Fläche hinter „Studio, Zuhause“, laufender Schritt.
        public static let build = Theme.hex(0x26272D), making = Theme.hex(0x3B342A), draft = Theme.hex(0x2F4437), switchGround = Theme.hex(0x1B1C20), ring = Theme.hex(0xF9BE68)
        /// Unterzeile auf der hellen, gewählten Kachel, und der leere Kreis einer Möglichkeit.
        public static let onLight = Theme.hex(0x4B4D56), unchosen = Color.white.opacity(0.24)
    }

    /// Auswertungen im Bereich Fitness, siehe `docs/ARCHITEKTUR.md`, „Auswertungen“.
    public enum Analysis {
        /// Auswahlleiste, gewählt ist `Fitness.button`.
        public static let segmentGround = hex(0x17181B)
        public static let sentence = hex(0xE4E5EA), link = hex(0x7DB1FF)
        /// Werte je Art und das Zeichen für Ausdauer, das für Kraft ist `Fitness.tint`.
        public static let muscular = hex(0xEA854B), cardio = hex(0x4FC79A), cardioSign = hex(0x25C4A0)
        /// Eigener Bereich hinter der Kurve und der Zustand darin.
        public static let band = hex(0x7BC290).opacity(0.15), optimal = hex(0x8FD8AB)
        // Muskeln: Erholung und Menge der Sätze.
        public static let ready = hex(0x5FC85A), waiting = hex(0xF1A842), high = hex(0xF1A842), middle = hex(0xC08A40), low = hex(0x8D6D42)
        /// Körperbild, die kleinen Bilder in der Liste sind etwas heller.
        public static let silhouette = hex(0x3C3E47), muscle = hex(0x5B5E69), smallSilhouette = hex(0x44464F), smallMuscle = hex(0x61646F)
        /// Grundlinie der Balken.
        public static let baseline = Color.white.opacity(0.14)
    }

    static func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    public static func color(_ s: Standing) -> Color {
        switch s { case .good: good; case .okay: text; case .attention: attention; case .unknown: textFaint }
    }
    public static func color(_ s: SleepStage) -> Color {
        switch s {
        case .deep: hex(0x9A7BF5)
        case .core, .asleep: hex(0x5B97F7)
        case .rem: hex(0xA9CBFB)
        case .awake, .inBed: hex(0xF5A26B)
        }
    }
    /// Zone 1…5
    public static func zone(_ index: Int) -> Color {
        [hex(0x7FA6F8), accent, recovery, load, alert][min(max(index, 0), 4)]
    }

    public enum Space { public static let xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0 }
    public enum Radius { public static let card = 26.0, row = 15.0, small = 12.0 }
}

/// Farbverlauf eines Werts vom Anfang bis zum Ende seiner Skala, mit beliebig vielen Stufen an festen Stellen 0…1.
public struct Ramp: Sendable {
    public struct Stop: Sendable { public let place: Double, color: Color }
    /// Nach der Stelle sortiert, die erste liegt bei 0, die letzte bei 1.
    public let stops: [Stop]
    /// Gleichmäßig verteilte Töne für Verläufe ohne Stellen. Mit Stellen besser `gradient`.
    public let colors: [Color]
    /// Wie stark `textColor` an einer Stelle aufhellt, 0…1.
    private let lift: @Sendable (Double) -> Double

    init(_ start: UInt32, _ middle: UInt32, _ end: UInt32) {
        let three = [Theme.hex(start), Theme.hex(middle), Theme.hex(end)]
        stops = three.enumerated().map { Stop(place: Double($0.offset) / 2, color: $0.element) }
        colors = three
        lift = { max(0, $0 * 2 - 1) * 0.45 }
    }
    init(stops places: [(place: Double, color: UInt32)]) {
        let sorted = places.map { Stop(place: $0.place, color: Theme.hex($0.color)) }
        stops = sorted
        colors = (0...12).map { Self.color(at: Double($0) / 12, in: sorted) }
        // Hier sind beide Enden dunkel, die Mitte ist hell genug.
        lift = { min(1, max(1 - $0 / 0.3, ($0 - 0.5) / 0.3, 0)) * 0.5 }
    }

    public var start: Color { color(at: 0) }
    public var middle: Color { color(at: 0.5) }
    public var end: Color { color(at: 1) }

    /// Ton an der Stelle 0…1.
    public func color(at place: Double) -> Color { Self.color(at: place, in: stops) }
    private static func color(at place: Double, in stops: [Stop]) -> Color {
        guard let next = stops.firstIndex(where: { $0.place >= place }) else { return stops.last?.color ?? Theme.text }
        guard next > 0 else { return stops[0].color }
        let low = stops[next - 1], high = stops[next]
        return low.color.mix(with: high.color, by: (place - low.place) / max(high.place - low.place, 0.0001))
    }
    /// Derselbe Ton für kleine Schrift. Dunkle Enden werden heller, damit er auch auf `cardStrong` lesbar bleibt.
    public func textColor(at place: Double) -> Color { color(at: place).mix(with: .white, by: lift(min(max(place, 0), 1))) }
    /// Verlauf mit den Stellen der Stufen, z. B. für eine Kurve von `.bottom` nach `.top`.
    public func gradient(startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(stops: stops.map { Gradient.Stop(color: $0.color, location: $0.place) }, startPoint: startPoint, endPoint: endPoint)
    }

    public static let load = Ramp(0xFCE998, 0xF7B955, 0xEE7A35)
    public static let recovery = Ramp(0xF0F268, 0xB6E048, 0x469A2A)
    public static let sleep = Ramp(0xBAD2FB, 0x8794E2, 0x5C52CE)
    /// Schlafwert im Verlauf: schwache Nächte rot und orange, mittlere gelb, gute blau bis violett.
    public static let sleepTrend = Ramp(stops: [(0, 0xF2453D), (0.45, 0xF2653D), (0.6, 0xFB9A3C), (0.7, 0xF5DC4A), (0.8, 0x6CC6F0), (0.9, 0x7C8CF5), (1, 0x8A63F2)])
    public static let energy = Ramp(0x4F9E2B, 0x82C23A, 0xB5E04A)
    /// Niedrig blau, dann grün, gelb und orange, hoch rot. Passt zu den Grenzen 40 und 70.
    public static let stress = Ramp(stops: [(0, 0x4C8DFF), (0.3, 0x45CF8B), (0.48, 0xF5DC4A), (0.64, 0xFB9A3C), (0.85, 0xF2453D), (1, 0xF2453D)])
    public static let accent = Ramp(0x8FDCC8, 0x59BBA4, 0x3E9C86)
    public static let food = Ramp(0xFFC2DA, 0xF278A8, 0xD94C86)
    /// Wert für das Essen, bewusst ruhig statt pink.
    public static let nutrition = Ramp(0xC9C4FF, 0x9A90F5, 0x6F63D9)
    public static let water = Ramp(0xBFE2FF, 0x6CB6F5, 0x3D82D8)
    /// Energiebilanz: Defizit, ausgeglichen, Überschuss.
    public static let balance = Ramp(0xF07A3A, 0xE9E7DC, 0x6A64DC)
    static let orb = Ramp(0xFFE9A6, 0xF9BE68, 0xF08B3A)
}

public extension Font {
    /// Große Werte. Feste Größe für Rahmen, die nicht mitwachsen. In Karten und Listen `scaledFigure` benutzen.
    static func figure(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold).monospacedDigit() }
    static let pageTitle = Font.system(.title2, weight: .semibold)
    static let sectionTitle = Font.headline
}

/// Zahl, die mit der Schriftgröße des Systems wächst.
private struct ScaledFigure: ViewModifier {
    @ScaledMetric private var size: CGFloat
    init(size: CGFloat, relativeTo style: Font.TextStyle) { _size = ScaledMetric(wrappedValue: size, relativeTo: style) }
    func body(content: Content) -> some View { content.font(.figure(size)) }
}

public extension DynamicTypeSize {
    /// Wachstum für Ringe, Skalen und Kapseln, deren Rahmen die Schrift begrenzt.
    var frameScale: CGFloat { isAccessibilitySize ? 1.5 : self > .xLarge ? 1.2 : 1 }
}

public extension View {
    func scaledFigure(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> some View { modifier(ScaledFigure(size: size, relativeTo: style)) }
}
#endif
