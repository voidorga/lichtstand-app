import AppIntents
import LichtstandKit
import LichtstandUI
import SwiftUI

// Ansichten der Live-Aktivität. Sie kennen ActivityKit nicht und lassen sich deshalb auch in Tests zeichnen.
// Farben und Zeichen sind die der Trainingsseite: orange im Satz, blau in der Pause, grau angehalten.

/// Alles, was eine Live-Aktivität zu einem Zeitpunkt zeigt. Welche Uhr läuft, entscheidet nur `KraftStand.shown`.
struct KraftBild {
    let id: UUID, title: String, stand: KraftStand, shown: KraftStand.Shown

    init(id: UUID, title: String, stand: KraftStand, isStale: Bool = false, now: Date = Date()) {
        self.id = id; self.title = title; self.stand = stand; shown = stand.shown(isStale: isStale, at: now)
    }
    /// Ohne Wiederholungen führt der Tipp gleich zum Feld dafür.
    var target: URL { (stand.needsAmount ? KraftZiel.amount : .page).url }
    var isResting: Bool { shown.phase == .resting && !shown.isRestOver }
    var tint: Color { switch shown.phase { case .working: Theme.Fitness.workSign; case .resting: Theme.Fitness.restClock; default: Theme.Fitness.bright } }
    var name: String { stand.headline(isRestOver: shown.isRestOver) }
}

// MARK: Uhren

/// Zählt vom System aus weiter, ohne dass die App etwas aktualisiert. Angehalten steht sie.
struct KraftUhr: View {
    let clock: KraftStand.Clock

    var body: some View {
        switch clock {
        case .up(let from): Text(timerInterval: Self.day(from), countsDown: false).monospacedDigit().lineLimit(1)
        case .down(let range): Text(timerInterval: range, countsDown: true).monospacedDigit().lineLimit(1)
        case .still(let from, let moment): Text(timerInterval: Self.day(from), pauseTime: moment, countsDown: false).monospacedDigit().lineLimit(1)
        case .over(let from):
            // Ein Text: Eine laufende Uhr nimmt die ganze Breite, daneben stünde das „+“ weit weg.
            Text("+\(Text(timerInterval: Self.day(from), countsDown: false))").monospacedDigit().lineLimit(1)
        }
    }
    /// Länger lässt iOS keine Live-Aktivität stehen.
    private static func day(_ start: Date) -> ClosedRange<Date> { start...start.addingTimeInterval(86_400) }
}

/// Dieselbe Uhr, nur so breit wie nötig. iOS gibt einer laufenden Uhr sonst die ganze Zeile. Zwei Minuten im Voraus ist Platz für die nächste
/// Stelle, denn neu gezeichnet wird erst beim nächsten Schritt. Dauert der länger, wird die Schrift etwas kleiner.
struct KraftUhrKnapp: View {
    let clock: KraftStand.Clock
    var now = Date()

    private var widest: String {
        let seconds: TimeInterval, sign: String
        switch clock {
        case .up(let from): seconds = now.timeIntervalSince(from) + 120; sign = ""
        case .over(let from): seconds = now.timeIntervalSince(from) + 120; sign = "+"
        case .down(let range): seconds = range.upperBound.timeIntervalSince(max(now, range.lowerBound)); sign = ""
        case .still(let from, let moment): seconds = moment.timeIntervalSince(from); sign = ""
        }
        return sign + (seconds < 600 ? "0:00" : seconds < 3600 ? "00:00" : "0:00:00")
    }
    var body: some View {
        Text(widest).lineLimit(1).monospacedDigit().fixedSize().hidden()
            .overlay(alignment: .trailing) { KraftUhr(clock: clock).minimumScaleFactor(0.6).multilineTextAlignment(.trailing).padding(.leading, -2) }
    }
}

/// Ring, der mit der Pause abläuft. Bewegt wird er vom System.
struct KraftPausenring: View {
    let clock: KraftStand.Clock?

    var body: some View {
        if case .down(let rest)? = clock {
            ProgressView(timerInterval: rest, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .progressViewStyle(.circular).tint(Theme.Fitness.restSign).accessibilityHidden(true)
        }
    }
}

// MARK: Zeichen

/// Das Zeichen von Lichtstand: Kreis mit Licht bis zur Welle.
struct KraftLogo: View {
    let size: CGFloat

