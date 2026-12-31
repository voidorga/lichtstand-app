import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Satz im laufenden Training: Nummer, Gewicht, Wiederholungen oder Sekunden und der Knopf, erst Play, dann Haken.
struct KraftZeile: View {
    let control: KraftSteuerung
    /// `ready`: als Nächstes dran.
    enum Stand { case open, ready, running, done }
    @Binding var set: StrengthSet
    /// `title`: zum Vorlesen, „Satz 2“ oder „Aufwärmsatz 1“. `hasNoWeight`: Übung ohne Gerät, dort steht ohne Zusatzgewicht „ohne“. `showsWeight`: `false` bei Übungen, die nur Wiederholungen zählen.
    let title: String, mark: String, isTimed: Bool, hasNoWeight: Bool, showsWeight: Bool, stand: Stand
    let focus: FocusState<SatzFeld?>.Binding
    /// `choose` öffnet die Satzart.
    let press: () -> Void, choose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .callout) private var grown: CGFloat = 37

    var body: some View {
        // Neben Nummer und Knopf bliebe in sehr großer Schrift für „112,5 kg“ kein Platz.
        if typeSize >= .xxxLarge {
            VStack(spacing: Theme.Space.s) {
                HStack { kind; Spacer(minLength: 0); button }
                if showsWeight { weight }
                amount
            }
            .padding(.vertical, Theme.Space.xs)
        } else {
            HStack(spacing: 9) { kind; if showsWeight { weight }; amount; button }
        }
    }

    // MARK: Aussehen

    private var isDone: Bool { stand == .done }
    private var isCurrent: Bool { stand == .ready || stand == .running }
    /// Wächst mit der Schrift, aber nicht über eine sinnvolle Größe für Kreise hinaus.
    private var height: CGFloat { min(grown, 64) }
    private var rim: Color { isDone ? .clear : isCurrent ? Theme.Fitness.current : Theme.Fitness.open }
    private var rimWidth: CGFloat { isCurrent ? 1.5 : 1 }
    private var text: Color { isDone ? Theme.Fitness.doneText : Theme.text }

    /// Runde Fläche, deren Tippfläche nicht mehr Platz nimmt als der Kreis.
    private func circle(fill: Color, @ViewBuilder _ content: () -> some View) -> some View {
        content().frame(width: height, height: height).background(fill, in: .circle).overlay { Circle().strokeBorder(rim, lineWidth: rimWidth) }.tapArea(isWide: true)
    }
    private var slack: CGFloat { max(0, (44 - height) / 2) }

    private func box(_ field: SatzFeld, @ViewBuilder _ content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous), isFocused = focus.wrappedValue == field
        return HStack(spacing: Theme.Space.xs, content: content)
            .font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: height - 1)
            .background(isFocused ? Theme.Fitness.glass : isDone ? Theme.Fitness.done : .clear, in: shape)
            .overlay { shape.strokeBorder(isFocused ? Theme.text : rim, lineWidth: isFocused ? 2 : rimWidth) }
            // Die ganze Fläche öffnet das Feld, auch der Rand darüber und darunter.
            .tapArea(maxWidth: .infinity).onTapGesture { Haptic.tap.play(); focus.wrappedValue = field }.tint(Theme.Fitness.restSign)
    }
    private func unit(_ name: String) -> some View {
        Text(name).lineLimit(1).fixedSize().fontWeight(.medium).foregroundStyle(isDone ? Theme.Fitness.doneText : Theme.Fitness.unit).accessibilityHidden(true)
    }

    // MARK: Felder

    private var weight: some View {
        let field = SatzFeld(setID: set.id, part: .weight), isEmpty = hasNoWeight && set.weightKg == 0
        return box(field) {
            TrainingZahl(value: $set.weightKg, decimals: true, maximum: 999, label: "\(title), Gewicht in Kilogramm", empty: isEmpty ? "ohne" : "0", emptyColor: text, focus: focus, field: field).fixedSize()
            if !isEmpty { unit("kg") }
        }
    }

    private var amount: some View {
        let field = SatzFeld(setID: set.id, part: .amount)
        return box(field) {
            TrainingZahl(value: amountValue, decimals: false, maximum: isTimed ? 3600 : 999, label: "\(title), \(isTimed ? "Sekunden" : "Wiederholungen")", empty: "0", emptyColor: text, focus: focus, field: field).fixedSize()
            unit(isTimed ? "Sek." : "Wdh.")
        }
    }

    private var amountValue: Binding<Double> {
        Binding(get: { isTimed ? Double(set.seconds ?? 0) : Double(set.reps) },
                set: { new in if isTimed { set.seconds = Int(new) } else { set.reps = Int(new) } })
    }

    // MARK: Knöpfe

    private var kind: some View {
        Button(action: choose) {
            circle(fill: isDone ? Theme.Fitness.done : .clear) {
                Text(mark).lineLimit(1).minimumScaleFactor(0.5).font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(text)
            }
        }
        .buttonStyle(.tap)
        .accessibilityLabel(set.kind.countsAsWork ? "\(title), \(set.kind.trainingName)" : title).accessibilityHint("Satzart ändern oder Satz löschen")
        .padding(.horizontal, -slack)
    }

    private var button: some View {
        Button(action: press) {
            circle(fill: isDone ? Theme.Fitness.doneMark : .clear) {
                Image(systemName: stand == .running || isDone ? "checkmark" : "play.fill").font(.system(size: height * 0.42, weight: .semibold))
                    .foregroundStyle(isDone ? Theme.Fitness.doneSign : Theme.text)
            }
        }
        .buttonStyle(.tap(nil)).haptic(at: .set(set.id), of: control).accessibilityLabel(buttonName)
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

/// Unter einem laufenden Satz nach Zeit: wie viel schon gehalten ist.
struct KraftHalten: View {
    let control: KraftSteuerung, goal: Int
    var body: some View {
        VStack(spacing: Theme.Space.s) {
            KraftTakt(start: control.clockStart) { now in
                GeometryReader { place in
                    Capsule().fill(Theme.Fitness.workSign).frame(width: place.size.width * min(1, CGFloat(control.workingSeconds(at: now)) / CGFloat(max(1, goal))))
                }
                .frame(height: 6).background(Theme.Fitness.glass, in: .capsule)
            }
            .padding(.horizontal, 46).accessibilityHidden(true)
            Text.ganz("Zählt herunter und danach weiter, bis du abhakst.").font(.footnote).foregroundStyle(Theme.Fitness.mid)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity).padding(.top, Theme.Space.s).padding(.bottom, 10)
    }
}

/// Der Satz ist der beste, den es bei dieser Übung je gab. Gleich nach dem Haken springt das Schild auf.
struct KraftRekord: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let control: KraftSteuerung, setID: UUID
    @State private var scale: CGFloat = 1
    var body: some View {
        Label(ganz: "Neuer Rekord", systemImage: "trophy").labelStyle(ZeichenUeberText()).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Fitness.tintText)
            .padding(.horizontal, 10).padding(.vertical, Theme.Space.xs).background(Theme.Fitness.tintFill, in: .rect(cornerRadius: 10, style: .continuous))
            .scaleEffect(scale)
            .onAppear {
                guard control.takeFreshRecord(setID), !reducesMotion else { return }
                scale = 0.5
                withAnimation(.spring(duration: 0.5, bounce: 0.5)) { scale = 1 }
            }
    }
}

