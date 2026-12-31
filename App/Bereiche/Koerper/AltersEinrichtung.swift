import LichtstandKit
import LichtstandUI
import SwiftUI

/// Zwei kurze Fragen zu Rauchen und Alkohol, danach erscheint das biologische Alter. Kommt einmal von selbst und lässt sich später wieder öffnen.
/// Was das Journal schon weiß, fragt sie nicht noch einmal. Mit `weekly` ist nur die Enthüllung der neuen Woche zu sehen, mit `again` dieselbe noch einmal, ohne etwas zu vermerken.
struct AltersEinrichtung: View {
    enum Purpose: String, Identifiable {
        case first, edit, weekly, again
        var id: String { rawValue }
        /// Ohne Fragen davor. Die Rechnung ist schon fertig, bevor sich die Seite öffnet.
        var onlyReveals: Bool { self == .weekly || self == .again }
    }
    private enum Step: Hashable {
        case welcome, smoking, stopped, cigarettes, drinking, glasses, reveal
        /// Jahr und Mengen gehören zur Frage davor und werden mit ihr zusammen bestätigt.
        var question: Step? {
            switch self { case .smoking, .stopped, .cigarettes: .smoking; case .drinking, .glasses: .drinking; case .welcome, .reveal: nil }
        }
    }

    let purpose: Purpose
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var step: Step
    /// Was gefragt wird, steht beim Öffnen fest.
    @State private var questions: Set<Step> = []
    @State private var draft = AntwortEntwurf()
    /// Nur was mit „Weiter“ oder „Keine Angabe“ abgeschlossen ist. „X“ sichert keine halb beantwortete Frage.
    @State private var confirmed = Lifestyle()
    @State private var isReady: Bool
    /// Wie weit gezogen ist, 0 bis 1.
    @State private var pull = 0.0
    /// Zeit der Walzen, 0 bis 1.
    @State private var spin = 0.0
    /// Zeit des Konfettis, 0 bis 1.
    @State private var cheer = 0.0
    /// Die Animation läuft, Wischen und Tippen ändern nichts mehr.
    @State private var isRevealing = false
    @State private var isRevealed = false
    private var known: KnownHabits { KnownHabits(model.data.journal, today: model.day) }

    init(purpose: Purpose) {
        self.purpose = purpose
        _step = State(initialValue: purpose == .first ? .welcome : purpose == .edit ? .smoking : .reveal)
        _isReady = State(initialValue: purpose.onlyReveals)
    }

    /// Alle Seiten in ihrer Reihenfolge. Wer „Nie“ wählt, sieht keine weitere Seite zu dieser Frage.
    private var steps: [Step] {
        var all: [Step] = purpose == .first ? [.welcome] : []
        if questions.contains(.smoking) {
            all.append(.smoking)
            if draft.smokes == .former { all.append(.stopped) }
            if let habit = draft.smokes, habit != .never { all.append(.cigarettes) }
        }
        if questions.contains(.drinking) {
            all.append(.drinking)
            if draft.drinks == .current { all.append(.glasses) }
        }
        return purpose == .edit ? all : all + [.reveal]
    }
    private var following: Step? { steps.firstIndex(of: step).flatMap { steps.indices.contains($0 + 1) ? steps[$0 + 1] : nil } }
    private var previous: Step? { steps.firstIndex(of: step).flatMap { $0 > 0 ? steps[$0 - 1] : nil } }

    var body: some View {
        VStack(spacing: 0) {
            header
            page.id(step).transition(reduceMotion ? .opacity : AnyTransition(.blurReplace)).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .untenFest { buttons.padding(.horizontal, Theme.Space.xl).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.l) }
        .background { BioHimmel().ignoresSafeArea() }
        .overlay { Konfetti(time: cheer) }
        .task(id: cheer > 0) { if cheer > 0 { await tapAlong() } }
        .umbruchwache()
        .haptic(.success, trigger: isRevealed) { _, new in new }
        .onAppear(perform: prepare)
        // Beginnt inzwischen eine neue Woche, verriete die Wiederholung deren Zahl vor dem Aufdecken.
        .onChange(of: model.output.bioAge?.asOf) { if purpose == .again { dismiss() } }
    }

    private func prepare() {
        guard questions.isEmpty else { return }
        draft = AntwortEntwurf(model.data.profile.lifestyle)
        confirmed = model.data.profile.lifestyle ?? Lifestyle()
        guard !purpose.onlyReveals else { return }
        questions = purpose == .edit ? [.smoking, .drinking] : Set((known.asksSmoking ? [.smoking] : []) + (known.asksDrinking ? [.drinking] : []))
    }

    // MARK: Kopf

