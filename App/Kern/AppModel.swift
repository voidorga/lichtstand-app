import Foundation
import LichtstandAktionen
import LichtstandHealth
import LichtstandKit
import LichtstandUI
import Observation
import UIKit

/// Zentraler Zustand der iPhone-App. Oberflächen lesen hier und rufen die Methoden auf; sie speichern nie selbst.
@MainActor @Observable
final class AppModel {
    enum Phase: Equatable { case loading, ready, failed(String) }

    private(set) var phase: Phase = .loading
    /// Die eigenen Daten sind da, die ersten Werte aus Apple Health noch nicht: Die App ist schon zu sehen, `RootView` zeigt statt der Seiten Platzhalter.
    /// Mit den Beispieldaten der Bedientests immer `false`, dort bleibt bis zum Ende der Ladebildschirm.
    private(set) var awaitsFirstValues = false
    private(set) var isRefreshing = false
    /// Pläne, deren Sichern auf die Trainings aus Apple Health wartet (`savePlan`). Ihre Seite sagt es, siehe `isWaiting`.
    var waitingPlans: [TrainingPlan] = []
    private(set) var lastRefresh: Date?
    /// Apple Health wurde noch nie um Zugriff gebeten. Eigene Einträge funktionieren trotzdem.
    private(set) var needsHealthAccess = false
    /// Das Laden scheiterte, weil dieses Gerät kein Apple Health hat oder es sperrt. Ein neuer Versuch ändert daran nichts.
    private(set) var lacksHealth = false
    /// Woher die drei Ringe ihre Werte bekommen können.
    var healthSource: HealthSource {
        #if DEBUG
        if Pruefansicht.ringCase?.lacksHealth == true { return .unavailable }
        #endif
        return lacksHealth || !HealthGateway.isAvailable ? .unavailable : needsHealthAccess ? .notConnected : .connected
    }
    var hasFailed: Bool { if case .failed = phase { true } else { false } }
    /// Letzter Fehler beim Speichern oder Schreiben nach Apple Health; die Oberfläche zeigt ihn als Hinweis.
    var notice: String? { didSet { noticeTitle = nil; noticeButton = nil; noticeHaptic = nil } }
    /// Überschrift über genau diesem `notice`, sonst „Hinweis“. Nur `tell` setzt sie, jeder weitere Hinweis beginnt ohne.
    private(set) var noticeTitle: String?
    /// Aufschrift des Knopfs darunter, sonst „Verstanden“.
    private(set) var noticeButton: String?
    /// Spielt, sobald der Hinweis erscheint. `nil`, wo die Stelle davor schon selbst etwas spielt.
    private(set) var noticeHaptic: Haptic?
    func tell(_ text: String, title: String, button: String? = nil, haptic: Haptic? = nil) { notice = text; noticeTitle = title; noticeButton = button; noticeHaptic = haptic }
    /// Eine Antwort des Assistenten ist da, und niemand hat sie gesehen. Eigener Hinweis mit einem Knopf dorthin.
    var finishedAnswer: FinishedAnswer?

    /// Die eigenen Daten. Nur Bedientests und Bilder zeigen stattdessen Beispieldaten (`UserData.isDemo`), gespeichert werden immer nur die eigenen.
    private(set) var userData = UserData()
    var data: UserCollections { userData.shown }
    /// Ob Beispieldaten zu sehen sind: nur in Bedientests und Bildern, eingeschaltet in `start()`. In der ausgelieferten App immer `false`.
    var showsSamples: Bool {
        #if DEBUG
        return userData.isDemo
        #else
        return false
        #endif
    }
    private(set) var records: [DayKey: DayRecord] = [:]
    private(set) var output = EngineOutput()
    private var days = ShownDays(today: AppModel.startDay)
    var selectedDay: DayKey { get { days.selected } set { days.selected = newValue } }
    /// Der laufende Tag, beobachtet: `DayKey.today` allein zeichnet um Mitternacht nichts neu.
    var day: DayKey { days.today }
    let cycle = ZyklusStand()
    @ObservationIgnored private(set) lazy var actions = ActionRunner(host: self)
    @ObservationIgnored private(set) lazy var body = BodyBook(store: health, host: self)

    @ObservationIgnored let health: HealthGateway
    @ObservationIgnored private let store: LocalStore
    /// Berichte, Widgets und Uhr. Einträge melden sich nur an, wer frische Werte braucht, wartet mit `settled()`.
    @ObservationIgnored private lazy var recalculation = Recalculation<Calculation, Calculation>(
        read: { [weak self] in self?.calculation }, calculate: { input in await Task.detached(priority: .userInitiated) { await input.run() }.value },
        take: { [weak self] in self?.show($0) })
    /// Messwerte aus Apple Health, ohne die eigenen Einträge.
    /// Beobachtet, damit Tagessummen einen Eintrag sofort zeigen.
    var cache = RecordCache()
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private(set) var isErasing = false
    /// Wechselt beim Löschen von allem. Was davor begann und länger dauert, gehört danach nirgends mehr hin.
    @ObservationIgnored private(set) var dataGeneration = 0
    @ObservationIgnored private var planReading = PlanReading.none
    @ObservationIgnored private var isServerConnected = false
    @ObservationIgnored private var isSettlingAccess = false
    /// Nummer der letzten Speicherung, damit eine ältere keine neuere überholt.
    @ObservationIgnored private var saveNumber = 0
    @ObservationIgnored private var observer: Task<Void, Never>?
    @ObservationIgnored private var refreshAgain = false
    @ObservationIgnored private var hasAskedForNewTypes = false
    /// Verweigerte Schreibrechte einmal je App-Start melden, nicht bei jedem Glas Wasser.
    /// Worüber schon ein Hinweis kam. Körperwerte melden sich je Art, sonst bliebe nach einem abgelehnten Getränk auch der Blutdruck stumm.
    @ObservationIgnored private var toldAboutDenial: Set<String> = []
    /// In die Beispieldaten eingetragene Getränke, damit Bedientests sie zurücknehmen können.
    @ObservationIgnored private var demoDrinks: [LocalValue] = []
    /// Zuletzt gezeigte Seite, damit „Warum ist der Wert so?“ im Gespräch zur Seite passt.
    @ObservationIgnored var lastPage: ShownPage?

