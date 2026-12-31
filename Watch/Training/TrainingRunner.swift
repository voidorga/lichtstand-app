import Foundation
import HealthKit
import LichtstandHealth
import LichtstandKit
import Observation
import WatchKit

/// Laufendes Training auf der Uhr: Sitzung, Messwerte, Krafttraining, Abschluss.
/// Ein Krafttraining führt derselbe Ablauf wie auf dem iPhone (`Satzablauf` im Paket). Beide halten ihn mit `TrainingMessage` auf demselben Stand.
@MainActor @Observable
final class TrainingRunner {
    enum Phase: Equatable { case idle, starting, active, saving, unsaved(String), summary(Summary) }

    struct Reading: Equatable, Sendable { var heartRate: Double?, heartRateAt: Date?, average: Double?, highest: Double?, kcal: Double?, meters: Double? }

    struct Summary: Equatable {
        var kind: WorkoutKind, title: String, seconds: Double, reading: Reading
        /// `nil`, solange Apple Health das Training noch nicht hat, etwa bei gesperrter Uhr.
        var workoutID: UUID?
        var strength: StrengthSession?
        var measuresDistance: Bool
        /// Ob noch gefragt wird, wie anstrengend es war. Beendet am iPhone hat die Person dort schon geantwortet.
        var asksEffort: Bool
        /// Den Rekord findet das iPhone, dort liegen die früheren Trainings.
        var hasRecord = false
    }

    /// Sicherung für den Fall, dass die App während des Trainings beendet wird.
    private struct Draft: Codable {
        var kind: WorkoutKind, title: String, updated: Date
        var training: StrengthSession?
        /// Beendet, der Eintrag in Apple Health steht noch aus.
        var finished: StrengthSession?
        /// So stand ein Krafttraining bis 1.1 in der Datei.
        var flow: OldFlow?
        struct OldFlow: Codable { var session: StrengthSession }
    }
    /// Was das iPhone noch einmal fragen könnte und was noch zu löschen ist. Bleibt über einen Neustart.
    private struct Kept: Codable { var finished: StrengthSession?, discarded: [UUID] = [], toDelete: [UUID] = [] }
    /// Knöpfe, bei denen der zweite Tipp eines Doppeltipps nicht zählt.
    private enum Tap: Hashable, Sendable { case start(UUID), finish(UUID) }

    private(set) var phase: Phase = .idle
    private var isSessionPaused = false
    private(set) var kind: WorkoutKind = .other
    private var isIndoor = false
    private(set) var title = ""
    private(set) var started: Date?
    private(set) var reading = Reading()
    /// Das laufende Krafttraining.
    private(set) var training: StrengthSession?
    /// Ob diese Uhr gerade misst. Ohne Zugriff auf Apple Health läuft ein Training vom iPhone hier trotzdem mit.
    private(set) var isMeasuring = false
    var notice: String?

    @ObservationIgnored var onEvent: @MainActor (WatchEvent) -> Void = { _ in }
    /// Über WatchConnectivity ans iPhone, zusätzlich zur gespiegelten Sitzung.
    @ObservationIgnored var onMessage: @MainActor (TrainingMessage) -> Void = { _ in }
    /// Der letzte Stand vom iPhone: Übungen aus den Routinen und die Einstellung zum Übernehmen geänderter Werte.
    @ObservationIgnored var phoneState: @MainActor () -> PhoneState? = { nil }
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private let health = HealthGateway()
    @ObservationIgnored private let bridge = SessionBridge()
    @ObservationIgnored private var session: HKWorkoutSession? { didSet { isMeasuring = session != nil } }
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var endDate: Date?
    @ObservationIgnored private var collectionEnded = false
    @ObservationIgnored private var isFinalizing = false
    @ObservationIgnored private var isRestoring = false
    @ObservationIgnored private var isMirroring = false
    @ObservationIgnored private var isMirrorPending = false
    @ObservationIgnored private var lastMirrorTry = Date.distantPast
    @ObservationIgnored private var sentPulse: Date?
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private let taps = TapGuard<Tap>()
    /// Stand vom iPhone, bevor diese Uhr mitmacht, und die eigenen Übungen darin.
    @ObservationIgnored private var offered: StrengthSession?
    @ObservationIgnored private var ownExercises: [Exercise] = []
    /// Beendet, aber noch nicht in Apple Health. Solange beginnt kein neues Training.
    @ObservationIgnored private var recording: StrengthSession?
    /// Anstrengung, die vor dem Eintrag in Apple Health angegeben wurde.
    @ObservationIgnored private var waitingEffort: Double?
    @ObservationIgnored private var memory = Kept()
    @ObservationIgnored private let draftFile = LocalFile<Draft>(name: "watch-training.json")
    @ObservationIgnored private let memoryFile = LocalFile<Kept>(name: "watch-training-ende.json")
    /// Bis 1.1 wartete hier ein beendetes Krafttraining auf die Anstrengung.
    @ObservationIgnored private let unsentFile = LocalFile<StrengthSession>(name: "watch-kraft-fertig.json")