    private var header: some View {
        HStack {
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 38, height: 38).background(Theme.cardStrong, in: .circle).tapSquare()
            }
            .buttonStyle(.tap).accessibilityLabel(purpose == .first && step != .reveal ? "Überspringen" : "Schließen")
            Spacer()
            if step.question != nil { Button { skip() } label: { Text.ganz("Keine Angabe") }.buttonStyle(TextButtonStyle(alignment: .trailing)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true) }
        }
        .overlay { if step.question != nil, typeSize < .xxLarge { Fortschritt(share: share) } }
        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.s)
    }

    /// Anteil der Fragen, die schon dran waren. Jede Frage zählt mit all ihren möglichen Seiten, so springt der Balken beim Wählen nicht zurück.
    private var share: Double {
        guard let question = step.question else { return 0 }
        let asked = [Step.smoking, .drinking].filter(questions.contains), group = steps.filter { $0.question == question }
        guard let first = asked.firstIndex(of: question), let place = group.firstIndex(of: step) else { return 0 }
        return (Double(first) + Double(place + 1) / (question == .smoking ? 3 : 2)) / Double(asked.count)
    }

    // MARK: Seiten

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: welcome
        case .smoking: FrageRauchen(draft: $draft, hasJournal: known.cigarettes != nil)
        case .stopped: FrageRauchstopp(draft: $draft)
        case .cigarettes: FrageZigaretten(draft: $draft)
        case .drinking: FrageAlkohol(draft: $draft, hasJournal: known.drinks != nil)
        case .glasses: FrageGlaeser(draft: $draft)
        case .reveal: reveal
        }
    }

    private var welcome: some View {
        FrageSeite(title: "Dein biologisches Alter", text: !questions.isEmpty ? "Beantworte kurz, was deine Uhr nicht messen kann. Danach siehst du dein Ergebnis." : "Dein Journal weiß schon alles Nötige. Gleich siehst du dein Ergebnis.") {
            IconRing("hourglass", color: Theme.accent, parts: [.init(Theme.accent, 0.72)]).frame(width: 148, height: 148).padding(.vertical, Theme.Space.xl)
            Label(ganz: "Deine Antworten bleiben in der App. Lichtstand Intelligence und verbundene KIs bekommen sie nie.", systemImage: "lock.fill")
                .labelStyle(ZeichenUeberText()).font(.subheadline).foregroundStyle(Theme.textSoft).glassCard()
        }
    }

    @ViewBuilder private var reveal: some View {
        if isReady, let report = model.output.bioAge {
            AltersEnthuellung(pull: pull, spin: spin, report: report, trust: model.trust(in: report), isWeekly: purpose == .weekly)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 8).onChanged { drag in
                    if !isRevealing { pull = min(max(drag.translation.height / 220, 0), 0.9) }
                }.onEnded { _ in if isRevealing { return }; if pull > 0.35 { finishReveal() } else { withAnimation(.smooth) { pull = 0 } } })
        } else {
            VStack(spacing: Theme.Space.m) {
                Spacer()
                ProgressView().controlSize(.large).tint(Theme.accent)
                Text.ganz("Dein Alter wird berechnet").font(.title2.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                Spacer()
            }
            .padding(.horizontal, Theme.Space.xl)
            .task { await calculate() }
        }
    }

    // MARK: Knöpfe

    @ViewBuilder private var buttons: some View {
        switch step {
        case .welcome: Button(ganz: "Weiter") { next() }.buttonStyle(.main)
        case .smoking: questionButtons(isAnswered: draft.smokes != nil)
        case .drinking: questionButtons(isAnswered: draft.drinks != nil)
        case .stopped, .cigarettes, .glasses: questionButtons(isAnswered: true)
        case .reveal:
            if isRevealed { Button(ganz: "Fertig") { dismiss() }.buttonStyle(.main) }
            else if isReady, model.output.bioAge != nil { Button(ganz: "Alter zeigen") { finishReveal() }.buttonStyle(.main).disabled(isRevealing) }
        }
    }

    private func questionButtons(isAnswered: Bool) -> some View {
        HStack(spacing: Theme.Space.m) {
            if let previous {
                Button { go(to: previous) } label: {
                    Image(systemName: "arrow.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 50, height: 50).background(Theme.cardStrong, in: .circle).tapSquare()
                }
                .buttonStyle(.tap).accessibilityLabel("Zurück")
            }
            Button(ganz: following == nil ? "Sichern" : "Weiter") { next() }.buttonStyle(.main).disabled(!isAnswered)
        }
    }

    private func next() { leave(for: following) }

    /// Lässt die ganze Frage offen, auch von der Seite für Jahr oder Menge aus.
    private func skip() {
        guard let question = step.question, let last = steps.last(where: { $0.question == question }), let index = steps.firstIndex(of: last) else { return }
        let target = steps.indices.contains(index + 1) ? steps[index + 1] : nil
        if question == .smoking { draft.smokes = nil } else { draft.drinks = nil }
        leave(for: target)
    }

    /// Bestätigt die Antwort, sobald die letzte Seite ihrer Frage verlassen ist.
    private func leave(for target: Step?) {
        if let question = step.question, target?.question != question {
            if question == .smoking { confirmed.smoking = draft.answers.smoking } else { confirmed.drinking = draft.answers.drinking }
            if target?.question == nil { save() }
        }
        if let target { go(to: target) } else { dismiss() }
    }

    private func go(to target: Step) { withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .smooth(duration: 0.4)) { step = target } }

    private func close() {
        // Beim ersten Mal bleibt, was mit „Weiter“ bestätigt ist, und die App fragt nicht noch einmal. Beim Ändern gilt nur „Sichern“.
        if purpose == .first, model.data.profile.lifestyle?.isDone != true { save() }
        // Wer die Einrichtung überspringt, will das Alter gleich sehen. Eine neue Woche bleibt dagegen verdeckt.
        if purpose == .first { markSeen() }
        dismiss()
    }

    private func save() {
        confirmed.isDone = true
        model.update(\.profile) { $0.lifestyle = confirmed }
    }

    /// Wartet, bis die Antworten eingerechnet sind.
    private func calculate() async {
        // Ohne offene Frage ist noch nichts gesichert.
        if model.data.profile.lifestyle?.isDone != true { save() }
        guard (try? await model.settled()) != nil else { return }
        // Ohne Bericht gibt es nichts zu zeigen, die Seite dahinter sagt, was fehlt.
        if model.output.bioAge == nil { dismiss() } else { isReady = true }
    }

    private func finishReveal() {
        guard !isRevealing else { return }
        isRevealing = true
        // Schon beim Start vermerkt: Wer mittendrin geht, findet die Zahl danach offen vor.
        markSeen()
        if reduceMotion || isSpoken { spin = 1; announce() } else {
            // Gleichmäßig, langsamer wird es in `DigitReel`.
            withAnimation(.linear(duration: 3.4)) { spin = 1 } completion: { announce() }
        }
    }

    /// Nur bei einem guten Ergebnis. Sonst endet die Enthüllung ruhig, ohne Wertung.
    private func celebrate() {
        #if DEBUG
        if Pruefansicht.holdsConfetti { cheer = 0.3; return }
        #endif
        withAnimation(.linear(duration: Konfetti.duration)) { cheer = 1 }
    }

    /// Drei leichte Schläge nach dem festen Schluss, wie Teile, die aufspringen. Wer die Seite vorher schließt, spürt sie nicht mehr.
    private func tapAlong() async {
        for pause in [220, 110, 150] {
            guard (try? await Task.sleep(for: .milliseconds(pause))) != nil else { return }
            Haptic.tap.play()
        }
    }

    private func markSeen() {
        guard purpose != .again, let week = model.output.bioAge?.asOf else { return }
        model.update(\.profile, recompute: false) { $0.seenAgeWeek = week }
    }

    private func announce() {
        isRevealed = true
        guard let report = model.output.bioAge else { return }
        if report.isGoodNews, !reduceMotion, !isSpoken { celebrate() }
        AccessibilityNotification.Announcement("Dein biologisches Alter: \(Format.number(report.biological, digits: 1)). \(AltersText.sentence(report.gap)). \(report.weekGap.map(AltersText.week) ?? "")").post()
    }
}