    init(health: HealthGateway = HealthGateway(), store: LocalStore = LocalStore()) { self.health = health; self.store = store; Startmessung.begin() }

    private static var startDay: DayKey {
        #if DEBUG
        if Pruefansicht.startsYesterday { return DayKey.today.adding(-1) }
        #endif
        return .today
    }

    /// Um Mitternacht oder beim ersten Öffnen am neuen Tag. Lädt neu, wenn schon etwas geladen ist oder gerade lädt.
    func checkDay() async {
        guard days.move(to: .today), phase != .loading || isRefreshing else { return }
        await refresh()
        if data.settings.weatherEnabled { await WeatherService.shared.refresh() }
    }

    // MARK: Lesen

    var today: DayReport? { output.days[.today] }
    /// Uhrzeit, zu der die gezeigten Werte gehören.
    var clock: Date {
        #if DEBUG
        if let fixed = Pruefansicht.fixedClock { return fixed }
        // Die Beispieldaten reichen immer bis zum Abend.
        if showsSamples { return DemoData.clock() }
        #endif
        return Date()
    }
    var selected: DayReport? { output.days[selectedDay] }
    func report(_ day: DayKey) -> DayReport? { output.days[day] }
    func record(_ day: DayKey) -> DayRecord? { records[day] }
    /// Der Tag mit allem bis eben Eingetragenen. `record` und die Berichte folgen erst nach dem Rechnen, bis dahin trüge man sonst doppelt ein.
    func entered(_ day: DayKey) -> DayRecord? { cache.day(day, with: data.localValues, body: data.bodyResults) }
    /// Tage aufsteigend, die Daten haben; höchstens `count` bis heute.
    func recentDays(_ count: Int) -> [DayReport] { (0..<count).reversed().compactMap { output.days[DayKey.today.adding(-$0)] } }
    /// Höchster gehaltener Puls je Training, die gemerkten und die aus den geladenen Trainings.
    var pulsePeaks: [PulsePeak] { data.pulsePeaks.merged(with: output.pulsePeaks) }
    var allWorkouts: [Workout] { records.values.flatMap(\.workouts).sorted { $0.start > $1.start } }
    var exercises: [Exercise] { ExerciseLibrary.all + data.customExercises }
    func exercise(_ id: String) -> Exercise? { ExerciseLibrary.find(id) ?? data.customExercises.first { $0.id == id } }
    func entry(_ tagID: String, on day: DayKey) -> JournalEntry? { data.journal.first { $0.day == day && $0.tagID == tagID } }
    func meals(on day: DayKey) -> [MealEntry] { data.meals.filter { DayKey($0.date) == day }.sorted { $0.date < $1.date } }
    var activePlan: TrainingPlan? { data.plans.first { $0.status == .active } }

    // MARK: Laden

    /// Beliebig oft aufrufbar: Im Hintergrund geweckt und später geöffnet startet die App im selben Prozess zweimal.
    func start() async {
        guard !isStarting else { return }
        // Auch ein Lauf im Hintergrund räumt auf.
        guard !isLoaded else { Gespraeche.shared.prune(self); await refresh(); return }
        isStarting = true; defer { isStarting = false }
        Mitteilungsdienst.finishErasing()
        #if DEBUG
        _ = Zuruf.listens; _ = Zuruf.reportsTouches
        if Pruefansicht.isFresh { saveNumber += 1; try? await store.erase(number: saveNumber) }
        if Pruefansicht.breaksPlans { await store.breakPlans() }
        if Pruefansicht.hadDemoMode { await store.addOldDemoMode() }
        if Pruefansicht.holdsLoading { await Halt.laden.wait() }
        #endif
        // Der Wecker richtet sich nur nach einer Sammlung, die wirklich gelesen wurde.
        var isComplete = false, wasDamaged = false
        do { let (own, plans) = try await store.load(); userData = UserData(own: own); planReading = plans; isLoaded = true; isComplete = true }
        catch let problem as FileStore.LoadProblem {
            // Gesperrte Dateien liest der nächste Start noch einmal.
            userData = UserData(own: problem.collections); planReading = problem.plans; isLoaded = problem.locked.isEmpty; notice = problem.localizedDescription
            wasDamaged = !problem.damaged.isEmpty
        }
        catch { notice = "Gespeicherte Einträge konnten nicht gelesen werden: \(error.localizedDescription)" }
        Startmessung.mark(.ownData)
        // Vor allem anderen: Abgelaufenes ist nie zu sehen, auch nicht, wenn die App lange zu war.
        if userData.prune(at: Gespraeche.now), isLoaded { save() }
        #if DEBUG
        if Pruefansicht.losesDocumentEntry { try? Dokumentmappe.store.add(Data("%PDF".utf8), as: UUID()) }
        #endif
        let unlisted = isLoaded ? Dokumentmappe.store.unlisted(in: userData.own.documents) : []
        if !unlisted.isEmpty { userData.recover(unlisted); save() }
        let own = userData.own.wakeAlarm
        if let ownAlarm = Wecker.shared.follow(isComplete || !own.isUntouched ? own : nil), ownAlarm != own { userData.adopt(ownAlarm); if isLoaded { save() } }
        // Die beschädigte Datei liegt jetzt beiseite. Ohne Sichern hielte der nächste Start sie für nie angelegt und nähme die Vorgabe.
        if wasDamaged, isLoaded { save() }
        #if DEBUG
        if Pruefansicht.current != nil {
            if !Pruefansicht.usesOwnData { userData.useSamples() }
            userData.change(\.settings) { $0.onboardingDone = true; $0.weatherEnabled = Pruefansicht.hasWeather; $0.cycle.isOn = Pruefansicht.hasCycle }
            if let peaks = Pruefansicht.pulsePeaks { userData.change(\.pulsePeaks) { $0 = peaks } }
            // Was ein früherer Test im Assistenten eingestellt hat, bliebe sonst liegen.
            userData.change(\.settings) { $0.usesMemory = !Pruefansicht.hasNoMemory; $0.persona = .calm; $0.toneWish = "" }
            if Pruefansicht.hasWeather { await WeatherService.shared.refresh() }
        }
        #endif
        forgetValues()
        connectWatch()
        // Vor dem Server: Sonst hieße es in einem gespeicherten Gespräch kurz, der Assistent dürfe den Kalender nicht mehr lesen.
        KalenderZugang.shared.connect(self)
        await connectServer()
        await recoverActions()
        #if DEBUG
        if Pruefansicht.hasWaitingPlan { Ladeprobe.prepare(self) }
        #endif
        // Ab hier steht die App. Apple Health liest bis zu zwei Jahre, darauf wartet nur noch, was die Werte zeigt.
        awaitsFirstValues = showsPlaceholders
        if awaitsFirstValues { Startmessung.mark(.appShown) }
        await refresh()
        observeHealth()
    }

