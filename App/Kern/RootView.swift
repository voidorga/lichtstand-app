import LichtstandKit
import LichtstandUI
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var isShowingNotice = false
    @State private var place = Place.section(.heute)
    @State private var target = Mitteilungsziel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Ziele der unteren Leiste: die vier Bereiche und das Plus.
    private enum Place: Hashable { case section(AppRouter.Section), add }

    var body: some View {
        content
            .tint(Theme.text)
            .preferredColorScheme(.dark)
            .ohneSilbentrennung()
            .livingGlass(usesGlass: model.data.settings.usesGlass, followsTilt: model.data.settings.lightFollowsTilt)
            .tippwache()
            #if DEBUG
            .overlay(alignment: .topLeading) { AnfragenZaehler() }
            .overlay(alignment: .topLeading) { MenueWegAnzeige() }
            .overlay(alignment: .topTrailing) { KalenderProbeZeile() }
            .overlay(alignment: .bottomLeading) { Startzeiten() }
            #endif
            .task { await model.start() }
            .onOpenURL { url in if let target = KraftZiel(url: url) { TrainingAblauf.shared.open(target) } }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    checkDay()
                    showNotice()
                    TrainingAblauf.shared.control?.retryActivity()
                    Gespraeche.shared.prune(model)
                    Task { await model.checkWecker() }
                    Task { await model.settleAccess() }
                    // Vielleicht wurde der Standort gerade in den iOS-Einstellungen erlaubt.
                    if model.data.settings.weatherEnabled { Task { await WeatherService.shared.refresh() } }
                }
                // Schon beim Verlassen, nicht erst im Hintergrund: Der Sperrbildschirm ist sofort zu sehen.
                if phase != .active { TrainingAblauf.shared.control?.sendWaitingDisplay() }
                if phase == .background, let control = TrainingAblauf.shared.control { Task { await ClaudeLeitung.finishing { await control.displayed() } } }
                // Noch offene Löschungen nachholen und vor dem Weglegen den letzten Stand übertragen.
                if phase == .active { Abgleich.shared.changed(); KalenderZugang.shared.changed() }
                // Die Zeit ist weitergegangen, und die Erlaubnis kann sich geändert haben.
                if phase == .active { Task { await CheckInMitteilungen.reschedule(model) } }
                if phase == .background { KalenderZugang.shared.syncNow() }
                if phase == .background { Task { await ClaudeLeitung.finishing { await Abgleich.shared.run() } } }
                guard phase == .active, let last = model.lastRefresh, Date().timeIntervalSince(last) > 300 else { return }
                Task { await model.refresh() }
            }
            .task(id: scenePhase == .active) { if scenePhase == .active { await Abgleich.shared.watch() } }
            // An der Wurzel, damit es auf jeder Seite gilt, auch im Gespräch und in Blättern.
            // Verglichen wird mit dem Tag im Modell, gleich beim Erscheinen und danach kurz nach Mitternacht.
            // Die Meldung von iOS richtet sich nach dessen eigener Uhr und Zeitzone, deshalb sieht die App zusätzlich selbst nach.
            .task { repeat { checkDay() } while (try? await Task.sleep(for: .seconds(DayKey.nextCheck(after: Date())))) != nil }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in checkDay() }
            .onChange(of: target.opensChanges, initial: true) { _, isOn in if isOn { target.opensChanges = false; router.show(.aenderungen) } }
            // Erst, wenn die eigenen Daten da sind: Vorher sähe es aus, als gäbe es den Check-in nicht.
            .onChange(of: Offen(target: target.checkIn, isReady: model.phase != .loading || model.awaitsFirstValues), initial: true) { _, open in
                guard open.isReady, let next = open.target else { return }
                target.checkIn = nil
                if model.data.settings.onboardingDone { router.open(next) }
            }
            .onChange(of: CheckInMitteilungen.stand(model), initial: true) { Task { await CheckInMitteilungen.reschedule(model) } }
            .onChange(of: Kartenlage(model, scenePhase), initial: true) { old, new in
                if old.isOn, !new.isOn { Kartenvorrat.shared.clear(keepsCount: true) }
                if new.isOn, new.isActive { Kartenvorrat.shared.refresh(model, isPulled: false) }
            }
            #if DEBUG
            .task(id: showsSamples) { if showsSamples { CheckInBeispiel.prepare(model) } }
            #endif
            .onChange(of: model.notice) { showNotice() }
            .onChange(of: model.finishedAnswer) { showNotice() }
    }

    #if DEBUG
    /// Mit `-laden-haelt` sind die Check-ins der Probe schon da, bevor Apple Health gelesen ist, wie nach einem echten Tipp auf die Mitteilung.
    private var showsSamples: Bool { model.phase == .ready || Pruefansicht.holdsLoading && model.awaitsFirstValues }
    #endif

    /// Eine angetippte Mitteilung und ob die App schon bereit ist.
    private struct Offen: Equatable { let target: CheckInNotice.Target?, isReady: Bool }
    /// Wann es sich lohnt, nach Karten zu fragen. Ob es erlaubt ist, entscheidet `Kartenvorrat`.
    private struct Kartenlage: Equatable {
        let isOn: Bool, isActive: Bool, values: Date?
        @MainActor init(_ model: AppModel, _ phase: ScenePhase) { isOn = Kartenvorrat.isOn(model) && model.phase != .loading; isActive = phase == .active; values = model.lastRefresh }
    }

    private func checkDay() { Task { await model.checkDay() } }

    /// Zeigt den wartenden Hinweis, danach einen inzwischen dazugekommenen.
    private func showNotice() {
        guard !isShowingNotice else { return }
        if let text = model.notice {
            isShowingNotice = HinweisFenster.show(text, title: model.noticeTitle, haptic: model.noticeHaptic) {
                isShowingNotice = false
                if model.notice == text { model.notice = nil }
                showNotice()
            }
        } else if let answer = model.finishedAnswer {
            isShowingNotice = HinweisFenster.show(answer.text, haptic: nil, open: { Gespraeche.shared.open(answer.id, model); router.ask() }) {
                isShowingNotice = false
                if model.finishedAnswer == answer { model.finishedAnswer = nil }
                showNotice()
            }
        }
    }

    /// Die App liegt unter dem Ladebildschirm, damit er weich über ihr verschwindet.
    private var content: some View {
        ZStack {
            if !isStarting { started }
            ZStack {
                if isStarting { Ladebildschirm().transition(.asymmetric(insertion: .identity, removal: reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 1.08)))) }
            }
            .animation(.smooth(duration: 0.4), value: isStarting)
            // Beim Ausblenden ist die Seite darunter schon zu sehen, ein Tipp darauf soll sie auch treffen.
            .allowsHitTesting(false)
        }
    }

    /// Bis die eigenen Daten gelesen sind, mit Beispieldaten bis alles gerechnet ist.
    private var isStarting: Bool {
        guard model.phase == .loading else { return false }
        #if DEBUG
        // Einzelne Seiten haben keinen Platzhalter um sich.
        if let screen = Pruefansicht.current, screen.section == nil { return true }
        #endif
        return !model.awaitsFirstValues
    }

    @ViewBuilder private var started: some View {
        #if DEBUG
        if let screen = Pruefansicht.current, screen.section == nil { screen.view(model) } else { main }
        #else
        main
        #endif
    }

    @ViewBuilder private var main: some View {
        if model.data.settings.onboardingDone { tabs } else { StartView() }
    }

    private var tabs: some View {
        @Bindable var router = router
        // Ein Tipp auf einen Bereich spielt und schließt das Menü, auch auf den offenen. Führt ein Knopf hierher, hat er selbst gespielt.
        let shown = Binding { place } set: { if $0 != .add { Haptic.select.play(); router.closeEntryMenu() }; place = $0 }
        return TabView(selection: shown) {
            Tab("Übersicht", image: "Haus", value: Place.section(.heute)) { Ladeseite(.overview) { HeuteView() }.eintragMenue(.heute) }
            Tab("Journal", systemImage: "text.book.closed.fill", value: Place.section(.tagebuch)) { Ladeseite(.journal) { TagebuchView() }.eintragMenue(.tagebuch) }
            Tab("Fitness", systemImage: "figure.run", value: Place.section(.training)) { Ladeseite(.fitness) { TrainingView() }.eintragMenue(.training) }
            Tab("Biologie", systemImage: "heart.fill", value: Place.section(.koerper)) { Ladeseite(.biology) { KoerperView() }.eintragMenue(.koerper) }
            // iOS stellt diese Rolle als eigenen runden Knopf neben die Leiste. Sie öffnet und schließt nur das Menü, siehe `PlusOhneWechsel`.
            Tab(router.barShowsClose ? "Schließen" : "Eintragen", systemImage: router.barShowsClose ? "xmark" : "plus", value: Place.add, role: .search) { Theme.page.ignoresSafeArea() }
        }
        .modifier(FrageUeberDerLeiste(isShown: !router.barShowsClose) { router.ask() })
        .modifier(OffenesTraining())
        // Ab iOS 27 läuft der Inhalt sonst fast ungedämpft hinter Frageleiste und Tab-Leiste durch.
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .onChange(of: place) { old, new in
            switch new {
            case .section(let section): router.section = section
            // Nur falls iOS einmal ohne Nachfrage wechselt. Auf iOS 27 schließt das Menü dann ohne Bewegung, deshalb meldet es der Test.
            case .add:
                #if DEBUG
                MenueWeg.shared.note("wechsel")
                #endif
                Haptic.tap.play(); place = old; router.toggleEntryMenu()
            }
        }
        .onChange(of: router.section, initial: true) { old, section in
            place = .section(section)
            if old != section { router.closeEntryMenu() }
        }
        .sheet(item: $router.sheet, onDismiss: { router.closed() }) { sheet in
            switch sheet {
            // Vor den ersten Werten stünde dort „0 ml“ und kein Gewicht, und man trüge doppelt ein.
            case .eintrag(let target):
                if target.sheet.showsHealth { Ladeseite(.entry) { SchnellEintragBlatt(target: target) } } else { SchnellEintragBlatt(target: target) }
            case .assistent: AssistentView()
            case .einstellungen: EinstellungenView()
            // Ohne die Trainings aus Apple Health sähen erledigte Einheiten offen aus.
            case .aenderungen: Ladeseite(.list) { AenderungenBlatt() }
            case .plan(let id):
                Ladeseite(.detail) { NavigationStack {
                    PlanDetailView(planID: id).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { Haptic.tap.play(); router.sheet = nil } } }
                } }
            case .routine(let routine): RoutineEditor(routine: routine)
            case .nacht(let day): NachtBlatt(day: day)
            case .score(let score): RisingPage { score.page }
            case .kraft(let control): KraftView(control: control)
            }
        }
        // Die Leiste gibt es erst nach Einrichtung und Laden der eigenen Daten. Beides gilt damit auch für die Frage nach der Nacht.
        .task(id: scenePhase == .active ? router.timesClear : nil) { if scenePhase == .active { await NachtFrage.askIfDue(model, router) } }
    }
}

