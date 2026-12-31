import LichtstandKit
import LichtstandUI
import SwiftUI

// Bausteine der Trainingsseiten: Lichtschein, Kopf mit der Zeit, Knöpfe, Puls und Ring.

/// Schwarzer Grund, oben ein Schein in der Farbe des Zustands. Im Always-On-Zustand ganz schwarz.
struct UhrSchein: View {
    let tone: Color
    @IsDimmed private var isDimmed
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if !isDimmed {
                    EllipticalGradient(colors: [tone.opacity(0.19), .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                        .frame(width: geo.size.width * 1.87, height: geo.size.height)
                        .position(x: geo.size.width / 2, y: 0)
                }
            }
        }.ignoresSafeArea()
    }
}

extension EnvironmentValues {
    /// So hoch ist oben der Platz für die Uhrzeit, gemessen an der Wurzel (`WatchRootView`). 0, solange er nicht bekannt ist.
    @Entry var clockArea: CGFloat = 0
}

/// Links neben der Uhrzeit: die Zeit oder ein Wort zum Zustand, klein und in der Farbe des Zustands.
/// Selbst gezeichnet: Den `navigationTitle` setzt watchOS seit Version 10 unter die Uhrzeit oder groß über den Inhalt, und dort grau statt in unserer Farbe.
/// `Scripts/uhrkopf.py` misst in den Bildern, dass er auf der Höhe der Uhrzeit steht.
struct UhrKopf: View {
    enum Content: Equatable { case word(String, Color), whole, rest }
    let content: Content
    /// Alle Uhren der Seite springen mit dem Beginn des Trainings im selben Takt.
    var training: StrengthSession?
    @IsDimmed private var isDimmed
    @Environment(\.clockArea) private var clockArea

    var body: some View {
        // Die ganze Fläche des Bildschirms, damit die Lage nicht von der Seite darunter abhängt.
        Color.clear
            .overlay(alignment: .topLeading) {
                // Im Always-On-Zustand steht nur da, was gerade läuft.
                if !isDimmed, clockArea > 0 {
                    TimelineView(.periodic(from: training?.start ?? .now, by: 1)) { context in title(at: context.date) }
                        // Mitte und Rand der Uhrzeit, gemessen auf 40 und 42 mm: 15,8 und 22,8 Punkt von oben, 11 und 15 vom Rand.
                        .frame(height: clockArea * 1.14).padding(.leading, clockArea * 0.385)
                }
            }
            .ignoresSafeArea().allowsHitTesting(false)
    }
    private func title(at now: Date) -> some View {
        let text: String, color: Color, name: String
        switch content {
        case .word(let word, let tone): text = word; color = tone; name = word
        case .whole: text = training.map { WatchText.running($0.wholeSeconds(since: $0.start, at: now)) } ?? ""; color = Theme.Fitness.tintText; name = "Dauer \(text)"
        case .rest: text = training.map { WatchText.running(Int($0.restLeft(at: now).rounded(.up))) } ?? ""; color = Theme.Fitness.restClock; name = "Pause \(text)"
        }
        // So groß wie die Uhrzeit daneben, die wächst auch nicht mit der Schriftgröße.
        return Text(verbatim: text).font(.system(size: 16, weight: .semibold).monospacedDigit()).foregroundStyle(color).lineLimit(1).fixedSize().accessibilityLabel(name)
    }
}

extension View {
    /// Für jede Trainingsseite, die nicht rollt: Sie beginnt gleich unter der Uhrzeit. watchOS ließe dort noch Platz für einen Titel, den es hier nicht gibt.
    func belowClock() -> some View { UhrFlaeche { self } }
}

private struct UhrFlaeche<Content: View>: View {
    let content: Content
    @Environment(\.clockArea) private var clockArea
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        GeometryReader { geo in
            let gap = clockArea > 0 ? min(max(geo.frame(in: .global).minY - clockArea, 0), 24) : 0
            content.frame(width: geo.size.width, height: geo.size.height + gap).offset(y: -gap)
        }
        #if DEBUG
        .modifier(Textwache())
        #endif
    }
}

/// Eine Seite des Trainings: Kopf, Grund und Inhalt.
struct UhrSeite<Content: View>: View {
    let head: UhrKopf.Content, tone: Color, training: StrengthSession?, content: Content
    init(head: UhrKopf.Content, tone: Color, training: StrengthSession? = nil, @ViewBuilder content: () -> Content) {
        self.head = head; self.tone = tone; self.training = training; self.content = content()
    }
    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { UhrSchein(tone: tone) }
        }
        .overlay { UhrKopf(content: head, training: training) }
    }
}