    /// Eigene Daten sind lesbar und eingerichtet: Bis Apple Health gelesen ist, zeigt die App Platzhalter statt des Ladebildschirms.
    private var showsPlaceholders: Bool { isLoaded && !showsSamples && data.settings.onboardingDone }

    /// Bringt Unterbrochenes zu Ende. Danach kennt jedes Gespräch, was aus seinen Vorschlägen gemerkt wurde.
    private func recoverActions() async {
        await actions.recover()
        var talks = data.talks
        if talks.catchUp(with: data.changes, memories: data.memories.lines) { update(\.talks, recompute: false) { $0 = talks } }
    }

    // MARK: Assistent

    /// Beispieldaten gehen nie an den Server. Der nachgestellte im Bedientest ist keiner.
    var isServerBlocked: Bool {
        #if DEBUG
        if NachgestellterServer.isOn { return false }
        #endif
        return showsSamples
    }

    /// Wer im Gespräch wirklich antwortet. Ohne Server ist Claude nie dabei.
    var coach: AppSettings.CoachProvider {
        data.settings.coach == .claude && (isServerBlocked || !ServerZugang.shared.isConfigured) ? .rules : data.settings.coach
    }

    private func connectServer() async {
        // Gesperrte Dateien heißt meist auch gesperrter Schlüsselbund. Dann entscheidet der nächste Start.
        guard isLoaded else { return }
        await ServerZugang.shared.connect { [weak self] in self?.isServerBlocked ?? true }
        Abgleich.shared.connect(self)
        #if DEBUG
        // Die Einstellung eines früheren Tests bleibt auf dem Simulator liegen.
        if NachgestellterServer.isOn { userData.change(\.settings) { $0.coach = NachgestellterServer.isSignedIn || NachgestellterServer.isMoved ? .claude : .rules } }
        else if Pruefansicht.current != nil { userData.change(\.settings) { $0.coach = .rules } }
        #endif
        isServerConnected = true
        await settleAccess()
        // Fragt iOS nach der Erlaubnis bei Apple. Darauf wartet der Start nicht.
        Task { await leaveIfRevoked() }
    }

    /// Nach dem Abmelden, dem Löschen des Kontos oder dem Ende der Zustimmung. Pläne aus Gesprächen bleiben.
    func answerWithoutClaude() {
        if data.settings.coach == .claude { update(\.settings, recompute: false) { $0.coach = .rules } }
        Gespraeche.shared.forgetAll(keepsPlan: true)
    }

    /// Hat jemand Lichtstand in den iPhone-Einstellungen von seinem Apple-Konto getrennt, meldet sich die App hier ab. Gelöscht wird dabei nichts.
    func leaveIfRevoked() async {
        guard isServerConnected else { return }
        // Wollte die App das Konto löschen und fehlte nur die Antwort, kann der Widerruf bei Apple daher kommen. Das ist kein Trennen durch die Person.
        if let engine = Abgleich.shared.engine {
            guard await engine.settleDeletion(), !engine.isDeletingAccount else { return }
        }
        guard let user = await ServerZugang.shared.appleUser(), await AppleAnmeldung.isRevoked(user) else { return }
        // Klappt es nicht, versucht es das nächste Öffnen wieder.
        guard (try? await ServerZugang.shared.signOut(only: user)) == true else { return }
        answerWithoutClaude()
        // Wer getrennt hat, weiß die App nicht sicher. Deshalb steht hier nur, was gilt.
        tell("Lichtstand ist nicht mehr mit deinem Apple-Konto verbunden. Deine Werte und Einträge sind noch da. Im Profil kannst du dich wieder anmelden.", title: "Abgemeldet", haptic: .warning)
    }

