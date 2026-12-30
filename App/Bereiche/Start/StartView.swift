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
    /// Läuft, solange die Seite gerade erst erscheint.
    @State private var arrival: Task<Void, Never>?
    /// Apple Health ließ sich nicht fragen. „Weiter“ geht dann ohne.
    @State private var problem: String?
    @State private var hasAsked = false
    @State private var values = StartWerte()
    @State private var isLoading = false
    @State private var loading: Task<Void, Never>?
    @State private var takesOffer = false
    @State private var wantsWeather = false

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

    var body: some View {
        VStack(spacing: 0) {
            header
            page.id(step).transition(reducesMotion ? .opacity : AnyTransition(.blurReplace)).frame(maxWidth: .infinity, maxHeight: .infinity)
            // Neben dem Rollbereich statt darüber: So liegt nie Text unter den Knöpfen, und der Himmel bleibt ganz zu sehen.
            footer.padding(.horizontal, Theme.Space.xl).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.m)
        }
        .background { StartHimmel(step: step) }
        .umbruchwache()
    }

    private var header: some View {
        ZStack {
            StartFortschritt(step: step)
            HStack {
                if let previous = step.previous {
                    Button { go(previous) } label: { Image(systemName: "chevron.left").font(.body.weight(.semibold)).dynamicTypeSize(...DynamicTypeSize.xxLarge).frame(width: 44, height: 44).contentShape(.circle) }
                        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Zurück").disabled(isBusy)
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
        case .body: StartKoerper(height: $answers.heightCm, weight: $answers.weightKg)
        case .focus: StartSchwerpunkt(focus: $answers.focus)
        case .goals: StartZiele(answers: $answers)
        case .reminders: StartErinnerungen(answers: $answers)
        case .health: StartHealth(isAvailable: hasHealth, problem: problem)
        case .finish:
            StartEnde(name: answers.profile.firstName, values: values, isLoading: isLoading, offer: GoalOffer(answers, records: values.records), hasHealth: hasHealth,
                      takesOffer: $takesOffer, wantsWeather: $wantsWeather) { if typeSize.isAccessibilitySize { finishRest } }
        }
    }

    private var welcome: some View {
        StartSeite(title: "Dein Körper,\nklar gelesen", text: "Schlaf, Erholung und Belastung auf einen Blick.", isLarge: true) {
            LightOrb(isMoving: true).frame(width: 148, height: 148).shadow(color: Theme.load.opacity(0.35), radius: 36, y: 14)
        } content: { EmptyView() }
    }

    // MARK: Knöpfe

    /// Hauptknopf, darunter ein zweiter und Kleingedrucktes, wo es das gibt.
    private var footer: some View {
        VStack(spacing: Theme.Space.xs) {
            switch step {
            case .welcome: primary("Los geht’s") { go(.name) }
            case .health: primary("Weiter") { if hasHealth, problem == nil { askHealth() } else { go(.finish) } }
            case .finish: finishButtons
            case .name, .birthday, .sex, .body, .focus, .goals, .reminders:
                primary("Weiter") { answers.confirm(step); advance() }.disabled(lacksChoice)
                secondary("Überspringen") { answers.skip(step); advance() }
            }
        }
    }

    @ViewBuilder private var finishButtons: some View {
        if hasHealth {
            primary("Lichtstand öffnen") { finish(demo: false) }
        } else {
            primary("Mit Beispieldaten ansehen") { finish(demo: true) }
        }
        if !typeSize.isAccessibilitySize { finishRest }
    }

    /// In den Bedienungshilfe-Größen am Ende der Seite, sonst bliebe über den Knöpfen kaum Platz zum Lesen.
    @ViewBuilder private var finishRest: some View {
        if hasHealth { secondary("Mit Beispieldaten ansehen") { finish(demo: true) } }
        Text.ganz("Lichtstand ersetzt keinen ärztlichen Rat.").font(.caption).foregroundStyle(Theme.text.opacity(0.78)).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Auf Seiten mit Karten zählt „Weiter“ erst mit einer Wahl.
    private var lacksChoice: Bool { step == .sex && answers.sex == nil || step == .focus && answers.focus == nil }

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

    private func advance() { if let next = step.next { go(next) } }

    private func go(_ next: StartStep) {
        problem = nil; arrival?.cancel()
        // In Stücken statt auf einmal: Stockt die App beim Seitenwechsel, kommt der zweite Tipp später an, und jedes Stück wartet, bis sie wieder reagiert.
        arrival = Task {
            for _ in 0..<4 { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled { arrival = nil }
        }
        withAnimation(reducesMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.5)) { step = next }
    }

    /// Wer ablehnt, tut das im Dialog von iOS. Der verrät es nicht, danach geht es in jedem Fall weiter.
    private func askHealth() {
        isBusy = true
        Task {
            defer { isBusy = false }
            #if DEBUG
            if Pruefansicht.skipsHealthDialog { load(); go(.finish); return }
            #endif
            do { try await model.health.requestAuthorization(); hasAsked = true; load(); go(.finish) } catch { problem = error.localizedDescription }
        }
    }

    /// Scheitert das Lesen, bleiben die Ringe leer. Den Fehler zeigt danach die Übersicht.
    private func load() {
        loading?.cancel()
        isLoading = true; values = StartWerte(); takesOffer = false
        let profile = answers.profile, days = min(model.data.settings.historyDays, StartWerte.days)
        loading = Task {
            let found = (try? await model.health.loadRecords(days: days, profile: profile, nightRound: model.health.nightRound)) ?? [:]
            guard !Task.isCancelled else { return }
            #if DEBUG
            let read = Ladeprobe.completed(found)
            #else
            let read = found
            #endif
            let now = Date()
            let output = await Task.detached(priority: .userInitiated) { Engine.run(EngineInput(records: read, profile: profile), now: now) }.value
            guard !Task.isCancelled else { return }
            values = StartWerte(records: read, today: output.days[.today]); isLoading = false
        }
    }

    private func finish(demo: Bool) {
        isBusy = true
        // Die App liest gleich selbst alles, zweimal zugleich wäre nur langsamer.
        loading?.cancel()
        Task {
            // Vor dem Umschalten auf Beispieldaten und vor dem langen Laden, sonst ginge das eigene Gewicht verloren.
            var known: Sample?
            if hasAsked, answers.weight != nil { known = try? await model.health.latestWeight() }
            if let weight = answers.weightToEnter(known: known) { await model.enter(LocalValue(kind: .weight, amount: weight, date: Date())) }
            await model.finishOnboarding(answers, takesMeasuredGoal: takesOffer, demo: demo, weather: wantsWeather)
            isBusy = false
        }
    }
}