    var body: some View {
        Canvas { context, area in
            let unit = area.width / 100
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
            var wave = Path()
            wave.move(to: point(11, 55))
            wave.addQuadCurve(to: point(50, 54), control: point(31, 64))
            wave.addQuadCurve(to: point(89, 52), control: point(69, 44))
            wave.addArc(center: point(50, 50), radius: 39 * unit, startAngle: .degrees(3), endAngle: .degrees(172.6), clockwise: false)
            wave.closeSubpath()
            context.fill(wave, with: .color(Theme.Fitness.workSign))
            context.stroke(Path(ellipseIn: CGRect(x: 4 * unit, y: 4 * unit, width: 92 * unit, height: 92 * unit)), with: .color(Theme.text), lineWidth: 6 * unit)
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Fünf Säulen im Satz, sonst vier Punkte, wie in der kleinen Leiste der App. Hier stehen sie still.
struct KraftSaeulen: View {
    let isWorking: Bool

    var body: some View {
        HStack(spacing: 2.4) {
            if isWorking {
                ForEach(Array([4.0, 12, 6, 14, 4].enumerated()), id: \.offset) { _, height in Capsule().frame(width: 2.2, height: height) }
            } else {
                ForEach(0..<4, id: \.self) { _ in Circle().frame(width: 3.2, height: 3.2) }
            }
        }
        .foregroundStyle(isWorking ? Theme.Fitness.workSign : Theme.Fitness.restSign).frame(height: 14).accessibilityHidden(true)
    }
}

struct KraftPuls: View {
    let pulse: Int

    var body: some View {
        HStack(spacing: 4) {
            Text(pulse, format: .number).lineLimit(1).monospacedDigit().foregroundStyle(Theme.text)
            Image(systemName: "heart.fill").foregroundStyle(Theme.Fitness.heart)
        }
        .fixedSize().accessibilityElement(children: .ignore).accessibilityLabel("Puls").accessibilityValue("\(pulse)")
    }
}

// MARK: Karte

/// Was gerade dran ist, daneben groß die Zeit.
struct KraftAktuell: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let picture: KraftBild

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(picture.name).lineLimit(1).font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                if let detail = picture.stand.detail(isShort: typeSize.isAccessibilitySize) {
                    Text(detail).lineLimit(1).font(.subheadline.weight(.medium).monospacedDigit()).foregroundStyle(Theme.Fitness.bright)
                        .accessibilityLabel(picture.stand.spokenDetail(isShort: typeSize.isAccessibilitySize) ?? detail)
                }
            }
            .minimumScaleFactor(0.65).frame(maxWidth: .infinity, alignment: .leading)
            if let clock = picture.shown.clock {
                KraftUhr(clock: clock).font(.figure(38)).foregroundStyle(picture.tint).minimumScaleFactor(0.5).multilineTextAlignment(.trailing)
                    // Ziffern haben keine Unterlängen, der Platz dafür zählte sonst zur Höhe.
                    .frame(width: 116, alignment: .trailing).padding(.vertical, -3)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Je Satz ein Strich, der begonnene halb hell. Bei sehr vielen Sätzen ein durchgehender Balken.
struct KraftStriche: View {
    let stand: KraftStand

    var body: some View {
        Group {
            if stand.totalSets <= 24 {
                HStack(spacing: 3) { ForEach(0..<stand.totalSets, id: \.self) { Capsule().fill(color($0)) } }
            } else {
                GeometryReader { area in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.Fitness.buttonRim)
                        Capsule().fill(Theme.Fitness.workSign).frame(width: area.size.width * CGFloat(stand.doneSets) / CGFloat(max(1, stand.totalSets)))
                    }
                }
            }
        }
        .frame(height: 5).accessibilityElement(children: .ignore).accessibilityLabel("\(stand.doneSets) von \(stand.totalSets) Sätzen erledigt")
    }
    private func color(_ index: Int) -> Color {
        if index < stand.doneSets { return Theme.Fitness.workSign }
        return index == stand.doneSets && stand.line?.isRunning == true ? Theme.Fitness.workSign.opacity(0.5) : Theme.Fitness.buttonRim
    }
}

/// Der eine große Knopf, in der laufenden Pause daneben −15 und +15. Bei gesperrtem iPhone verlangt iOS vorher das Entsperren.
struct KraftKnoepfe: View {
    @Environment(\.isLuminanceReduced) private var isDimmed
    let picture: KraftBild

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            if picture.isResting { shift("−15", .shorter, "15 Sekunden kürzer"); shift("+15", .longer, "15 Sekunden länger") }
            if picture.stand.needsAmount {
                Link(destination: picture.target) { face("Wiederholungen eintragen", nil) }
            } else if let button = picture.stand.button {
                Button(intent: KraftIntent(button, session: picture.id)) { face(title(button), symbol(button)) }
            }
        }
        .buttonStyle(.plain)
    }

