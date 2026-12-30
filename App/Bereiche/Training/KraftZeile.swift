import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Satz im laufenden Training: Nummer, Gewicht, Wiederholungen oder Sekunden und der Knopf, erst Play, dann Haken.
struct KraftZeile: View {
    /// `ready`: als Nächstes dran.
    enum Stand { case open, ready, running, done }
    @Binding var set: StrengthSet
    /// `title`: zum Vorlesen, „Satz 2“ oder „Aufwärmsatz 1“.
    let title: String, mark: String, showsWeight: Bool, stand: Stand
    let focus: FocusState<SatzFeld?>.Binding
    let press: () -> Void, remove: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .callout) private var grown: CGFloat = 37

    /// Wiederholungen oder Sekunden. Das sagt der Satz selbst, an der Tastatur lässt er sich umstellen.
    private var isTimed: Bool { self.set.isTimed }

    var body: some View {
        // Neben Nummer und Knopf bliebe in sehr großer Schrift für „112,5 kg“ kein Platz.
        if typeSize >= .xxxLarge {
            VStack(spacing: Theme.Space.s) {
                HStack { kindMenu; Spacer(minLength: 0); button }
                if showsWeight { weight }
                amount
            }
            .padding(.vertical, Theme.Space.xs)
        } else {
            HStack(spacing: Theme.Space.s) { kindMenu; if showsWeight { weight }; amount; button }
        }
    }

    // MARK: Aussehen

    private var isDone: Bool { stand == .done }
    /// Wächst mit der Schrift, aber nicht über eine sinnvolle Größe für Kreise hinaus.
    private var height: CGFloat { min(grown, 64) }
    private var rim: Color { stand == .ready || stand == .running ? Theme.Fitness.current : Theme.Fitness.rim }
    private var text: Color { isDone ? Theme.Fitness.doneText : Theme.text }
    /// Auf Grün deckender, sonst wäre die Einheit dort kaum zu lesen.
    private var unitOpacity: Double { isDone ? 0.82 : 0.6 }

    /// Runde Fläche, deren Tippfläche nicht mehr Platz nimmt als der Kreis.
    private func circle(fill: Color, rim: Color, @ViewBuilder _ content: () -> some View) -> some View {
        content().frame(width: height, height: height).background(fill, in: .circle).overlay { Circle().strokeBorder(rim, lineWidth: 1) }.tapArea(isWide: true)
    }
    private var slack: CGFloat { max(0, (44 - height) / 2) }

    private func box(_ field: SatzFeld, @ViewBuilder _ content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous), isFocused = focus.wrappedValue == field
        return HStack(spacing: Theme.Space.xs, content: content)
            .font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(isDone ? Theme.Fitness.done : .clear, in: shape)
            .overlay { shape.strokeBorder(isFocused ? Theme.text : isDone ? .clear : rim, lineWidth: isFocused ? 1.5 : 1) }
            // Die ganze Fläche öffnet das Feld, auch der Rand darüber und darunter.
            .tapArea(maxWidth: .infinity).onTapGesture { focus.wrappedValue = field }
    }
    private func unit(_ name: String) -> some View { Text(name).lineLimit(1).fixedSize().opacity(unitOpacity).accessibilityHidden(true) }

    // MARK: Felder

    private var weight: some View {
        let field = SatzFeld(setID: set.id, part: .weight)
        return box(field) {
            TrainingZahl(value: $set.weightKg, decimals: true, maximum: 999, label: "\(title), Gewicht in Kilogramm", empty: "—", focus: focus, field: field).fixedSize()
            if set.weightKg > 0 { unit("kg") }
        }
    }

    private var amount: some View {
        let field = SatzFeld(setID: set.id, part: .amount)
        return box(field) {
            TrainingZahl(value: amountValue, decimals: false, maximum: isTimed ? 3600 : 999, label: "\(title), \(isTimed ? "Sekunden" : "Wiederholungen")", empty: "0", focus: focus, field: field).fixedSize()
            unit(isTimed ? "Sek." : "Wdh.")
        }
    }

    private var amountValue: Binding<Double> {
        Binding(get: { isTimed ? Double(set.seconds ?? 0) : Double(set.reps) },
                set: { new in if isTimed { set.seconds = Int(new) } else { set.reps = Int(new) } })
    }

    // MARK: Knöpfe

    private var kindMenu: some View {
        Menu {
            Picker("Satzart", selection: $set.kind) { ForEach(SetKind.offered, id: \.self) { kind in Text(kind.trainingName).tag(kind) } }
            Button("Satz löschen", systemImage: "trash", role: .destructive, action: remove)
        } label: {
            circle(fill: isDone ? Theme.Fitness.done : .clear, rim: isDone ? .clear : rim) {
                Text(mark).lineLimit(1).minimumScaleFactor(0.5).font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(text)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.kind.countsAsWork ? "\(title), \(set.kind.trainingName)" : title).accessibilityHint("Satzart ändern oder Satz löschen")
        .padding(.horizontal, -slack)
    }

    private var button: some View {
        Button(action: press) {
            circle(fill: isDone ? Theme.Fitness.doneMark : .clear, rim: isDone ? .clear : rim) {
                Image(systemName: stand == .running || isDone ? "checkmark" : "play.fill").font(.system(size: height * 0.42, weight: .semibold))
                    .foregroundStyle(isDone ? Theme.onAccent : Theme.text)
            }
        }
        .buttonStyle(.plain).accessibilityLabel(buttonName)
        .padding(.horizontal, -slack)
    }
    private var buttonName: String {
        switch stand {
        case .open, .ready: "\(title) starten"
        case .running: "\(title) abhaken"
        case .done: "\(title) wieder öffnen"
        }
    }
}