    /// Fehlt der Zugang zu Claude, antwortet Lichtstand selbst und sagt warum. Im Hintergrund wartet das: Dort sähe den Hinweis niemand.
    func settleAccess() async {
        guard isServerConnected, !isSettlingAccess, UIApplication.shared.applicationState != .background else { return }
        isSettlingAccess = true; defer { isSettlingAccess = false }
        let access = await ServerZugang.shared.knownAccess()
        let lost = LostAccess(isClaudeChosen: userData.own.settings.coach == .claude, hasServer: ServerZugang.shared.isConfigured, access: access, hasOldKey: ZugangsTresor.hasOldKey())
        if let note = lost.note(offersApple: ServerZugang.offersApple) {
            userData.change(\.settings) { $0.coach = .rules }
            notice = note
            // Endet die App vor dem Sichern, ist der alte Schlüssel noch da und das nächste Öffnen sagt dasselbe.
            do { try await saveNow() } catch { notice = "Sichern fehlgeschlagen: \(error.localizedDescription)"; return }
        }
        if lost.mayForgetOldKey { ZugangsTresor.removeOldKey() }
    }

    func observeHealth() {
        observer?.cancel()
        let includesCycle = data.settings.cycle.isOn
        observer = Task { [weak self, health] in
            for await _ in health.changes(includingCycle: includesCycle) { await self?.refresh() }
        }
    }

    /// Zeigt den Rechte-Dialog von iOS und lädt danach neu.
    func requestHealthAccess() async {
        do { try await health.requestAuthorization() } catch { notice = error.localizedDescription; return }
        await healthAnswered()
    }

    private func healthAnswered() async {
        toldAboutDenial = []
        await refresh()
        observeHealth()      // sofort beobachten statt erst beim nächsten Versuch
    }

    /// Nach einem Update: fragt nur nach den neuen Datenarten, die Seiten bleiben, wie sie sind. iOS zeigt den Dialog nach einer Antwort nie wieder.
    /// Höchstens einmal je Start und nicht im Hintergrund, dort käme kein Dialog.
    private func askForNewTypes() {
        #if DEBUG
        guard Pruefansicht.current == nil, !Pruefansicht.hasAskedForHealth else { return }
        #endif
        guard !hasAskedForNewTypes, UIApplication.shared.applicationState != .background else { return }
        hasAskedForNewTypes = true
        // Scheitert es, schweigt die App: Niemand hat hier etwas angetippt, und beim nächsten Start fragt sie wieder.
        Task { if (try? await health.requestAuthorization()) != nil { await healthAnswered() } }
    }

    private func connectWatch() { PhoneLink.shared.onEvent = { [weak self] event in self?.receive(event) } }

    /// Lädt neu. Kommt währenddessen eine weitere Anfrage, läuft danach genau ein weiterer Durchgang.
    func refresh() async {
        guard !isRefreshing else { refreshAgain = true; return }
        isRefreshing = true; defer { isRefreshing = false }
        repeat {
            refreshAgain = false
            if lacksValues { recalculation.beginReading() }
            await load()
        } while refreshAgain
        recalculation.endReading()
    }

    /// Eigene Daten, aber Trainings aus Apple Health kennt die App noch nicht.
    var lacksValues: Bool { !showsSamples && data.settings.onboardingDone && cache.lacksValues }

    private func load() async {
        var ticket = cache.ticket
        if showsSamples {
            #if DEBUG
            guard await loadSamples(ticket) else { return }
            #endif
        } else if data.settings.onboardingDone {
            let access = await health.access()
            guard cache.isCurrent(ticket) else { return }
            needsHealthAccess = access == .neverAsked
            #if DEBUG
            if Pruefansicht.hasAskedForHealth { needsHealthAccess = false }
            #endif
            if access == .newTypes { askForNewTypes() }
            await moveOldWeights()
            await handOverLocalValues()
            await body.handOver()
            await handOverCycle(reports: false)
            guard cache.isCurrent(ticket) else { return }
            ticket = cache.ticket
            let cycleValues = await loadCycle()
            let cycleTicket = ticket
            // Wurde inzwischen alles gelöscht, darf dieses Laden nichts mehr merken. Von hier bis zum Aufruf unten wartet nichts.
            guard cache.isCurrent(ticket) else { return }
            do {
                #if DEBUG
                if Pruefansicht.holdsLoading, awaitsFirstValues { await Halt.laden.wait() }
                if let problem = Pruefansicht.loadProblem { throw problem }
                try await Pruefansicht.failOnce()
                #endif
                // Ohne Zugriff kommt ein leeres Ergebnis: Dann zählen nur die eigenen Einträge.
                let read = try await health.loadRecords(days: data.settings.historyDays, profile: data.profile, nightRound: health.nightRound)
                #if DEBUG
                let loaded = Ladeprobe.completed(read)
                #else
                let loaded = read
                #endif
                Startmessung.mark(.healthRead)
                guard accept(loaded, hasAccess: !needsHealthAccess, for: ticket) else { return }
                takeCycle(cycleValues, for: cycleTicket)
                await recalculation.calculateNow()
            } catch {
                // Die eigenen Einträge sind trotzdem da. Ohne sie stünde „Heute noch nichts“, und man trüge alles doppelt ein.
                // Nicht nach der Phase fragen: Auch nach gescheitertem Löschen oder der Einrichtung sind die Berichte noch leer.
                if cache.loaded == nil {
                    var counted: ([LocalValue], [BodyResult])
                    repeat { counted = (data.localValues, data.bodyResults); await recalculation.calculateNow() } while counted != (data.localValues, data.bodyResults)      // kam beim Rechnen etwas dazu?
                }
                guard cache.isCurrent(ticket) else { return }
                if case HealthProblem.unavailable = error { lacksHealth = true } else { lacksHealth = false }
                takeCycle(cycleValues, for: cycleTicket); finishLoading(.failed(error.localizedDescription))
                return
            }
        }
        guard cache.isCurrent(ticket) else { return }
        lastRefresh = Date(); finishLoading(.ready)
        Reminders.reschedule(settings: data.settings, today: today)
    }