/// Schmaler Balken oben in der Mitte.
private struct Fortschritt: View {
    let share: Double

    var body: some View {
        Capsule().fill(Theme.cardStrong).overlay(alignment: .leading) { GeometryReader { geo in Capsule().fill(Theme.accent).frame(width: geo.size.width * share) } }
            .frame(width: 80, height: 5).accessibilityHidden(true)
    }
}

// MARK: Enthüllung

/// Ziehen lüftet den Schleier, dann drehen sich die Ziffern und bleiben auf dem Ergebnis stehen. Der Bogen läuft mit, danach steht die Änderung zur Vorwoche da.
private struct AltersEnthuellung: View, Animatable {
    var pull: Double, spin: Double
    let report: BioAgeReport, trust: BioAgeTrust, isWeekly: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(pull, spin) }
        set { pull = newValue.first; spin = newValue.second }
    }

    private var isDone: Bool { spin >= 1 }
    /// So weit ist der Schleier weg. Den Rest nach dem Loslassen legt er gleich zu Beginn zurück.
    private var lift: Double {
        let start = 1 - min(spin * 6, 1)
        return pull + (1 - pull) * (1 - start * start)
    }

    var body: some View {
        // Derselbe Text wie überall sonst, damit die Walzen auf der angezeigten Zahl enden.
        let result = Format.number(report.biological, digits: 1), reel = DigitReel(result)
        let veil = CGFloat(1 - lift)
        ScrollView {
            VStack(spacing: Theme.Space.s) {
                Text.ganz(spin > 0 ? "Dein biologisches Alter" : isWeekly ? "Deine neue Woche ist da" : "Dein Ergebnis ist da").font(.title2.weight(.semibold)).foregroundStyle(Theme.text)
                Ziffernwalzen(reel: reel, time: spin)
                    .blur(radius: 18 * veil).opacity(0.35 + 0.65 * lift).scaleEffect(0.8 + 0.2 * CGFloat(lift)).offset(y: 40 * veil)
                    .padding(.top, 56)
                    .accessibilityElement(children: .ignore).accessibilityLabel(result).accessibilityHidden(!isDone)
                verdict.overlay(alignment: .top) {
                    Image(systemName: "chevron.compact.down").font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.textSoft).opacity(1 - lift).accessibilityHidden(true)
                }
                AltersBogen(chronological: report.chronological, biological: report.chronological + report.delta * reel.progress(at: spin), settles: report.biological)
                    .padding(.top, typeSize.isAccessibilitySize ? 0 : -Theme.Space.xl).accessibilityHidden(!isDone)
                Text.ganz(isDone ? "\(Format.percent(trust.value)) Vertrauen, \(trust.word). \(trust.hint(report))." : "Zieh nach unten oder tippe auf „Alter zeigen“.")
                    .font(.subheadline).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xl)
                    .opacity(isDone || spin == 0 ? 1 : 0)
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.xl)
        }
        .unterLeisteAusblenden(isBelowPills: true).scrollBounceBehavior(.basedOnSize).scrollDisabled(!isDone && !typeSize.isAccessibilitySize)
        .background(alignment: .top) { glow }
        .haptic(.slide, trigger: Int(pull * 10))
        .haptic(.slide, trigger: reel.tickCount(at: spin))
    }

    /// Steht von Anfang an im Aufbau, damit am Ende nichts springt. Zuerst erscheint das Ergebnis, kurz danach die Änderung.
    private var verdict: some View {
        VStack(spacing: 2) {
            Text.ganz(AltersText.sentence(report.gap)).font(.headline).foregroundStyle(AltersText.color(report.gap))
                .opacity(isDone ? 1 : 0).animation(reduceMotion ? nil : .smooth, value: isDone)
            if let change = report.weekGap {
                Text.ganz(AltersText.week(change)).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                    .opacity(isDone ? 1 : 0).offset(y: isDone || reduceMotion ? 0 : 8).animation(reduceMotion ? nil : .smooth.delay(0.6), value: isDone)
            }
        }
        .accessibilityHidden(!isDone)
    }

    /// Größer als die Seite, damit das Licht unter der Kopfzeile keine Kante bekommt. Seine Farbe verrät das Ergebnis erst am Schluss.
    private var glow: some View {
        ZStack {
            light(Theme.textSoft, 0.2).opacity(isDone ? 0 : lift)
            light(AltersText.color(report.gap), 0.42).opacity(isDone ? 1 : 0)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.8), value: isDone)
        .scaleEffect(0.5 + 0.5 * lift).offset(y: -100).allowsHitTesting(false).accessibilityHidden(true)
    }

    private func light(_ color: Color, _ strength: Double) -> some View {
        RadialGradient(colors: [color.opacity(strength), .clear], center: .center, startRadius: 0, endRadius: 300).frame(width: 600, height: 600)
    }
}

