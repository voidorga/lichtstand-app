import LichtstandKit
import LichtstandUI
import SwiftUI

// Bausteine der Trainingsseiten: Lichtschein, Kopf mit der Zeit, Knöpfe, Puls und Ring.

/// Schwarzer Grund, oben ein Schein in der Farbe des Zustands. Im Always-On-Zustand ganz schwarz.
struct UhrSchein: View {
    let tone: Color
    @Environment(\.isLuminanceReduced) private var isDimmed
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

/// Links neben der Uhrzeit: die Zeit oder ein Wort zum Zustand. Dort zeichnet watchOS den Titel.
struct UhrKopf: View {
    enum Content: Equatable { case word(String, Color), whole, rest }
    let content: Content
    /// Alle Uhren der Seite springen mit dem Beginn des Trainings im selben Takt.
    var training: StrengthSession?
    @Environment(\.isLuminanceReduced) private var isDimmed

    var body: some View {
        TimelineView(.periodic(from: training?.start ?? .now, by: 1)) { context in
            Color.clear.navigationTitle(title(at: context.date))
        }
    }
    private func title(at now: Date) -> Text {
        let text: String, color: Color
        switch content {
        case .word(let word, let tone): text = word; color = tone
        case .whole: text = training.map { WatchText.running($0.wholeSeconds(since: $0.start, at: now)) } ?? ""; color = Theme.Fitness.tintText
        case .rest: text = training.map { WatchText.running(Int($0.restLeft(at: now).rounded(.up))) } ?? ""; color = Theme.Fitness.restClock
        }
        // Im Always-On-Zustand steht nur da, was gerade läuft.
        return Text(verbatim: isDimmed ? "" : text).foregroundStyle(color)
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
            ZStack {
                UhrKopf(content: head, training: training)
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { UhrSchein(tone: tone) }
        }
    }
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

/// Ring um eine Zahl. Er schrumpft auf kleinen Uhren mit.
struct UhrRing<Label: View>: View {
    let fraction: Double, color: Color, label: Label
    init(fraction: Double, color: Color, @ViewBuilder label: () -> Label) { self.fraction = fraction; self.color = color; self.label = label() }
    var body: some View {
        ZStack {
            Circle().stroke(Theme.Uhr.track, lineWidth: 6)
            Circle().trim(from: 0, to: min(max(fraction, 0), 1)).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
            label.padding(10)
        }
        .padding(3).aspectRatio(1, contentMode: .fit).frame(maxWidth: 92, maxHeight: 92)
    }
}