    private func shift(_ text: String, _ button: KraftKnopf, _ spoken: String) -> some View {
        Button(intent: KraftIntent(button, session: picture.id)) {
            Text(text).lineLimit(1).minimumScaleFactor(0.6).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text)
                .frame(width: 62, height: 44).background(Theme.Fitness.open.opacity(isDimmed ? 0.5 : 1), in: .capsule).contentShape(.capsule)
        }
        .accessibilityLabel(spoken)
    }
    /// Gedimmt bleibt vom vollen Orange nur Rand und Schrift, eine große helle Fläche blendet und brennt ein.
    private func face(_ title: String, _ symbol: String?) -> some View {
        HStack(spacing: 7) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(title).lineLimit(1).minimumScaleFactor(0.6)
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(isDimmed ? Theme.Fitness.workSign : Theme.Fitness.onSign)
        .padding(.horizontal, Theme.Space.m).frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
        .background { if isDimmed { Capsule().strokeBorder(Theme.Fitness.workSign.opacity(0.6), lineWidth: 1) } else { Capsule().fill(Theme.Fitness.workSign) } }
        .contentShape(.capsule)
    }
    private func title(_ button: KraftKnopf) -> String { switch button { case .finish: "Fertig"; case .resume: "Weiter"; default: "Satz starten" } }
    private func symbol(_ button: KraftKnopf) -> String { if case .finish = button { "checkmark" } else { "play.fill" } }
}

/// Sperrbildschirm und Banner. Ab 160 Punkt Höhe schneidet iOS ab. Deshalb wächst die Schrift nur begrenzt, und je größer sie ist, desto weniger steht da:
/// erst fehlen die Striche, dann der Kopf. Übung, Zeit und Knöpfe bleiben immer.
struct KraftAktivitaetAnsicht: View {
    static let largest = DynamicTypeSize.accessibility2
    let picture: KraftBild

    var body: some View { Karte(picture: picture).dynamicTypeSize(...Self.largest) }

    /// Eine Ebene tiefer, damit sie die begrenzte Schriftgröße sieht.
    private struct Karte: View {
        @Environment(\.dynamicTypeSize) private var typeSize
        let picture: KraftBild

        var body: some View {
            VStack(alignment: .leading, spacing: typeSize > .xxLarge ? 4 : 6) {
                if !typeSize.isAccessibilitySize { head }
                KraftAktuell(picture: picture)
                if typeSize <= .large, picture.stand.totalSets > 0 { KraftStriche(stand: picture.stand) }
                KraftKnoepfe(picture: picture)
            }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, 11)
        }

        private var head: some View {
            HStack(spacing: 7) {
                KraftLogo(size: 16)
                Text(picture.title).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.Fitness.tintText).frame(maxWidth: .infinity, alignment: .leading)
                if let pulse = picture.shown.pulse { KraftPuls(pulse: pulse) }
                if let whole = picture.shown.whole { KraftDauer(clock: whole) }
            }
            .font(.footnote.weight(.semibold))
        }
    }
}

/// Dauer des ganzen Trainings, klein im Kopf.
struct KraftDauer: View {
    let clock: KraftStand.Clock
    var body: some View {
        KraftUhrKnapp(clock: clock).foregroundStyle(Theme.Fitness.bright)
            .accessibilityElement(children: .combine).accessibilityHint("Dauer des Trainings")
    }
}