    #if DEBUG
    /// Beispieldaten für Bedientests und Bilder, statt Apple Health.
    private func loadSamples(_ ticket: RecordCache.Ticket) async -> Bool {
        needsHealthAccess = false
        if userData.needsSample(for: .today) {
            let day = DayKey.today
            let demo = await Task.detached(priority: .userInitiated) { DemoData.make() }.value
            guard accept(demo.input.records, hasAccess: true, for: ticket) else { return false }
            userData.show(sample: UserCollections(demo: demo), for: day)
            Pruefansicht.keepOnlyWatch(&userData); if Pruefansicht.ringCase != nil { userData.change(\.sessions) { $0 = [] }; userData.change(\.meals) { $0 = [] } }; Pruefansicht.coverAge(&userData)
        }
        await recalculation.calculateNow()
        return true
    }
    #endif

    /// Übernimmt ein Ladeergebnis. Kam währenddessen ein Eintrag dazu, bleibt die Anzeige, wie sie ist, und es wird neu geladen.
    private func accept(_ loaded: [DayKey: DayRecord], hasAccess: Bool, for ticket: RecordCache.Ticket) -> Bool {
        switch cache.take(loaded, hasAccess: hasAccess, for: ticket) {
        case .taken: return true
        case .outdated: refreshAgain = true; return false
        case .foreign: return false
        }
    }

    /// Beim Start und beim Löschen: verwirft alle Werte und alles, was gerade noch lädt oder rechnet.
    private func forgetValues() {
        recalculation.discard(); awaitsFirstValues = false
        cache.reset(); demoDrinks = []; cycle.forget()
        records = [:]; output = EngineOutput()
    }

    /// Alles für eine Rechnung, als Kopie: Die Oberfläche läuft währenddessen weiter.
    private struct Calculation: Sendable {
        var input: EngineInput, output = EngineOutput()
        let manualWorkouts: [Workout], localValues: [LocalValue], bodyResults: [BodyResult], efforts: [UUID: Double], now: Date
        var isHeld = false

        func run() async -> Calculation {
            #if DEBUG
            if isHeld { await Halt.rechnen.wait() }
            #endif
            var done = self, merged = input.records
            for workout in manualWorkouts {
                let day = DayKey(workout.start)
                merged[day, default: DayRecord(day: day)].workouts.append(workout)
            }
            for value in localValues { merged.add(value) }
            merged.add(bodyResults)
            for (day, var record) in merged {
                for i in record.workouts.indices { if let effort = efforts[record.workouts[i].id] { record.workouts[i].effort = effort } }
                record.workouts.sort { $0.start < $1.start }
                merged[day] = record
            }
            done.input.records = merged
            done.output = Engine.run(done.input, now: now)
            return done
        }
    }

    private var calculation: Calculation {
        var records = cache.records
        #if DEBUG
        Pruefansicht.markBlood(&records); Pruefansicht.dropVariability(&records); Pruefansicht.ringCase?.shape(&records)
        #endif
        let input = EngineInput(
            records: records, profile: data.profile, strength: data.sessions.filter { $0.end != nil },
            journal: data.journal, tags: data.tags, meals: data.meals, customExercises: data.customExercises, wakeAlarm: data.wakeAlarm, pulsePeaks: data.pulsePeaks)
        var next = Calculation(input: input, manualWorkouts: data.manualWorkouts, localValues: data.localValues, bodyResults: data.bodyResults, efforts: data.efforts, now: clock)
        #if DEBUG
        next.isHeld = Pruefansicht.isHeld && phase == .ready
        #endif
        return next
    }

    private func show(_ done: Calculation) {
        records = done.input.records; output = done.output
        if isLoaded, !showsSamples, pulsePeaks != data.pulsePeaks { let peaks = pulsePeaks; update(\.pulsePeaks, recompute: false) { $0 = peaks } }
        refreshCycle()
        // Ohne Messwerte behalten Widgets und Uhr den letzten vollständigen Stand.
        // Kam beim Rechnen etwas dazu, veröffentlicht erst die nächste Rechnung. `settledNow` gibt es beim ersten Laden noch nicht.
        guard let loaded = cache.loaded, recalculation.isUpToDate else { return }
        Abgleich.shared.changed()
        // Beispielwerte kommen nie auf Widgets und Uhr.
        guard !showsSamples else { return }
        let snapshot = Snapshot(output: output, day: .today, record: records[.today], profile: done.input.profile, now: done.now)
        // Mit den Gewichten vom letzten Mal, sonst müsste man sie auf der Uhr jedes Mal neu eindrehen.
        let routines = data.routines.map { StrengthMath.filled($0, from: done.input.strength) }
        SnapshotPublisher.publish(snapshot, from: loaded, routines: routines, exercises: exercises,
                                  maxHeartRate: HeartZones.maxHeartRate(profile: done.input.profile, peaks: pulsePeaks, on: done.now))
    }