    init() { bridge.runner = self }

    var isPaused: Bool { training.map { $0.stage(at: Date()) == .paused } ?? isSessionPaused }

    /// Trainingszeit ohne Pausen.
    func elapsed(at date: Date) -> TimeInterval {
        if let training { return training.activeSeconds(from: training.start, to: date) }
        #if DEBUG
        if builder == nil, let started { return max(0, date.timeIntervalSince(started)) }
        #endif
        return builder?.elapsedTime(at: date) ?? 0
    }

    /// Der Puls, solange er wirklich gerade gemessen ist.
    func pulse(at now: Date) -> Int? {
        guard let bpm = reading.heartRate, let date = reading.heartRateAt, let pulse = TrainingPulse(bpm: Int(bpm.rounded()), measuredAt: date), pulse.end > now else { return nil }
        return pulse.bpm
    }

    /// Ein gekoppeltes Ergometer liefert die Strecke auch drinnen.
    var measuresDistance: Bool {
        if kind.measuresDistance(isIndoor: isIndoor) { return true }
        return kind.measuresDistance(isIndoor: false) && (reading.meters ?? 0) > 0
    }

    func exercise(_ id: String) -> Exercise? {
        ownExercises.first { $0.id == id } ?? phoneState()?.exercises.first { $0.id == id } ?? ExerciseLibrary.find(id)
    }

    // MARK: Start

    func start(_ choice: TrainingChoice) async {
        guard phase == .idle else { return }
        phase = .starting
        do {
            let session = try await openSession(choice.configuration)
            let now = Date()
            if choice.kind == .strength {
                var new = StrengthSession.begun(choice.routine, title: choice.title, plan: choice.plan, at: now) { exercise($0) }
                new.share()
                await mirror(session)
                try await run(session, from: now)
                new.setRecorder(.watch, by: .watch, at: now)
                show(new)
                sendState()
            } else {
                try await run(session, from: now)
                kind = choice.kind; title = choice.title; started = now
                saveDraft()
                phase = .active
            }
            play(.start)
        } catch {
            discardSession()
            notice = "Das Training konnte nicht starten: \(error.localizedDescription)"
            play(.failure)
        }
        offered = nil
    }