/// Name einer Übung oder Einheit: eine Zeile, wenn nötig in kleinerer Schrift, sonst zwei. So bleiben auch lange Namen lesbar.
struct UhrName: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            text(.headline).lineLimit(1)
            text(.subheadline).lineLimit(1)
            text(.footnote).lineLimit(2).minimumScaleFactor(0.7)
        }.fixedSize(horizontal: false, vertical: true)
    }
    private func text(_ style: Font.TextStyle) -> Text { Text.ganz(name).font(.system(style, weight: .semibold)).foregroundStyle(Theme.text) }
}

/// Knöpfe der Trainingsseiten: eine Kapsel über die ganze Breite. Auf kleinen Uhren wird sie flacher statt der Text darüber kleiner.
struct UhrKnopfStil: ButtonStyle {
    /// `main`: der nächste Schritt. `take`: Übernehmen. `quit`: Beenden und Verwerfen.
    enum Role { case main, take, plain, quit }
    let role: Role
    @Environment(\.isEnabled) private var isEnabled

    private var ground: Color {
        switch role { case .main: Theme.strength; case .take: Theme.Uhr.plain; case .plain: Theme.Uhr.field; case .quit: Theme.Uhr.quit }
    }
    private var ink: Color { switch role { case .main: Theme.onAccent; case .take, .plain: Theme.text; case .quit: Theme.Fitness.finishText } }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(ink)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 36, maxHeight: role == .main ? 48 : 44)
            .background(ground, in: .capsule)
            .contentShape(.capsule)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct UhrKnopf: View {
    let title: String, symbol: String?, role: UhrKnopfStil.Role, action: () -> Void
    init(_ title: String, symbol: String? = nil, role: UhrKnopfStil.Role = .main, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.role = role; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let symbol { Image(systemName: symbol).font(.system(.footnote, weight: .bold)).accessibilityHidden(true) }
                Text.ganz(title)
            }
        }
        .buttonStyle(UhrKnopfStil(role: role))
        .staysVisible(title, atLargeType: false)
    }
}

/// Der Puls, solange er gerade gemessen ist. Sonst steht hier nichts.
struct UhrPuls: View {
    @Environment(TrainingRunner.self) private var runner
    var body: some View {
        TimelineView(.periodic(from: runner.started ?? .now, by: 1)) { context in
            if let bpm = runner.pulse(at: context.date) {
                HStack(spacing: 4) {
                    Text(verbatim: "\(bpm)").font(.system(.footnote, weight: .semibold).monospacedDigit()).foregroundStyle(Theme.text)
                    Image(systemName: "heart.fill").font(.system(size: 10)).foregroundStyle(Theme.Fitness.heart)
                }
                .fixedSize()
                .accessibilityElement(children: .ignore).accessibilityLabel("Puls").accessibilityValue("\(bpm) Schläge pro Minute")
            }
        }
    }
}

/// Eine Zahl, die jede Sekunde springt. Angehalten steht sie von selbst: Der Ablauf zählt die Unterbrechung nicht mit.
struct UhrZeit: View {
    let training: StrengthSession, size: CGFloat, color: Color, name: String
    var weight = Font.Weight.semibold
    let seconds: (Date) -> Int
    var body: some View {
        TimelineView(.periodic(from: training.start, by: 1)) { context in
            Text(verbatim: WatchText.running(seconds(context.date)))
                .font(.system(size: size, weight: weight).monospacedDigit()).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityLabel(name).accessibilityValue(WatchText.running(seconds(context.date)))
        }
    }
}

/// Ring um eine Zahl. Er schrumpft auf kleinen Uhren mit, und die Zahl richtet sich nach seinem Durchmesser.
struct UhrRing<Label: View>: View {
    let fraction: Double, color: Color, label: (CGFloat) -> Label
    init(fraction: Double, color: Color, @ViewBuilder label: @escaping (_ diameter: CGFloat) -> Label) { self.fraction = fraction; self.color = color; self.label = label }
    var body: some View {
        GeometryReader { geo in
            let diameter = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().stroke(Theme.Uhr.track, lineWidth: 6).padding(3)
                Circle().trim(from: 0, to: min(max(fraction, 0), 1)).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).padding(3)
                label(diameter)
            }
            .frame(width: diameter, height: diameter).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 60, maxWidth: 92, minHeight: 60, maxHeight: 92).aspectRatio(1, contentMode: .fit)
    }
}