/// Die Frageleiste macht dem Menü hinter dem Plus Platz. iOS 26.0 kann sie nicht ausblenden, dort beginnt das Menü darüber.
private struct FrageUeberDerLeiste: ViewModifier {
    let isShown: Bool, open: () -> Void
    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) { content.tabViewBottomAccessory(isEnabled: isShown) { UeberDerLeiste(ask: open) } } else { content.tabViewBottomAccessory { UeberDerLeiste(ask: open) } }
    }
}

/// iOS hat über den Bereichen nur einen Platz: Läuft ein Krafttraining, steht dort die kleine Leiste, und von der Frageleiste bleibt links die Kugel.
/// Das Glas zeichnet iOS, ohne Glas liegt eine feste Fläche unter allem, was dort steht.
private struct UeberDerLeiste: View {
    @ActiveGlass private var glass
    let ask: () -> Void
    var body: some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
            // Dunkler als andere feste Flächen: iOS hellt hier auf, mit `cardStrong` blieben 3,2 zu 1 Kontrast.
            .background { if !glass.isOn { Capsule().fill(Theme.raised).overlay { Capsule().strokeBorder(Theme.solidEdge, lineWidth: 1) } } }
    }
    @ViewBuilder private var content: some View {
        if let control = TrainingAblauf.shared.bar {
            HStack(spacing: Theme.Space.s) { FrageLeiste(isSmall: true, open: ask); KraftKlein(control: control) }
        } else { FrageLeiste(isSmall: false, open: ask) }
    }
}