    /// Das iPhone hat ein Krafttraining begonnen, oder die Uhr sieht es dort laufen, sobald sie offen ist.
    func join(_ configuration: HKWorkoutConfiguration) async {
        if case .summary = phase { close() }
        guard phase == .idle else { send(.ask); return }
        phase = .starting
        var problem: String?
        var opened: HKWorkoutSession?
        do { opened = try await openSession(configuration) } catch { problem = error.localizedDescription }
        if let opened { await mirror(opened) }
        if offered == nil { send(.ask); await waitForPhone(seconds: 3) }
        if let opened {
            do { try await run(opened, from: offered?.start ?? Date()) } catch { problem = error.localizedDescription; dropSession() }
        }
        if offered == nil { await waitForPhone(seconds: 20) }
        guard phase == .starting, var new = offered else { discardSession(); return }
        offered = nil
        if session != nil { new.setRecorder(.watch, by: .watch, at: Date()) }
        show(new)
        sendState()
        if let problem { notice = "Das Training läuft hier ohne Puls: \(problem)" }
        play(.start)
    }
    private func waitForPhone(seconds: Int) async {
        for _ in 0..<(seconds * 10) where offered == nil { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// Zeigt ein Krafttraining als laufend.
    private func show(_ new: StrengthSession) {
        training = new
        kind = .strength; title = new.title; started = new.start
        phase = .active
        settle()
    }

    private func openSession(_ configuration: HKWorkoutConfiguration) async throws -> HKWorkoutSession {
        // Das letzte Training wird gerade noch gesichert, watchOS erlaubt nur eine Sitzung.
        for _ in 0..<100 where recording != nil { try await Task.sleep(for: .milliseconds(100)) }
        try await health.requestAuthorization()
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { throw HealthProblem.writeDenied("Trainings") }
        let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
        attach(session)
        reading = Reading()
        return session
    }
    private func run(_ session: HKWorkoutSession, from date: Date) async throws {
        session.startActivity(with: date)
        try await builder?.beginCollection(at: date)
    }

    private func attach(_ session: HKWorkoutSession) {
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: session.workoutConfiguration)
        session.delegate = bridge; builder.delegate = bridge
        self.session = session; self.builder = builder
        isIndoor = session.workoutConfiguration.locationType == .indoor
        endDate = nil; collectionEnded = false; isFinalizing = false; isSessionPaused = false; isMirroring = false; sentPulse = nil
    }

    /// Spiegelt die Sitzung aufs iPhone. Ist keines da, beginnt das Training nach zwei Sekunden trotzdem, der nächste Schritt versucht es wieder.
    private func mirror(_ session: HKWorkoutSession) async {
        lastMirrorTry = Date(); isMirrorPending = true
        Task { [weak self] in
            let isConnected = (try? await session.startMirroringToCompanionDevice()) != nil
            guard let self, self.session === session else { return }
            self.isMirroring = isConnected; self.isMirrorPending = false
        }
        for _ in 0..<20 where isMirrorPending { try? await Task.sleep(for: .milliseconds(100)) }
    }

    // MARK: Wiederaufnahme

    /// Nimmt nach einem Neustart ein laufendes Training wieder auf und schickt Liegengebliebenes ab.
    func restore() async {
        guard phase == .idle, !isRestoring else { return }
        isRestoring = true; defer { isRestoring = false }
        if let unsent = unsentFile.load() { onEvent(.finishedStrength(unsent)); try? unsentFile.save(nil) }
        memory = memoryFile.load() ?? Kept()
        Task { await deleteWaiting() }
        let draft = draftFile.load()
        if draft != nil { phase = .starting }
        let recovered: HKWorkoutSession? = try? await store.recoverActiveWorkoutSession()
        // Ohne Entwurf blieb die App bedienbar; ein inzwischen neu gestartetes Training geht vor.
        guard phase == (draft == nil ? .idle : .starting) else { return }
        if let done = draft?.finished {
            phase = .idle
            if let recovered { attach(recovered); await record(done) } else { send(.notRecorded(sessionID: done.id)); clearDraft() }
            return
        }
        if let draft, let open = draft.training ?? draft.flow?.session { await restore(open, from: draft, recovered: recovered); return }
        guard let recovered else { phase = .idle; clearDraft(); return }
        attach(recovered)
        kind = draft?.kind ?? WorkoutKind(healthType: recovered.workoutConfiguration.activityType)
        title = draft?.title ?? "Training"
        started = recovered.startDate
        isSessionPaused = recovered.state == .paused
        if let builder { reading = SessionBridge.reading(from: builder) }
        phase = .active
        if recovered.state == .stopped || recovered.state == .ended { await finalize(at: recovered.endDate ?? Date()) }
    }

    /// Ein Krafttraining läuft nach dem Neustart weiter, wo es war. Die Zeit dazwischen fehlt höchstens beim Puls.
    private func restore(_ open: StrengthSession, from draft: Draft, recovered: HKWorkoutSession?) async {
        let now = Date()
        var training = open
        training.share()
        if recovered == nil, now.timeIntervalSince(draft.updated) > 2 * 3600 { keepLog(of: training, until: draft.updated); return }
        training.recover(at: now)
        if let recovered, recovered.state == .running || recovered.state == .paused {
            attach(recovered)
            if let builder { reading = SessionBridge.reading(from: builder) }
            await mirror(recovered)
        } else {
            recovered?.end()
            if let session = try? await openSession(TrainingChoice.freeStrength.configuration) {
                await mirror(session)
                do { try await run(session, from: training.start) } catch { dropSession() }
            }
        }
        guard phase == .starting else { return }
        training.setRecorder(session == nil ? .phone : .watch, by: .watch, at: now)
        show(training)
        sendState()
        send(.ask)
    }

    /// Zu lange her, um weiterzulaufen. Die erledigten Sätze bleiben erhalten, eintragen kann sie nur noch das iPhone.
    private func keepLog(of open: StrengthSession, until last: Date) {
        phase = .idle
        clearDraft()
        guard open.doneSets > 0 else { return }
        let done = open.ended(at: last, measuredByWatch: false)
        memory.finished = done; saveMemory()
        send(.finished(done.wire)); onEvent(.finishedStrength(done))
        notice = "Dein letztes Krafttraining wurde unterbrochen. Die erledigten Sätze sind gesichert."
    }

    // MARK: Steuern

    func togglePause() {
        if training != nil {
            let now = Date()
            if isPaused { step { $0.resumeTraining(at: now) } } else { step { $0.pauseTraining(at: now) } }
        } else if isSessionPaused { session?.resume() } else { session?.pause() }
        play(.click)
    }

    /// Sperrt den Bildschirm gegen Wasser und Ärmel. Entsperrt wird mit der Krone, das macht watchOS.
    func lock() { WKInterfaceDevice.current().enableWaterLock() }

    func finish() {
        if let training { finish(training); return }
        guard phase == .active, let session else { return }
        phase = .saving
        let end = Date()
        endDate = end
        session.stopActivity(with: end)
        // Falls das System den Stopp nicht meldet, wird trotzdem gesichert.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, self.session === session else { return }
            await self.finalize(at: end)
        }
    }

