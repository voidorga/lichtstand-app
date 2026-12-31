import LichtstandHealth
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Einrichtung: eine Frage je Seite, die Reihenfolge steht in `StartStep`. Was gilt, entscheidet `StartAnswers`.
struct StartView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var step: StartStep
    @State private var answers = StartAnswers()
    @State private var isBusy = false
    /// Im Feld der offenen Seite steht etwas Unmögliches.
    @State private var isWrong = false
    /// Läuft, solange die Seite gerade erst erscheint.
    @State private var arrival: Task<Void, Never>?
    /// Apple Health ließ sich nicht fragen. „Weiter“ geht dann ohne.
    @State private var problem: String?
    @State private var hasAsked = false
    @State private var values = StartWerte()
    /// Profil, mit dem `values.today` gerechnet ist.
    @State private var countedProfile: UserProfile?
    @State private var isLoading = false
    @State private var loading: Task<Void, Never>?
    @State private var run = Berechnung()
    @State private var wantsWeather = false
    @State private var flight = Ringflug.shared
    @State private var height: CGFloat = 874
    /// Oberkante der Knöpfe auf dem Bildschirm.
    @State private var buttons = CGFloat.infinity
    @State private var isKeyboardOpen = false

    init(step: StartStep = .welcome) { _step = State(initialValue: step) }

    private var reducesMotion: Bool {
        #if DEBUG
        if Pruefansicht.reducesMotion { return true }
        #endif
        return systemReducesMotion
    }

    private var hasHealth: Bool {
        #if DEBUG
        if case .unavailable? = Pruefansicht.loadProblem { return false }
        #endif
        return HealthGateway.isAvailable
    }

    /// In großer Schrift, auf kurzen Bildschirmen schon früher, stehen die Angaben untereinander statt um die Kugel.
    private var isList: Bool { typeSize.isAccessibilitySize || height < 740 && typeSize > .xLarge }
    /// Erst mit dem Flug. Vorher entsteht dahinter die Übersicht, und das Ausblenden bliebe mittendrin stehen.
    private var isLeaving: Bool { flight.phase == .flying }

    private var latest: GoalSuggestion { answers.suggestion(records: values.records ?? [:]) }
    /// Vom Halten bis zur Karte „Ziele“ gilt, womit das Rechnen begonnen hat. Danach zählt sichtbar, was inzwischen aus Apple Health kam.
    private var suggestion: GoalSuggestion { run.isOpen ? latest : run.suggestion ?? latest }
    private var steps: GoalSteps? { GoalSteps(suggestion.plan) }

    var body: some View {
        ZStack {
            StartHimmel(step: step).opacity(isLeaving ? 0 : 1).animation(.easeInOut(duration: 1.1).delay(0.3), value: flight.phase)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom }) { if !isKeyboardOpen { height = $0 } }
            if step == .calculate || step == .goals && run.phase == .done && run.isVisible, let steps {
                StartBerechnen(run: run, suggestion: suggestion, steps: steps, isCalm: reducesMotion, isList: isList,
                              buttons: buttons) { showGoals() }
            }
            VStack(spacing: 0) {
                header.opacity(run.coversHeader ? 0 : 1).animation(.easeInOut(duration: 0.3).delay(run.phase == .done ? 0.25 : 0), value: run.coversHeader).accessibilityHidden(run.coversHeader).abgang(isLeaving)
                page.id(step).transition(reducesMotion ? .opacity : AnyTransition(.blurReplace)).frame(maxWidth: .infinity, maxHeight: .infinity)
                // Neben dem Rollbereich statt darüber: So liegt nie Text unter den Knöpfen, und der Himmel bleibt ganz zu sehen.
                footer.padding(.horizontal, Theme.Space.xl).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.m)
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { buttons = $0 }.abgang(isLeaving)
            }
            // Solange die Übersicht entsteht, gälte ein Tipp auf „Wetter anzeigen“ nicht mehr.
            .allowsHitTesting((run.phase != .done || run.isOpen) && !isBusy)
        }
        // Weiß wäre die Uhrzeit auf der goldenen Seite kaum zu lesen.
        .statusBarHidden(run.coversHeader)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isKeyboardOpen = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isKeyboardOpen = false }
        .umbruchwache()
    }

    private var header: some View {
        ZStack {
            StartFortschritt(step: step)
            HStack {
                if let previous = step.previous(canCalculate: steps != nil) {
                    Button { go(previous) } label: { Image(systemName: "chevron.left").font(.body.weight(.semibold)).dynamicTypeSize(...DynamicTypeSize.xxLarge).frame(width: 44, height: 44).contentShape(.circle) }
                        .buttonStyle(.tap).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Zurück").disabled(isBusy)
                }
                Spacer()
            }
        }
        .frame(minHeight: 48).padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s)
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: welcome
        case .name: StartName(name: $answers.name)
        case .birthday: StartGeburtstag(birthday: $answers.birthday)
        case .sex: StartGeschlecht(sex: $answers.sex)
        case .body: StartKoerper(height: $answers.heightCm, weight: $answers.weightKg, isWrong: $isWrong)
        case .activity: StartAktivitaet(activity: $answers.activity)
        case .focus: StartSchwerpunkt(focus: $answers.focus)
        case .reminders: StartErinnerungen(answers: $answers)
        case .health: StartHealth(isAvailable: hasHealth, problem: problem)
        // Kugel und goldene Seite liegen hinter Kopf und Knöpfen, siehe `body`.
        case .calculate: Color.clear.allowsHitTesting(false).accessibilityHidden(true)
        case .goals: StartZiele(answers: $answers, isWrong: $isWrong, suggestion: suggestion, hasHealth: hasHealth, showsToday: isPlain || run.phase != .done || run.isOpen, run: run.phase == .done && !isPlain ? run : nil)
        case .finish:
            StartEnde(name: answers.profile.firstName, values: values, isLoading: isLoading, hasHealth: hasHealth, waitsForNight: waitsForNight, isLeaving: isLeaving, showsRings: !flight.showsCopies,
                      wantsWeather: $wantsWeather) { if typeSize.isAccessibilitySize { finishRest } }
        }
    }

    private var welcome: some View {
        StartSeite(title: "Dein Körper,\nklar gelesen", isLarge: true) {
            LightOrb(isMoving: true).frame(width: 148, height: 148).shadow(color: Theme.load.opacity(0.42), radius: 23, y: 10)
        } content: { EmptyView() }
    }

    private var waitsForNight: Bool {
        var settings = AppSettings()
        answers.apply(to: &settings)
        // Ohne Apple Health gibt es nie eine ausgewertete Nacht.
        return hasHealth && !isLoading && (settings.notifyMorning || settings.notifyBedtime) && !Reminders.knowsTimes(today: values.today)
    }

    // MARK: Knöpfe

    /// Hauptknopf, darunter ein zweiter und Kleingedrucktes, wo es das gibt.
    private var footer: some View {
        VStack(spacing: Theme.Space.xs) {
            switch step {
            case .welcome: StartKnoepfe(name: $answers.name) { once { go(.name) } }
            case .health: primary("Weiter") { if hasHealth, problem == nil { askHealth() } else { advance() } }
            case .calculate: calculateButton
            case .finish: finishButtons
            case .name, .birthday, .sex, .body, .activity, .focus, .goals, .reminders:
                primary("Weiter") { confirm() }.disabled(lacksChoice)
                if !isCrowded { secondary("Überspringen") { answers.skip(step); advance() } }
            }
        }
        // Auf der Seite „Ziele“ kommen die Knöpfe zuletzt, wenn sie aus dem Berechnen entsteht.
        .auftritt(showsFooter && run.phase == .done ? 0.65 : 0, isIn: showsFooter)
    }

    /// Wo über der Tastatur wenig Platz ist, macht „Überspringen“ beim Tippen Platz. Sonst läge „Gewicht“ auf dem kleinen iPhone oder in großer Schrift unter „Weiter“.
    private var isCrowded: Bool { isKeyboardOpen && (typeSize > .xLarge || height < 740) }

    private var showsFooter: Bool { isPlain || !run.coversHeader && (run.phase != .done || run.isHandedOver) }

    /// Halten muss niemand: Der Knopf startet dieselbe Rechnung. In großer Schrift ist er der einzige Weg.
    @ViewBuilder private var calculateButton: some View {
        Group {
            if isList { primary("Ziele berechnen") { run.begin(suggestion, isFree: true) { showGoals() } } } else {
                secondary("Ohne Halten berechnen") { run.begin(suggestion, isFree: true) { showGoals() } }
            }
        }
        .disabled(run.isFree || run.phase != .idle).opacity(run.phase == .idle || run.phase == .holding ? 1 : 0).animation(.easeInOut(duration: 0.3), value: run.phase)
    }

    @ViewBuilder private var finishButtons: some View {
        primary("Lichtstand öffnen") { finish() }
        if !typeSize.isAccessibilitySize { finishRest }
    }

    /// In den Bedienungshilfe-Größen am Ende der Seite, sonst bliebe über den Knöpfen kaum Platz zum Lesen.
    @ViewBuilder private var finishRest: some View {
        Text.ganz("Lichtstand ersetzt keinen ärztlichen Rat.").font(.caption).foregroundStyle(Theme.text.opacity(0.78)).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Auf Seiten mit Karten zählt „Weiter“ erst mit einer Wahl.
    private var lacksChoice: Bool {
        switch step { case .sex: answers.sex == nil; case .activity: answers.activity == nil; case .focus: answers.focus == nil; default: false }
    }

    /// Der zweite Tipp eines Doppeltipps träfe schon die nächste Seite und bestätigte dort etwa den Startwert des Rads.
    private func once(_ action: () -> Void) {
        if arrival == nil { action() }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button { once(action) } label: {
            ZStack {
                Text.ganz(title).opacity(isBusy ? 0 : 1)
                if isBusy { ProgressView().tint(Theme.onAccent) }
            }
        }
        .buttonStyle(.main).disabled(isBusy)
    }

    private func secondary(_ title: String, action: @escaping () -> Void) -> some View {
        Button { once(action) } label: { Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).frame(maxWidth: .infinity) }.buttonStyle(TextButtonStyle()).disabled(isBusy)
    }

    // MARK: Ablauf

    /// „Weiter“ mit Unmöglichem im Feld schließt nur die Tastatur. Darunter steht dann, was fehlt.
    private func confirm() {
        guard !isWrong else { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil); return }
        answers.confirm(step, records: values.records, hasHealth: hasHealth); advance()
    }

    private func advance() { if let next = step.next(canCalculate: steps != nil) { go(next) } }

    private func go(_ next: StartStep) {
        arrive()
        // Auch wer von den Zielen weitergeht und zurückkommt, soll die Zahl nicht noch einmal fliegen sehen.
        if next == .calculate || step == .calculate || step == .goals { run.reset() }
        if next == .finish { count() }
        withAnimation(reducesMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.5)) { step = next }
    }

    private func arrive() {
        problem = nil; isWrong = false; arrival?.cancel()
        // In Stücken statt auf einmal: Stockt die App beim Seitenwechsel, kommt der zweite Tipp später an, und jedes Stück wartet, bis sie wieder reagiert.
        arrival = Task {
            for _ in 0..<4 { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled { arrival = nil }
        }
    }

    /// Ohne wandernde Zahl: bei „Bewegung reduzieren“ und in großer Schrift.
    private var isPlain: Bool { reducesMotion || isList }

    /// Die goldene Seite gibt an die Ziele ab. Deren Teile kommen einzeln herein, deshalb wechselt die Seite selbst ohne Übergang.
    private func showGoals() {
        guard step == .calculate else { return }
        arrive()
        if isPlain { withAnimation(.easeInOut(duration: 0.4)) { step = .goals } } else { step = .goals }
    }

    /// Wer ablehnt, tut das im Dialog von iOS. Der verrät es nicht, danach geht es in jedem Fall weiter.
    private func askHealth() {
        isBusy = true
        Task {
            defer { isBusy = false }
            #if DEBUG
            if Pruefansicht.skipsHealthDialog { load(); await waitForValues(10); advance(); return }
            #endif
            do { try await model.health.requestAuthorization() } catch { problem = error.localizedDescription; return }
            hasAsked = true; load()
            // Die nächsten Seiten rechnen mit den Werten. Dauert das Lesen länger, geht es ohne sie weiter, und sie kommen nach.
            await waitForValues(10); advance()
        }
    }

    private func waitForValues(_ seconds: Double) async {
        let start = Date()
        while isLoading, Date().timeIntervalSince(start) < seconds { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// Scheitert das Lesen, bleiben die Ringe leer. Den Fehler zeigt danach die Übersicht.
    private func load() {
        loading?.cancel()
        isLoading = true; values = StartWerte(); countedProfile = nil
        let profile = answers.profile, days = min(model.data.settings.historyDays, StartWerte.days)
        loading = Task {
            let found: [DayKey: DayRecord]?
            do {
                #if DEBUG
                try await Pruefansicht.failOnce()
                #endif
                found = try await model.health.loadRecords(days: days, profile: profile, nightRound: model.health.nightRound)
            } catch { found = nil }
            #if DEBUG
            if Pruefansicht.holdsReading { await Halt.lesen.wait() }
            #endif
            guard !Task.isCancelled else { return }
            #if DEBUG
            values.records = found.map(Ladeprobe.completed)
            #else
            values.records = found
            #endif
            await evaluate()
        }
    }

    /// Die Ringe rechnen mit den Angaben, die am Ende gelten. Wer zurückgegangen ist und etwas geändert hat, sieht es hier.
    private func count() {
        var profile = answers.profile, counted = countedProfile
        profile.kcalGoal = nil; counted?.kcalGoal = nil; profile.weightGoalKg = nil; counted?.weightGoalKg = nil
        guard !isLoading, values.records != nil, profile != counted else { return }
        isLoading = true; loading = Task { await evaluate() }
    }

    private func evaluate() async {
        let profile = answers.profile, records = values.records ?? [:], now = Date()
        let output = await Task.detached(priority: .userInitiated) { Engine.run(EngineInput(records: records, profile: profile), now: now) }.value
        guard !Task.isCancelled else { return }
        values.take(output, source: hasHealth ? .connected : .unavailable); countedProfile = profile; isLoading = false
    }

    private func finish() {
        isBusy = true
        Task {
            await waitForValues(4)
            // Die App liest gleich selbst alles, zweimal zugleich wäre nur langsamer.
            loading?.cancel()
            // Vor dem langen Laden, sonst ginge das eigene Gewicht verloren.
            var known: Sample?, first = isLoading ? nil : values.records
            if hasAsked, answers.weight != nil { known = try? await model.health.latestWeight() }
            if let weight = answers.weightToEnter(known: known) {
                await model.enterFromStart(LocalValue(kind: .weight, amount: weight, date: Date()))
                first?[.today, default: DayRecord(day: .today)].weightKg = weight
            }
            flight.hold(values.rings(hasHealth ? .connected : .unavailable), target: values.today?.load?.target.range, flies: !reducesMotion && !typeSize.isAccessibilitySize)
            model.finishOnboarding(answers, weather: wantsWeather)
            // Ohne gelesene Werte steht in der Übersicht erst der Platzhalter. Darauf wartet niemand, ohne Apple Health ist er sofort weg.
            if first != nil || !hasHealth { await model.loadAfterOnboarding(first: first) } else { let model = model; Task { await model.loadAfterOnboarding(first: nil) } }
            await flight.land()
            isBusy = false
        }
    }
}