    /// Wartet, bis geladen ist und alles Eingetragene in den Berichten steckt. Ohne diesen Beleg liest der Assistent keine Werte.
    func settled() async throws -> Settled { try await recalculation.settled() }
    /// Beleg ohne zu warten, `nil`, solange noch geladen oder gerechnet wird.
    var settledNow: Settled? { recalculation.settledNow }

    /// Trainings aus Apple Health fehlen noch und werden gerade gelesen, auch nach einem gescheiterten Lesen. Alles, was Einheiten eines Plans fest abhakt, wartet darauf (`ActionRunner`, `savePlan`).
    var isReadingFirstValues: Bool { recalculation.isReadingFirst }
    func firstValues() async { await recalculation.firstLoad() }

    func recalculate() { recalculation.request() }

    /// Jedes Ende des Ladens geht hier durch, sonst wartete `settled()` für immer.
    private func finishLoading(_ result: Phase) { phase = result; awaitsFirstValues = false; recalculation.finishLoading(); Startmessung.mark(.valuesShown) }

    /// Einziger Weg, eigene Daten zu ändern: ändern, sichern, neu rechnen. `isMarked` setzt nur `apply`: Eine Aktion hat die Herkunft ihrer Texte schon vermerkt.
    func update<Value>(_ path: WritableKeyPath<UserCollections, Value>, recompute: Bool = true, isMarked: Bool = false, _ change: (inout Value) -> Void) {
        let old = data.memories.lines
        userData.change(path, isMarked: isMarked, change)
        save()
        let new = data.memories.lines.filter { !old.contains($0) }
        if !new.isEmpty { Gespraeche.shared.know(new, self) }
        if recompute { recalculation.request(after: .milliseconds(250)) }      // schnelle Eingaben zusammenfassen
    }

    /// Räumt abgelaufene vertrauliche Gespräche weg, auch die eigenen, während die Beispieldaten zu sehen sind.
    func pruneTalks(at now: Date, answering: Set<UUID>) {
        var new = userData      // ohne Fund bleibt alles unberührt, sonst zeichnete sich jede Seite neu
        if new.prune(at: now, answering: answering) { userData = new; save() }
    }

    /// Selbst gelöscht: Auch alte Kopien der Datei verschwinden. `keys`: Namen der Sammlungen.
    func removeCopies(of keys: Set<String>) {
        guard !showsSamples else { return }
        Task { do { try await store.removeCopies(of: keys) } catch { notice = "Eine alte Kopie ließ sich nicht löschen: \(error.localizedDescription)" } }
    }

    /// Ziel im Profil gelöscht: Der Satz verschwindet auch aus alten Kopien. Erst sichern, denn dabei kann noch eine Kopie entstehen. Misslingt das, hat es `save` schon gemeldet.
    func removeGoalFromCopies() {
        guard !showsSamples else { return }
        Task { try? await saveNow(); do { try await store.removeGoalFromCopies() } catch { notice = "Dein Ziel ließ sich nicht aus einer alten Kopie löschen: \(error.localizedDescription)" } }
    }

    /// Wie `update`, aber immer für die eigenen Daten, auch wenn gerade Beispieldaten zu sehen sind.
    func changeUserData(_ change: (inout UserData) -> Void) { change(&userData); save() }

    func save() {
        saveNumber += 1
        Abgleich.shared.changed()      // Pläne und Freigaben im Journal ändern sich, ohne dass neu gerechnet wird.
        KalenderZugang.shared.dataChanged()      // Hier kommt jede Änderung am Plan vorbei, auch vom Assistenten, von der eigenen KI und nach „Rückgängig“.
        let copy = userData, number = saveNumber
        Task {
            do { try await store.save(copy, number: number) } catch { notice = "Sichern fehlgeschlagen: \(error.localizedDescription)" }
        }
    }

    /// Wie `save`, kehrt aber erst zurück, wenn die Dateien geschrieben sind.
    func saveNow() async throws {
        saveNumber += 1
        try await store.save(userData, number: saveNumber)
    }

    // MARK: Aktionen

    var isFullyLoaded: Bool { isLoaded }

    /// Pläne für den Kalender. `nil`, solange die eigenen nicht zu sehen sind: Beispieldaten kommen nie in den echten Kalender,
    /// und ungelesene oder gerade gelöschte Pläne räumen ihn nicht aus. Ob beim Lesen etwas fehlte, steht in `OwnPlans`.
    var calendarPlans: OwnPlans? { isLoaded && !isErasing ? userData.ownPlans(planReading) : nil }

    /// Was ein Sprachmodell erfahren darf.
    func coachValues(_ settled: Settled) -> CoachValues {
        CoachValues(data, settled, records: records, output: output, completed: activePlan.map { completedUnits(in: $0) } ?? [], needsHealthAccess: needsHealthAccess)
    }

    // MARK: Eintragen

    func setEntry(_ tagID: String, on day: DayKey, value: Double?) {
        update(\.journal) { list in
            list.removeAll { $0.day == day && $0.tagID == tagID }
            if let value { list.append(JournalEntry(day: day, tagID: tagID, value: value)) }
        }
    }

    func addWeight(_ kg: Double, at date: Date = Date()) async { await enterBody([BodyResult(kind: .weight, value: kg, date: date)], tellsKnown: false) }