/// Die Pause zwischen zwei Sätzen, auch nach dem letzten. Vorher steht dort die geplante, danach in Grün die wirkliche.
struct KraftPause: View {
    enum Stand: Equatable { case planned, running, over, taken(TimeInterval) }
    let control: KraftSteuerung, set: StrengthSet, planned: Int, title: String, stand: Stand

    /// Der Abstand zu den Zeilen ist kleiner als die Tippfläche, sie ragt deshalb darüber hinaus.
    static let overlap: CGFloat = 6

    var body: some View {
        HStack(spacing: 0) {
            line(from: .leading)
            if stand == .running { step("−15", "15 Sekunden kürzer", by: -15) }
            capsule
            if stand == .running { step("+15", "15 Sekunden länger", by: 15) }
            line(from: .trailing)
        }
        .padding(.vertical, -Self.overlap)
    }

    /// Läuft nach außen aus.
    private func line(from edge: UnitPoint) -> some View {
        LinearGradient(colors: [Theme.Fitness.line.opacity(0), Theme.Fitness.line], startPoint: edge, endPoint: edge == .leading ? .trailing : .leading)
            .frame(height: 1).frame(maxWidth: .infinity).accessibilityHidden(true)
    }

    private func step(_ text: String, _ name: String, by seconds: TimeInterval) -> some View {
        Button { control.extendRest(by: seconds) } label: {
            Text(text).lineLimit(1).fixedSize().font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.s).tapArea(isWide: true)
        }
        .buttonStyle(.tap).accessibilityLabel(name)
    }

    @ViewBuilder private var capsule: some View {
        switch stand {
        case .planned: menu { label(planned == 0 ? "Aus" : TrainingText.running(planned)) }.accessibilityLabel("Pause nach \(title)").accessibilityValue(planned == 0 ? "Aus" : TrainingText.spokenTime(planned))
        case .running:
            // Der Takt umschließt nur Text und Wert, sonst schlösse sich ein offenes Menü jede Sekunde.
            menu {
                KraftTakt(start: control.clockStart) { now in label(TrainingText.running(left(at: now)), fill: Theme.Fitness.restFill, text: Theme.onAccent, rim: .clear) }
            }
            .accessibilityLabel("Pause läuft").accessibilityHint("Pause ändern oder überspringen")
        case .over: label(TrainingText.running(planned)).tapArea(isWide: true).accessibilityElement(children: .ignore).accessibilityLabel("Pause nach \(title)").accessibilityValue("\(TrainingText.spokenTime(planned)), vorbei")
        case .taken(let seconds):
            label(TrainingText.running(Int(seconds.rounded())), text: Theme.Fitness.doneText).tapArea(isWide: true)
                .accessibilityElement(children: .ignore).accessibilityLabel("Pause nach \(title)").accessibilityValue(TrainingText.spokenTime(Int(seconds.rounded())))
        }
    }

    private func left(at now: Date) -> Int { Int(control.session.restLeft(at: now).rounded(.up)) }

    private func menu(@ViewBuilder _ label: () -> some View) -> some View {
        Menu {
            if stand == .running { Button("Pause überspringen", systemImage: "forward.end.fill") { control.stopRest() } }
            Picker("Pause nach diesem Satz", selection: Binding(get: { planned }, set: { control.changeRest(after: set.id, to: $0) })) {
                ForEach(TrainingText.restChoices(with: planned), id: \.self) { seconds in Text(TrainingText.rest(seconds)).tag(seconds) }
            }
        } label: { label().tapArea(isWide: true) }
        .buttonStyle(.plain)
    }

    private func label(_ time: String, fill: Color = .clear, text: Color = Theme.text, rim: Color = Theme.Fitness.rim) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Text(time).lineLimit(1).fixedSize().font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(text)
            .padding(.horizontal, 9).padding(.vertical, 2.5).background(fill, in: shape).overlay { shape.strokeBorder(rim, lineWidth: 1) }
    }
}