/// Die Pause zwischen zwei Sätzen, auch nach dem letzten. Vorher steht dort die geplante, danach in Grün die wirkliche.
struct KraftPause: View {
    enum Stand: Equatable { case planned, running, over, taken(TimeInterval) }
    let control: KraftSteuerung, set: StrengthSet, planned: Int, title: String, stand: Stand, isRecord: Bool
    /// Öffnet das Blatt für diese Pause.
    let change: () -> Void

    /// Der Abstand zu den Zeilen ist kleiner als die Tippfläche, sie ragt deshalb darüber hinaus. Die laufende Pause ist höher.
    private var overlap: CGFloat { isCounting ? 3 : 6 }
    /// Angehalten steht die Restzeit still und lässt sich nicht ändern.
    private var isCounting: Bool { stand == .running && !control.isPaused }

    var body: some View {
        HStack(spacing: isCounting ? Theme.Space.s : 0) {
            line
            if isCounting { step("−15", "15 Sekunden kürzer", by: -15) }
            capsule
            if isRecord { KraftRekord(control: control, setID: set.id).padding(.leading, Theme.Space.xs) }
            if isCounting { step("+15", "15 Sekunden länger", by: 15) }
            line
        }
        .padding(.vertical, -overlap)
    }

    private var line: some View { Theme.Fitness.line.frame(height: 1).frame(maxWidth: .infinity).accessibilityHidden(true) }

    private func step(_ text: String, _ name: String, by seconds: TimeInterval) -> some View {
        Button { control.extendRest(by: seconds) } label: {
            Text(text).lineLimit(1).fixedSize().font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text)
                .frame(minWidth: 50, minHeight: 32).background(Theme.Fitness.glass, in: .capsule).tapArea(isWide: true)
        }
        .buttonStyle(.tap).accessibilityLabel(name)
    }

    @ViewBuilder private var capsule: some View {
        switch stand {
        case .planned:
            Button(action: change) { label(planned == 0 ? "Aus" : TrainingText.running(planned)).tapArea(isWide: true) }
                .buttonStyle(.tap).accessibilityLabel("Pause nach \(title)").accessibilityValue(planned == 0 ? "Aus" : TrainingText.spokenTime(planned)).accessibilityHint("Pause ändern")
        case .running where control.isPaused:
            KraftTakt(start: control.clockStart) { now in still("noch \(TrainingText.running(left(at: now)))", TrainingText.spokenTime(left(at: now)), name: "Pause angehalten") }
        case .running:
            KraftTakt(start: control.clockStart) { now in
                Text(TrainingText.running(left(at: now))).lineLimit(1).fixedSize().font(.headline.monospacedDigit()).foregroundStyle(Theme.page)
                    .padding(.horizontal, 10).frame(minWidth: 74, minHeight: 34).background(Theme.Fitness.restFill, in: .rect(cornerRadius: 12, style: .continuous))
                    .tapArea(isWide: true).accessibilityElement(children: .ignore).accessibilityLabel("Pause läuft").accessibilityValue(TrainingText.spokenTime(left(at: now)))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        case .over: still(TrainingText.running(planned), "\(TrainingText.spokenTime(planned)), vorbei", name: "Pause nach \(title)")
        case .taken(let seconds):
            let whole = Int(seconds.rounded())
            still(TrainingText.running(whole), TrainingText.spokenTime(whole), name: "Pause nach \(title)", color: Theme.Fitness.doneText)
        }
    }

    private func left(at now: Date) -> Int { Int(control.session.restLeft(at: now).rounded(.up)) }

    /// Nur zum Ansehen.
    private func still(_ time: String, _ spoken: String, name: String, color: Color = Theme.Fitness.bright) -> some View {
        label(time, color: color).tapArea(isWide: true).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(spoken)
    }
    private func label(_ time: String, color: Color = Theme.Fitness.bright) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Text(time).lineLimit(1).fixedSize().font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 3).overlay { shape.strokeBorder(Theme.Fitness.open, lineWidth: 1) }
    }
}