/// Lässt die kleine Leiste dem offenen Training in den Daten folgen. Als eigener Baustein, damit nicht die ganze Wurzel bei jedem Haken neu zeichnet.
private struct OffenesTraining: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    func body(content: Content) -> some View {
        content.onChange(of: model.openSession?.id, initial: true) { TrainingAblauf.shared.follow(model, router) }
            // Lag noch etwas über der Trainingsseite, merkt sie selbst nicht, dass sie mit ihm verschwindet. Der Bildschirm bliebe sonst an.
            .onChange(of: router.sheet?.isTraining == true) { _, isOpen in if !isOpen { KraftView.setVisible(false) } }
    }
}

/// Leiste über den Bereichen: ein Tipp öffnet das Gespräch. `isSmall`: nur die Kugel, neben einem laufenden Training.
private struct FrageLeiste: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let isSmall: Bool, open: () -> Void
    var body: some View {
        TimelineView(.everyMinute) { _ in bar(hasDue: !Gespraeche.shared.shownCheckIns(model, isLarge: typeSize.isAccessibilitySize).isEmpty) }
    }
    private func bar(hasDue: Bool) -> some View {
        Button(action: open) {
            HStack(spacing: Theme.Space.m) {
                LightOrb().frame(width: isSmall ? 34 : 28, height: isSmall ? 34 : 28).ungelesen(model.data.talks.hasUnread || hasDue)
                if !isSmall {
                    Text("Frag Lichtstand etwas").font(.body).foregroundStyle(Theme.textSoft).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, isSmall ? 9 : 14).frame(maxWidth: isSmall ? nil : .infinity, maxHeight: .infinity).contentShape(.rect)
        }
        .buttonStyle(.tap).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityLabel("Frag Lichtstand etwas")
        .accessibilityValue([model.data.talks.hasUnread ? "Eine Antwort ist ungelesen" : nil, hasDue ? "Ein Check-in ist offen" : nil].compactMap { $0 }.joined(separator: ". "))
    }
}