/// Jede Ziffer ist eine Walze: Die nächste kommt von oben, die alte geht nach unten hinaus.
private struct Ziffernwalzen: View {
    let reel: DigitReel, time: Double

    var body: some View {
        HStack(spacing: -2) {
            ForEach(Array(reel.signs.enumerated()), id: \.offset) { _, sign in
                switch sign {
                case .mark(let mark): Text(verbatim: mark)
                case .digit(let wheel): column(wheel)
                }
            }
        }
        .scaledFigure(84, relativeTo: .largeTitle).monospacedDigit().foregroundStyle(Theme.text).lineLimit(1)
        // Darüber passen drei Ziffern und das Komma nicht mehr nebeneinander.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private func column(_ wheel: DigitReel.Wheel) -> some View {
        let place = wheel.position(at: time), whole = Int(place), part = CGFloat(place - Double(whole))
        return Text(verbatim: "0").hidden().overlay {
            GeometryReader { geo in
                ZStack {
                    Text(verbatim: "\(whole % 10)").offset(y: part * geo.size.height)
                    Text(verbatim: "\((whole + 1) % 10)").offset(y: (part - 1) * geo.size.height)
                }
                .frame(width: geo.size.width, height: geo.size.height).blur(radius: 5 * wheel.speed(at: time))
            }
        }
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom).padding(.horizontal, -6) }
    }
}