    func retrySaving() async {
        guard case .unsaved = phase else { return }
        phase = .saving
        await finalize(at: endDate ?? Date())
    }

    func discard() {
        if let id = training?.id { remember(discarded: id); send(.discarded(sessionID: id)) }
        discardSession()
        clearDraft()
        play(.stop)
    }

    private func discardSession() {
        cancelRest()
        training = nil; offered = nil; started = nil; isSessionPaused = false
        phase = .idle
        dropSession()
    }
    /// Verwirft nur die Messung.
    private func dropSession() {
        let (oldSession, oldBuilder) = (session, builder)
        session = nil; builder = nil; isMirroring = false
        oldSession?.end()
        oldBuilder?.discardWorkout()
    }

    /// Sichert ein Training ohne Sätze.
    private func finalize(at date: Date) async {
        guard phase == .active || phase == .saving, training == nil, !isFinalizing, let session, let builder else { return }
        isFinalizing = true; defer { isFinalizing = false }
        phase = .saving
        let end = endDate ?? date
        endDate = end
        do {
            if !collectionEnded { try await builder.endCollection(at: end); collectionEnded = true }
            let workout = try await builder.finishWorkout()
            let seconds = workout?.duration ?? builder.elapsedTime(at: end)
            reading = SessionBridge.reading(from: builder)
            phase = .summary(Summary(kind: kind, title: title, seconds: seconds, reading: reading, workoutID: workout?.uuid, measuresDistance: measuresDistance, asksEffort: workout != nil))
            clearDraft()
            session.end()
            play(.success)
        } catch {
            phase = .unsaved(error.localizedDescription)
            play(.failure)
        }
    }

    // MARK: Krafttraining

    /// Ein Schritt der Person. Danach stimmen Pause, Sitzung und Entwurf, und das iPhone erfährt es.
    private func step(_ change: (inout StrengthSession) -> Void) {
        guard phase == .active, var next = training else { return }
        let isStep = next.step(by: .watch, at: Date(), change)
        training = next
        guard isStep else { return }
        settle()
        sendState()
    }