    /// Schreibt nach Apple Health. Nimmt Health den Wert nicht an, bleibt er in der App.
    /// Kehrt zurück, sobald der Wert dort oder auf der Platte liegt. Neu gerechnet wird danach, darauf wartet hier niemand.
    /// Einen Hinweis gibt es nur, wenn etwas schiefging, nicht wenn nie nach Zugriff gefragt wurde.
    func enter(_ value: LocalValue) async {
        if let problem = await place(value) { reportUnsynced("Der Eintrag", problem) }      // zuletzt, damit das offene Blatt ihn gleich abholt
    }

    /// Das Gewicht aus der Einrichtung. Wer das Schreiben gerade selbst abgelehnt hat, braucht dazu keinen Hinweis, er erschiene mitten im Öffnen der Übersicht.
    /// Der Wert bleibt in Lichtstand, und beim nächsten eigenen Eintrag kommt der Hinweis wie sonst.
    func enterFromStart(_ value: LocalValue) async {
        guard let problem = await place(value) else { return }
        if case HealthProblem.writeDenied = problem { return }
        reportUnsynced("Der Eintrag", problem)
    }

    /// Liefert, warum etwas nur in Lichtstand liegt.
    private func place(_ value: LocalValue) async -> (any Error)? {
        var isWritten = true, problem: Error?
        let ticket = cache.beginWrite()
        if showsSamples {
            if value.drink != nil { demoDrinks.append(value) }
        } else {
            do { try await write(value) }
            catch HealthProblem.notAsked { isWritten = false }
            catch { isWritten = false; problem = error }
        }
        guard !isWritten else { cache.endWrite(ticket) { $0.add(value) }; return nil }
        cache.endWrite(ticket, nil); userData.keep(value)
        do { try await saveNow() } catch { notice = "Sichern fehlgeschlagen: \(error.localizedDescription)"; return nil }
        return problem
    }

    private func write(_ value: LocalValue) async throws {
        #if DEBUG
        if Pruefansicht.refusesWriting { throw HealthProblem.writeDenied(value.drink?.title ?? "dein Gewicht") }
        #endif
        if let drink = value.drink { try await health.save(drink, value.amount, at: value.date, id: value.id) }
        else { try await health.saveWeight(value.amount, at: value.date, id: value.id) }
    }

    /// Nimmt genau dieses Getränk zurück, wo immer es liegt. Ist es schon weg, passiert nichts. Rechnet nicht neu, das meldet der Aufrufer.
    func remove(_ value: LocalValue) async throws {
        guard let drink = value.drink else { return }
        #if DEBUG
        if Pruefansicht.isHeld { await Halt.zuruecknehmen.wait() }
        #endif
        let ticket = cache.beginWrite(), entry = Sample(value.date, value.amount), day = DayKey(value.date)
        if showsSamples {
            let isThere = demoDrinks.contains { $0.id == value.id }
            demoDrinks.removeAll { $0.id == value.id }
            if isThere { cache.endWrite(ticket) { $0[day]?.remove(drink, entry) } } else { cache.endWrite(ticket, nil) }
        } else if data.localValues.contains(where: { $0.id == value.id }) {
            cache.endWrite(ticket, nil)
            update(\.localValues, recompute: false) { $0.removeAll { $0.id == value.id } }
        } else {
            let removed: Sample?
            do { removed = try await health.delete(drink, id: value.id) } catch { cache.endWrite(ticket, nil); throw error }
            if let removed { cache.endWrite(ticket) { $0[day]?.remove(drink, removed) } } else { cache.endWrite(ticket, nil) }
        }
    }

    /// Scheitert das Sichern, bleibt das alte Gewicht zusätzlich liegen, und der nächste Start versucht es noch einmal.
    private func moveOldWeights() async {
        guard data.localValues.contains(where: { $0.kind == .weight }) else { return }
        let ids = userData.copyOldWeights()
        guard (try? await saveNow()) != nil else { return }
        for id in ids { userData.handedOver(id) }
        save()
    }

    /// Reicht Werte nach, die bisher nur in der App liegen. Was Apple Health nicht annimmt, bleibt hier.
    private func handOverLocalValues() async {
        for value in data.localValues {
            let ticket = cache.beginWrite()
            do { try await write(value) } catch { cache.endWrite(ticket, nil); continue }
            // Inzwischen in der App zurückgenommen: auch in Apple Health wieder entfernen.
            guard userData.own.localValues.contains(where: { $0.id == value.id }) else {
                cache.endWrite(ticket, nil)
                if let drink = value.drink { _ = try? await health.delete(drink, id: value.id) }
                continue
            }
            cache.endWrite(ticket) { $0.add(value) }
            userData.handedOver(value.id); save()
            guard cache.isCurrent(ticket) else { return }
        }
    }

    /// Nimmt den letzten Eintrag des Tages zurück, den diese App gemacht hat. Liefert die Menge oder `nil`, wenn es keinen gibt.
    @discardableResult
    func removeLast(_ drink: Drink, on day: DayKey) async -> Double? {
        let removed: Sample?
        let ticket = cache.beginWrite()
        if showsSamples {
            let index = demoDrinks.lastIndex { $0.drink == drink && DayKey($0.date) == day }
            removed = index.map { let entry = demoDrinks.remove(at: $0); return Sample(entry.date, entry.amount) }
        } else if let local = data.localValues.filter({ $0.drink == drink && DayKey($0.date) == day }).max(by: { $0.date < $1.date }) {
            cache.endWrite(ticket, nil)
            userData.change(\.localValues) { $0.removeAll { $0.id == local.id } }
            recalculate()
            do { try await saveNow() } catch { notice = "Sichern fehlgeschlagen: \(error.localizedDescription)" }
            return local.amount
        } else {
            do { removed = try await health.deleteLast(drink, from: day.start(), to: day.adding(1).start()) }
            catch { cache.endWrite(ticket, nil); notice = "Der Eintrag ließ sich nicht löschen: \(error.localizedDescription)"; return nil }
        }
        guard let removed else {
            cache.endWrite(ticket, nil)
            notice = "An diesem Tag gibt es keinen \(drink.title)-Eintrag aus Lichtstand. Einträge anderer Apps löschst du in Apple Health."
            return nil
        }
        cache.endWrite(ticket) { $0[day]?.remove(drink, removed) }
        recalculate()
        return removed.value
    }

