import LichtstandHealth
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Einstieg in fünf Schritten: Begrüßung, Profil, Apple Health, Ziele, Abschluss.
struct StartView: View {
    enum Step: Int, CaseIterable { case welcome, profile, health, goals, finish }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step
    @State private var profile = UserProfile()
    @State private var hasAsked = false
    @State private var isBusy = false
    @State private var problem: String?
    @State private var wantsWeather = false
    /// Verlauf aus Apple Health, nur für die Ziele.
    @State private var records: [DayKey: DayRecord] = [:]
    @State private var isLoadingRecords = false
    @State private var weight: Double?

    init(step: Step = .welcome) { _step = State(initialValue: step) }

    var body: some View {
        page
            .safeAreaBar(edge: .top, spacing: 0) { header }
            .untenFest { buttons.padding(.horizontal, Theme.Space.xl).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.l) }
            .background { backdrop }
    }

    /// Himmel zur Begrüßung und zum Abschluss, dazwischen ruhiges Graphit.
    @ViewBuilder private var backdrop: some View {
        switch step {
        case .welcome, .finish: SkyBackdrop(weather: nil, daytime: .at(Date()))
        case .profile: Color.clear.pageBackground(Theme.sleep, strength: 0.26)
        case .health: Color.clear.pageBackground(Theme.food, strength: 0.22)
        case .goals: Color.clear.pageBackground(Theme.nutrition, strength: 0.22)
        }
    }

    private var header: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule().fill(item.rawValue <= step.rawValue ? Theme.selected : Theme.text.opacity(0.25)).frame(width: item == step ? 30 : 18, height: 5)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Schritt \(step.rawValue + 1) von \(Step.allCases.count)")
            HStack {
                if let previous = Step(rawValue: step.rawValue - 1) {
                    Button { go(previous) } label: { Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(.circle) }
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
        case .profile: profilePage
        case .health: healthPage
        case .goals: goalsPage
        case .finish: finishPage
        }
    }

    // MARK: Seiten

    private var welcome: some View {
        StartSeite(title: "Willkommen bei Lichtstand", text: "Schlaf, Erholung und Belastung auf einen Blick, berechnet aus Apple Health.") {
            LightOrb(isMoving: true).frame(width: 136, height: 136).shadow(color: Theme.load.opacity(0.35), radius: 36, y: 14).frame(maxWidth: .infinity).padding(.vertical, Theme.Space.xs)
        } content: {
            StartPunkt(symbol: "flame.fill", color: Theme.load, title: "Belastung", text: "Wie viel du deinem Körper zumutest.")
            StartPunkt(symbol: "leaf.fill", color: Theme.recovery, title: "Erholung", text: "Wie bereit er heute ist.")
            StartPunkt(symbol: "moon.fill", color: Theme.sleep, title: "Schlaf", text: "Wie gut die Nacht zu deinem Bedarf passte.")
            StartPunkt(symbol: "lock.fill", color: Theme.accent, title: "Bleibt auf deinem iPhone", text: ServerZugang.shared.isConfigured
                ? "Alles wird hier berechnet. Nur wenn du den Assistenten mit Claude einschaltest, gehen die Werte für deine Frage über unseren Server." : "Alles wird hier berechnet, ohne Konto und ohne Lichtstand-Server.")
        }
    }

    private var profilePage: some View {
        StartSeite(title: "Ein paar Angaben", text: "Alles ist freiwillig und später änderbar.") {
            EmptyView()
        } content: {
            StartFeld { NameFeld(name: $profile.name, box: $0) }
            StartFeld(InfoButton("Geburtsdatum", "Für Pulszonen, Schlafbedarf und biologisches Alter. Ohne Datum gibt es kein biologisches Alter."), isTyped: false) { _ in
                GeburtsdatumFeld(date: $profile.birthDate)
            }
            StartFeld(InfoButton("Biologisches Geschlecht", "Vergleichswerte für Tiefschlaf und Ausdauer unterscheiden sich nach Geschlecht. Ohne Angabe gelten mittlere Werte."), isTyped: false) { _ in
                GeschlechtFeld(sex: $profile.sex)
            }
            StartFeld(InfoButton("Größe", "Für dein Kalorienziel.")) {
                ZahlFeld(title: "Größe", unit: "cm", range: 100...230, value: $profile.heightCm, box: $0)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var healthPage: some View {
        StartSeite(title: "Apple Health verbinden", text: HealthGateway.isAvailable
                   ? "Lichtstand liest deine Messwerte aus Apple Health und schreibt nur, was du hier einträgst."
                   : "Auf diesem Gerät gibt es kein Apple Health. Du kannst Lichtstand mit Beispieldaten ansehen.") {
            IconRing("heart.fill", color: Theme.food).frame(width: 132, height: 132).frame(maxWidth: .infinity)
        } content: {
            if HealthGateway.isAvailable {
                StartPunkt(symbol: "arrow.down", color: Theme.accent, title: "Lesen", text: "Schlaf, Puls, einzelne Herzschläge, Herzfrequenzvariabilität, Atmung, Trainings, Aktivität, Körperwerte, Blutdruck, Blutzucker, Wasser und Koffein.")
                StartPunkt(symbol: "arrow.up", color: Theme.water, title: "Schreiben", text: "Trainings, Wasser, Koffein, Ernährung und Gewicht aus deinen Einträgen.")
                Text.ganz("Erlaube am besten alles. Verweigerst du das Lesen einer Datenart, sagt iOS uns das nicht. Der Wert fehlt dann einfach.")
                    .font(.footnote).foregroundStyle(Theme.textSoft)
                if hasAsked { Label(ganz: "Anfrage abgeschlossen", systemImage: "checkmark.circle.fill").labelStyle(ZeichenUeberText()).foregroundStyle(Theme.good) }
            }
            if let problem { Label(ganz: problem, systemImage: "exclamationmark.triangle").labelStyle(ZeichenUeberText()).foregroundStyle(Theme.attention) }
        }
    }

    private var goalsPage: some View {
        StartSeite(title: "Deine Ziele", text: "Aus deinen Angaben berechnet.") {
            EmptyView()
        } content: {
            StartZiele(profile: $profile, typedWeight: $weight, records: records, isLoading: isLoadingRecords)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var finishPage: some View {
        StartSeite(title: "Alles bereit", text: "Schlaf und Belastung siehst du sofort, wenn Werte da sind. Erholung und Stress brauchen mindestens zwei Nächte mit der Apple Watch.") {
            VStack(spacing: Theme.Space.l) {
                HStack(alignment: .top, spacing: Theme.Space.m) {
                    ring(46, .load, "Belastung", target: 45...65)
                    ring(72, .recovery, "Erholung")
                    ring(81, .sleep, "Schlaf")
                }
                Text.ganz("Beispiel für deine Übersicht").font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .frame(maxWidth: .infinity).accessibilityHidden(true)
        } content: {
            StartPunkt(symbol: "applewatch", color: Theme.accent, title: "Nachts tragen", text: "Lade die Uhr am besten abends kurz auf, dann misst sie die ganze Nacht.")
            StartWetter(isOn: $wantsWeather)
        }
    }

    private func ring(_ value: Double, _ ramp: Ramp, _ name: String, target: ClosedRange<Double>? = nil) -> some View {
        VStack(spacing: Theme.Space.s) {
            ScoreRing(value: value, ramp: ramp, target: target).frame(maxWidth: 109)
            Text(name).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).lineLimit(1).minimumScaleFactor(0.7)
                // Sonst schrumpft nur der längste Name.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    // MARK: Knöpfe

    @ViewBuilder private var buttons: some View {
        VStack(spacing: Theme.Space.xs) {
            switch step {
            case .welcome: primary("Los geht’s") { go(.profile) }
            case .profile: primary("Weiter") { go(.health) }
            case .health:
                if HealthGateway.isAvailable && !hasAsked {
                    primary("Zugriff erlauben", action: askHealth)
                    secondary("Später") { go(.goals) }
                } else {
                    primary("Weiter") { go(.goals) }
                }
            case .goals: primary("Weiter") { go(.finish) }
            case .finish:
                if HealthGateway.isAvailable {
                    primary("Lichtstand öffnen") { finish(demo: false) }
                    secondary("Mit Beispieldaten ansehen") { finish(demo: true) }
                } else {
                    primary("Mit Beispieldaten ansehen") { finish(demo: true) }
                }
            }
        }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Text.ganz(title).opacity(isBusy ? 0 : 1)
                if isBusy { ProgressView().tint(Theme.onAccent) }
            }
        }
        .buttonStyle(.main).disabled(isBusy)
    }

    private func secondary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).frame(maxWidth: .infinity) }.buttonStyle(TextButtonStyle()).disabled(isBusy)
    }

    private func go(_ next: Step) {
        problem = nil
        if reduceMotion { step = next } else { withAnimation(.smooth(duration: 0.35)) { step = next } }
    }

    private func askHealth() {
        isBusy = true; problem = nil
        Task {
            defer { isBusy = false }
            do { try await model.health.requestAuthorization(); hasAsked = true; loadRecords(); go(.goals) } catch { problem = error.localizedDescription }
        }
    }

    /// Scheitert das Lesen, rechnen die Ziele mit den Angaben. Den Fehler zeigt danach die Übersicht.
    private func loadRecords() {
        isLoadingRecords = true
        Task {
            defer { isLoadingRecords = false }
            // Meist reichen die letzten Wochen. Nur wer lange nicht auf der Waage war, wartet auf den ganzen Verlauf.
            for days in [30, model.data.settings.historyDays] where GoalSuggestion(profile: profile, records: records).weight == nil {
                records = (try? await model.health.loadRecords(days: days, profile: profile, nightRound: model.health.nightRound)) ?? [:]
            }
        }
    }

    private func finish(demo: Bool) {
        isBusy = true
        Task {
            // Vor dem Umschalten auf Beispieldaten und vor dem langen Laden, sonst ginge das eigene Gewicht verloren.
            if let weight, GoalSuggestion(profile: profile, records: records).weight == nil { await model.enter(LocalValue(kind: .weight, amount: weight, date: Date())) }
            await model.finishOnboarding(profile: profile, demo: demo, weather: wantsWeather)
            isBusy = false
        }
    }
}

private struct StartSeite<Art: View, Content: View>: View {
    let title: String, text: String, art: Art, content: Content

    init(title: String, text: String, @ViewBuilder art: () -> Art, @ViewBuilder content: () -> Content) {
        self.title = title; self.text = text; self.art = art(); self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                art
                VStack(spacing: Theme.Space.s) {
                    Text.ganz(title).font(.system(.title, weight: .semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Text.ganz(text).font(.subheadline).foregroundStyle(Theme.textSoft)
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 10) { content }
            }
            .fixedSize(horizontal: false, vertical: true)
            // Unten so viel, wie der Übergang der festen Knöpfe hoch ist.
            .padding([.top, .horizontal], Theme.Space.l).padding(.bottom, Theme.Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize).unterLeisteAusblenden(isBelowPills: true)
    }
}

/// Eingabekarte, auf Wunsch mit „i“ daneben. In den Bedienungshilfe-Größen steht es darunter, sonst bliebe dem Feld zu wenig Breite.
private struct StartFeld<Field: View>: View {
    let info: InfoButton?, field: (FocusState<Bool>.Binding) -> Field
    /// Ein Feld zum Tippen: Dann öffnet es auch der Rand der Karte.
    let isTyped: Bool
    @FocusState private var isFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ info: InfoButton? = nil, isTyped: Bool = true, @ViewBuilder field: @escaping (FocusState<Bool>.Binding) -> Field) { self.info = info; self.isTyped = isTyped; self.field = field }

    var body: some View {
        if isTyped { card.tippKasten($isFocused) } else { card }
    }

    private var card: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        return layout {
            VStack(alignment: .leading, spacing: 0) { field($isFocused) }.frame(maxWidth: .infinity)
            // Die Tippfläche ragt in das Polster der Karte, das Zeichen steht dann bündig.
            if let info { info.padding(typeSize.isAccessibilitySize ? .leading : .trailing, -Theme.Space.m) }
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
        .glassCard(padding: 0)
    }
}

/// Wetter gleich beim Einstieg einschalten. Die Frage von iOS nach dem Standort kommt direkt beim Umlegen.
private struct StartWetter: View {
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Toggle(isOn: $isOn) {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: "cloud.sun.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.water)
                        .frame(width: 42, height: 42).background(Theme.water.opacity(0.16), in: .circle).accessibilityHidden(true)
                    Text.ganz("Wetter anzeigen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                }
            }
            .tint(Theme.accent)
            Text.ganz(WeatherService.privacy).font(.footnote).foregroundStyle(Theme.textSoft)
            if isOn, let problem = WeatherService.shared.problem { Text.ganz(problem).font(.footnote).foregroundStyle(Theme.attention) }
        }
        .glassCard(padding: 14, radius: 22)
        .onChange(of: isOn) { _, isOn in if isOn { Task { await WeatherService.shared.refresh() } } else { WeatherService.shared.stop() } }
    }
}

private struct StartPunkt: View {
    let symbol: String, color: Color, title: String, text: String

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(color)
                .frame(width: 42, height: 42).background(color.opacity(0.16), in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(text).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .glassCard(padding: 14, radius: 22).accessibilityElement(children: .combine)
    }
}