    /// Play.
    func startSet(_ id: UUID) {
        guard taps.accepts(.start(id)) else { return }
        let now = Date()
        step { $0.startSet(id, at: now) }
        play(.start)
    }

    /// Haken am laufenden Satz. `false`: Es fehlen die Wiederholungen, dann bleibt er offen.
    func finishSet() -> Bool {
        guard let running = training?.runningSet, let set = training?.set(running.setID), taps.accepts(.finish(running.setID)) else { return true }
        let now = Date(), fills = phoneState()?.fillsSets ?? true, known = training?.block(of: running.setID).flatMap { exercise($0.exerciseID) }
        var result = StrengthSession.CheckResult.missing
        step { session in
            // Zählt die Übung nur Wiederholungen, ist ein Gewicht nirgends zu sehen und zählt auch nicht.
            if let i = session.blocks.firstIndex(where: { $0.sets.contains { $0.id == running.setID } }) { session.blocks[i] = session.blocks[i].fitted(to: known) }
            result = session.finishSet(isTimed: set.isTimed, fills: fills, at: now)
        }
        guard result != .needsAmount else { play(.failure); return false }
        play(training?.stage(at: now) == .allDone ? .success : .click)
        return true
    }

    /// Gewicht oder Menge von der Krone. Die Raste hat sie schon gespürt.
    func change(_ set: StrengthSet) {
        guard training?.set(set.id).map({ $0 != set }) == true else { return }
        step { session in
            session.edit { session in
                for b in session.blocks.indices { if let s = session.blocks[b].sets.firstIndex(where: { $0.id == set.id }) { session.blocks[b].sets[s] = set } }
            }
        }
    }

    func extendRest(by seconds: Double) {
        let now = Date()
        step { $0.adjustRest(by: seconds, at: now) }
        play(.click)
    }
    func choose(_ blockID: UUID) { step { $0.choose(blockID) }; play(.click) }
    /// Zur nächsten Übung, diese bleibt offen.
    func skip() {
        guard let id = currentBlock?.id else { return }
        let now = Date()
        step { $0.skip(id, at: now) }
        play(.click)
    }
    var canSkip: Bool { currentBlock.map { training?.setAfterSkipping($0.id) != nil } ?? false }
    /// Die Übung, die läuft oder als Nächstes dran ist.
    var currentBlock: ExerciseBlock? { training.flatMap { training in training.currentSetID.flatMap { training.block(of: $0) } } }