    func reportUnsynced(_ what: String, _ error: Error, perKind: Bool = false) {
        if case HealthProblem.writeDenied(let name, _) = error {
            guard toldAboutDenial.insert(perKind ? name : "").inserted else { return }
        }
        notice = "\(what) ist gespeichert, aber nur in Lichtstand. \(error.localizedDescription)"
    }

    func addMeal(_ entry: MealEntry) {
        // Eine von Hand gewählte Gruppe gilt auch beim nächsten Mal.
        let meal = MealEntry(id: entry.id, date: entry.date, slot: entry.slot, food: data.foods.grouped(entry.food), grams: entry.grams)
        update(\.meals) { $0.append(meal) }
        update(\.foods, recompute: false) { $0.use(meal.food) }
        guard !showsSamples else { return }
        Task { do { try await health.saveMeal(meal) } catch { reportUnsynced("Die Mahlzeit", error) } }
    }
    func deleteMeal(_ meal: MealEntry) {
        update(\.meals) { $0.removeAll { $0.id == meal.id } }
        guard !showsSamples else { return }
        Task { try? await health.deleteMeals([meal.id]) }
    }

    func addManualWorkout(_ workout: Workout) { update(\.manualWorkouts) { $0.append(workout) } }
    func deleteManualWorkout(_ id: UUID) { update(\.manualWorkouts) { $0.removeAll { $0.id == id } } }
    func setEffort(_ effort: Double, for workout: Workout) {
        if workout.isManual { update(\.manualWorkouts) { list in if let i = list.firstIndex(where: { $0.id == workout.id }) { list[i].effort = effort } } }
        else { update(\.efforts) { $0[workout.id] = effort } }
    }
    /// Beendetes Krafttraining sichern und als Training nach Apple Health schreiben.
    func finishSession(_ session: StrengthSession) async {
        var done = session; if done.end == nil { done.end = Date() }
        update(\.sessions) { list in list.removeAll { $0.id == done.id }; list.append(done) }
        guard !showsSamples else { return }
        do { try await health.saveStrengthSession(done, bodyWeightKg: records.values.sorted { $0.day > $1.day }.lazy.compactMap(\.weightKg).first) }
        catch { reportUnsynced("Das Training", error) }
        await refresh()
    }

    /// Übernimmt die Antworten der Einrichtung. Ab jetzt zeigt die App die Übersicht, ihre Werte kommen mit `loadAfterOnboarding`.
    func finishOnboarding(_ answers: StartAnswers, weather: Bool) {
        update(\.profile, recompute: false) { $0 = answers.profile }
        update(\.settings, recompute: false) { answers.apply(to: &$0); $0.onboardingDone = true; $0.weatherEnabled = weather }
        #if DEBUG
        Pruefansicht.startsAtFinish = false
        #endif
        NachtFrage.skipToday()
        recalculation.discard()      // bis zum Ende des ersten Ladens gibt es keinen Beleg
        // Das erste Laden nach der Einrichtung liest alles und dauert am längsten.
        // `loading`: Sonst hielten Karten und Check-ins den leeren Stand für fertig.
        phase = .loading
        awaitsFirstValues = true; Startmessung.begin(); Startmessung.mark(.appShown)
    }

    /// `first`: was die Einrichtung schon aus Apple Health gelesen hat. Damit steht die Übersicht sofort, alles Ältere folgt im Hintergrund. `nil`: Es wird erst gelesen.
    func loadAfterOnboarding(first: [DayKey: DayRecord]?) async {
        if let first, await showFirst(first) { Task { await refresh() } } else { await refresh() }
    }

    private func showFirst(_ records: [DayKey: DayRecord]) async -> Bool {
        let ticket = cache.ticket
        var isAllowed = await health.access() != .neverAsked
        #if DEBUG
        if Pruefansicht.hasAskedForHealth { isAllowed = true }
        #endif
        guard isAllowed, cache.isCurrent(ticket), accept(records, hasAccess: true, for: ticket) else { return false }
        needsHealthAccess = false; lacksHealth = false
        await recalculation.calculateNow()
        guard cache.isCurrent(ticket) else { return false }
        lastRefresh = Date(); finishLoading(.ready)
        return true
    }

    /// Ob es geklappt hat. Wenn nicht, steht der Grund schon in `notice`.
    @discardableResult func eraseAll() async -> Bool {
        isErasing = true; defer { isErasing = false }
        dataGeneration += 1
        // Zuerst: Endet die App mitten im Löschen, fände der nächste Start keinen Plan und nähme die Trainings aus dem Kalender.
        KalenderZugang.shared.forget()
        let before = userData
        userData = UserData(); forgetValues(); needsHealthAccess = false; finishLoading(.ready)
        observeHealth()      // ohne die Zyklusdaten weiter beobachten
        await health.forgetNights()
        saveNumber += 1
        do { try await store.erase(number: saveNumber); WeatherService.shared.stop(); return true }
        catch {
            userData = before; save(); recalculation.discard()
            await refresh()
            notice = "Löschen fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }
}