// MARK: Dynamic Island

/// Oben links in der großen Insel, neben der Kamera.
struct KraftInselTitel: View {
    let picture: KraftBild
    var body: some View {
        HStack(spacing: 6) { KraftLogo(size: 15); Text(picture.title).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.Fitness.tintText) }
            .font(.footnote.weight(.semibold)).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// Oben rechts in der großen Insel.
struct KraftInselWerte: View {
    let picture: KraftBild
    var body: some View {
        HStack(spacing: 5) {
            if let pulse = picture.shown.pulse { KraftPuls(pulse: pulse) }
            if let whole = picture.shown.whole { KraftDauer(clock: whole) }
        }
        .font(.footnote.weight(.semibold)).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// Darunter dasselbe wie auf dem Sperrbildschirm, etwas enger: Von den 160 Punkt gehen die Reihe neben der Kamera (37) und der untere Rand ab.
struct KraftInselInhalt: View {
    /// Unterer Rand in der Insel und was damit für diesen Teil höchstens bleibt, mit 5 Punkt Luft zur Reihe darüber.
    static let bottom: CGFloat = 14, highest: CGFloat = 160 - 37 - 14 - 5
    let picture: KraftBild
    var body: some View { Inhalt(picture: picture).dynamicTypeSize(...DynamicTypeSize.xLarge) }

    private struct Inhalt: View {
        @Environment(\.dynamicTypeSize) private var typeSize
        let picture: KraftBild
        var body: some View {
            // Gibt iOS weniger Platz als gedacht, fehlen die Striche, bevor es den Knopf abschneidet.
            ViewThatFits(in: .vertical) {
                if typeSize <= .large, picture.stand.totalSets > 0 { content(hasSets: true) }
                content(hasSets: false)
            }
        }
        private func content(hasSets: Bool) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                KraftAktuell(picture: picture)
                if hasSets { KraftStriche(stand: picture.stand) }
                KraftKnoepfe(picture: picture)
            }
        }
    }
}

/// Links in der kleinen Insel: im Satz die Säulen mit seiner Nummer, in der Pause der ablaufende Ring.
struct KraftInselLinks: View {
    let picture: KraftBild
    var body: some View {
        Group {
            if picture.isResting { KraftPausenring(clock: picture.shown.clock).frame(width: 22, height: 22) } else if picture.shown.phase == .paused {
                Image(systemName: "pause.fill").foregroundStyle(Theme.Fitness.bright)
            } else if let line = picture.stand.line {
                HStack(spacing: 5) {
                    KraftSaeulen(isWorking: picture.shown.phase == .working)
                    Text("\(line.number)/\(line.count)").lineLimit(1).monospacedDigit().foregroundStyle(picture.shown.phase == .working ? Theme.Fitness.tintText : Theme.Fitness.bright)
                }
                .fixedSize()
            } else { KraftLogo(size: 20) }
        }
        .font(.subheadline.weight(.semibold)).dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore).accessibilityLabel([picture.name, picture.stand.spokenDetail()].compactMap(\.self).joined(separator: ", "))
    }
}

/// Rechts in der kleinen Insel die Zeit, um die es gerade geht.
struct KraftInselRechts: View {
    let picture: KraftBild
    var body: some View {
        Group {
            if let clock = picture.shown.clock ?? picture.shown.whole { KraftUhrKnapp(clock: clock) }
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(picture.tint).dynamicTypeSize(.large)
    }
}

/// Der kleine Kreis, wenn noch eine andere App in der Insel steht.
struct KraftInselMinimal: View {
    let picture: KraftBild
    var body: some View {
        ZStack {
            if picture.isResting {
                KraftPausenring(clock: picture.shown.clock)
                Image(systemName: "dumbbell.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.Fitness.restClock)
            } else {
                switch picture.shown.phase {
                case .working: KraftSaeulen(isWorking: true)
                case .paused: Image(systemName: "pause.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Fitness.bright)
                case .done: Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Fitness.doneText)
                case .empty, .ready, .resting: KraftLogo(size: 20)
                }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel([picture.name, picture.stand.spokenDetail()].compactMap(\.self).joined(separator: ", "))
    }
}