    /// Nach jeder Änderung, von hier oder vom iPhone.
    private func settle() {
        saveDraft()
        awaitRest()
        followPause()
    }
    /// Meldet das Ende der Pause am Handgelenk. Es ist kein Schritt der Person, das iPhone merkt es selbst.
    private func awaitRest() {
        cancelRest()
        guard let rest = training?.restToAwait(at: Date()) else { return }
        restTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, rest.end.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self, self.phase == .active, self.training?.rest == rest else { return }
            self.training?.endRest()
            self.saveDraft()
            self.play(.notification)
        }
    }
    private func cancelRest() { restTask?.cancel(); restTask = nil }
    /// Die Sitzung hält an, wenn das Training anhält, auch vom iPhone aus. So stimmen Dauer und Kalorien in Apple Health.
    private func followPause() {
        guard training != nil, let session else { return }
        if isPaused, session.state == .running { session.pause() } else if !isPaused, session.state == .paused { session.resume() }
    }

    private func finish(_ open: StrengthSession) {
        guard phase == .active else { return }
        let done = open.ended(at: open.suggestedEnd(at: Date()), measuredByWatch: session != nil)
        send(.finished(done.wire))
        if open.doneSets > 0 { onEvent(.finishedStrength(done)) }
        end(done, asksEffort: true)
    }

    /// Am iPhone beendet. Hat die Uhr einen Satz, von dem es noch nichts weiß, bekommt es ihn jetzt.
    private func follow(_ finished: StrengthSession) {
        guard phase == .active, var done = training, done.id == finished.id else { return }
        done.complete(with: finished)
        if done.doneSets > finished.doneSets { send(.finished(done.wire)) }
        end(done, asksEffort: false)
    }

    /// Zeigt den Abschluss sofort. Eingetragen wird daneben, und nur, wenn das iPhone es nicht selbst tut.
    private func end(_ done: StrengthSession, asksEffort: Bool) {
        cancelRest()
        training = nil
        memory.finished = done; saveMemory()
        let seconds = done.activeSeconds(from: done.start, to: done.end ?? Date())
        phase = .summary(Summary(kind: .strength, title: done.title, seconds: seconds, reading: reading, strength: done, measuresDistance: false, asksEffort: asksEffort))
        play(.success)
        guard let session, done.watchEntry == false else { dropSession(); clearDraft(); return }
        recording = done; waitingEffort = done.effort
        saveDraft()
        let end = done.end ?? Date()
        endDate = end
        session.stopActivity(with: end)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, self.recording?.id == done.id else { return }
            await self.record(done)
        }
    }

    /// Trägt das Krafttraining in Apple Health ein und bestätigt es dem iPhone. Geht es nicht, trägt das iPhone es ein.
    private func record(_ done: StrengthSession) async {
        guard !isFinalizing, let session, let builder else { return }
        isFinalizing = true; defer { isFinalizing = false }
        let end = done.end ?? Date()
        for attempt in 1...3 {
            do {
                if !collectionEnded {
                    try? await builder.addMetadata([HealthGateway.strengthSessionKey: done.id.uuidString])
                    try await builder.endCollection(at: end); collectionEnded = true
                }
                let workout = try await builder.finishWorkout()
                send(.recorded(sessionID: done.id))
                if case .summary(var summary) = phase, summary.strength?.id == done.id {
                    summary.reading = SessionBridge.reading(from: builder); summary.workoutID = workout?.uuid
                    phase = .summary(summary)
                }
                if let id = workout?.uuid, let waitingEffort { onEvent(.effort(workoutID: id, value: waitingEffort)) }
                break
            } catch {
                guard attempt == 3 else { try? await Task.sleep(for: .seconds(2)); continue }
                builder.discardWorkout()
                send(.notRecorded(sessionID: done.id))
            }
        }
        session.end()
        self.session = nil; self.builder = nil
        recording = nil; waitingEffort = nil
        clearDraft()
    }

    /// Die Messung ist weg, das Training geht weiter. Dann trägt das iPhone es am Ende ein.
    private func lostSession(_ message: String?) {
        guard training != nil, session != nil else { return }
        dropSession()
        step { $0.setRecorder(.phone, by: .watch, at: Date()) }
        saveDraft(); sendState()
        notice = "Ab jetzt ohne Puls. " + (message ?? "Die Messung wurde beendet.")
    }

    // MARK: Austausch mit dem iPhone

    private func sendState() { if let training { send(.state(of: training, own: ownExercises)) } }

    /// Über beide Wege, doppelt schadet nicht: Die gespiegelte Sitzung erreicht das iPhone auch gesperrt, der andere auch ohne Sitzung.
    private func send(_ message: TrainingMessage) {
        onMessage(message)
        sendMirrored(message)
    }
    private func sendMirrored(_ message: TrainingMessage) {
        guard let session, let data = message.data else { return }
        guard isMirroring else {
            if training != nil, Date().timeIntervalSince(lastMirrorTry) > 30 { Task { await mirror(session) } }
            return
        }
        Task { try? await session.sendToRemoteWorkoutSession(data: data) }
    }

    func receive(_ message: TrainingMessage) {
        switch message {
        case .state(let other, let own): take(other, own: own)
        case .finished(let other):
            if offered?.id == other.id { offered = nil }
            follow(other)
        case .discarded(let id):
            if offered?.id == id { offered = nil }
            remember(discarded: id)
            guard training?.id == id else { return }
            discardSession(); clearDraft(); play(.stop)
        case .record(let id):
            if case .summary(var summary) = phase, summary.strength?.id == id { summary.hasRecord = true; phase = .summary(summary) }
        case .deleted(let id):
            memory.toDelete.append(id); saveMemory()
            Task { await deleteWaiting() }
        case .ask: sendState()
        case .pulse, .recorded, .notRecorded: break
        }
    }

    private func take(_ other: StrengthSession, own: [Exercise]) {
        if memory.discarded.contains(other.id) { send(.discarded(sessionID: other.id)); return }
        if let done = memory.finished, done.id == other.id { send(.finished(done.wire)); return }
        if var mine = training {
            guard mine.id == other.id, phase == .active else { return }
            ownExercises = own
            let result = mine.merge(other)
            if result.isChanged { training = mine; settle() }
            if result.knowsMore { sendState() }
            return
        }
        ownExercises = own; offered = other
        switch phase {
        case .idle, .summary: Task { await join(TrainingChoice.freeStrength.configuration) }
        default: break
        }
    }

    /// Einträge, die am iPhone gelöscht wurden. Ist Apple Health gerade gesperrt, klappt es beim nächsten Mal.
    func deleteWaiting() async {
        for id in memory.toDelete {
            guard (try? await health.deleteStrengthSession(id)) != nil else { continue }
            memory.toDelete.removeAll { $0 == id }; saveMemory()
        }
    }
    private func remember(discarded id: UUID) { memory.discarded = Array((memory.discarded + [id]).suffix(20)); saveMemory() }
    private func saveMemory() { try? memoryFile.save(memory) }

    // MARK: Abschluss

    /// Die Antwort auf „Wie anstrengend war es?“. Das Training ist dann schon gesichert, sie kommt einzeln nach.
    func rate(_ effort: Double) {
        guard case .summary(var summary) = phase else { return }
        summary.asksEffort = false
        phase = .summary(summary)
        if let id = summary.strength?.id { onEvent(.strengthEffort(sessionID: id, value: effort)) }
        if let id = summary.workoutID { onEvent(.effort(workoutID: id, value: effort)) } else if recording != nil { waitingEffort = effort }
        play(.success)
    }

    func close() {
        guard case .summary = phase else { return }
        // Solange noch eingetragen wird, gehören Sitzung und Messwerte dem alten Training.
        if recording == nil { session = nil; builder = nil }
        training = nil; started = nil; reading = Reading(); isSessionPaused = false
        phase = .idle
    }

    // MARK: Rückmeldungen der Sitzung

    func changed(_ source: HKWorkoutSession, to state: HKWorkoutSessionState, at date: Date) {
        guard source === session else { return }
        switch state {
        case .running, .paused:
            isSessionPaused = state == .paused
            followPause()
        case .stopped, .ended:
            if let recording { Task { await record(recording) } } else if training != nil { lostSession(nil) } else { Task { await finalize(at: date) } }
        default: break
        }
    }
    func failed(_ source: HKWorkoutSession, message: String) {
        guard source === session, phase == .active else { return }
        if training != nil { lostSession(message); return }
        notice = "Das Training wurde vom System beendet: \(message)"
        Task { await finalize(at: Date()) }
    }
    func collected(_ source: HKLiveWorkoutBuilder, _ new: Reading) {
        guard source === builder, new != reading else { return }
        reading = new
        guard let id = training?.id, let bpm = new.heartRate, let date = new.heartRateAt, date != sentPulse else { return }
        sentPulse = date
        sendMirrored(.pulse(sessionID: id, bpm: Int(bpm.rounded()), measuredAt: date))
    }
    func disconnected(_ source: HKWorkoutSession) { if source === session { isMirroring = false } }

    // MARK: Helfer

    private func saveDraft() {
        do { try draftFile.save(Draft(kind: kind, title: title, updated: Date(), training: training, finished: recording)) }
        catch { notice = "Der Zwischenstand ließ sich nicht sichern: \(error.localizedDescription)" }
    }
    private func clearDraft() { try? draftFile.save(nil) }
    private func play(_ haptic: WKHapticType) { WKInterfaceDevice.current().play(haptic) }

    #if DEBUG
    /// Stellt einen Zustand ohne Messung her, damit die CI ihn fotografieren kann.
    func show(_ phase: Phase, kind: WorkoutKind, title: String, started: Date?, reading: Reading, training: StrengthSession?) {
        self.kind = kind; self.title = title; self.started = started; self.reading = reading; self.training = training; self.phase = phase
        isMeasuring = phase == .active
        awaitRest()
    }
    #endif
}
