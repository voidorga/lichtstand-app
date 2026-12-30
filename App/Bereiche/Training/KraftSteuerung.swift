import Foundation
import LichtstandKit
import Observation
import UserNotifications

/// Lokale Mitteilung am Ende der Pause. Ist das Training sichtbar, übernimmt das haptische Signal.
@MainActor
enum KraftMitteilung {
    nonisolated static let identifier = "training.pause"
    static var isTrainingVisible = false

    /// Ergibt `false`, wenn keine Mitteilung kommt, weil der Nutzer sie abgelehnt oder iOS sie nicht angenommen hat.
    /// Ohne `async`: Ein `cancel` danach gilt auch dann, wenn hier noch nichts gestellt ist.
    static func schedule(at end: Date, text: String, playsSound: Bool) -> Task<Bool, Never> {
        Mitteilungsdienst.run(.rest) { turn in
            guard await Mitteilungsdienst.requestPermission() else { return false }
            let seconds = end.timeIntervalSinceNow
            guard seconds > 1 else { return true }
            let content = UNMutableNotificationContent()
            content.title = "Pause vorbei"
            content.body = text
            content.sound = playsSound ? .default : nil
            content.interruptionLevel = .active
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            return await Mitteilungsdienst.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger), turn)
        }
    }
    static func cancel() { Mitteilungsdienst.removePending([identifier], Mitteilungsdienst.begin(.rest)) }
}

/// Bedient ein laufendes Krafttraining: Mitteilung, Anzeige, Sicherung. Was ein Haken oder die Pause bewirkt, steht in `Satzablauf.swift`.
@MainActor @Observable
final class KraftSteuerung {
    private(set) var session: StrengthSession
    private(set) var restEndedCount = 0
    /// Jeder umgelegte Haken.
    private(set) var checkedCount = 0
    /// Jeder Haken, dem noch Wiederholungen fehlten.
    private(set) var refusedCount = 0
    private(set) var notificationsDenied = false
    /// Zählt nur Pausen, deren Ende die App rechtzeitig mitbekam. Nach der Rückkehr aus dem Hintergrund kam schon die Mitteilung, dann bleibt es still.
    private(set) var restSoundCount = 0
    /// Kurzer Hinweis über der Leiste, z. B. zum Supersatz.
    private(set) var hint: String?
    private(set) var lastSets: [String: [StrengthSet]] = [:]
    /// Alles, was je Übung vor diesem Training geschafft war, für den Rekord.
    @ObservationIgnored private var earlier: [String: [StrengthSet]] = [:]

    @ObservationIgnored private var model: AppModel?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var displayTask: Task<Void, Never>?
    @ObservationIgnored private var isClosed = false
    /// Geänderte Sätze, wie sie vorher geplant waren. Danach richtet sich, welche beim Ausfüllen mitgehen.
    @ObservationIgnored private var planned: [UUID: StrengthSet] = [:]
    /// Was vor dem Umschalten zwischen Wiederholungen und Dauer dastand, damit es beim Zurückschalten wiederkommt.
    @ObservationIgnored private var switched: [UUID: StrengthSet] = [:]

    init(session: StrengthSession) { self.session = session }

    func attach(_ model: AppModel) {
        guard self.model == nil else { return }
        self.model = model
        // Der gesicherte Stand ist neuer als eine übergebene Kopie.
        if let stored = model.data.sessions.first(where: { $0.id == session.id && $0.end == nil }) { session = stored }
        for block in session.blocks { loadLast(block.exerciseID) }
        for i in session.blocks.indices where model.exercise(session.blocks[i].exerciseID)?.isTimed == true { session.blocks[i].countHoldsByTime() }
        session.recover(at: Date())
        if let rest = session.restToAwait(at: Date()) { waitForRest(rest) }
        saveNow()
        KraftAnzeige.start(session, stand: stand)
    }

    // MARK: Lesen

    /// Zum Anzeigen, auch angehalten. Worauf gewartet und was gemeldet wird, sagt `restToAwait`.
    var rest: SetRest? { session.rest }
    var doneSets: Int { session.blocks.flatMap(\.sets).filter(\.done).count }
    var openSets: Int { session.blocks.flatMap(\.sets).filter { !$0.done }.count }
    func block(_ id: UUID) -> ExerciseBlock? { session.blocks.first { $0.id == id } }

    /// Vorschlag für das Ende: jetzt, oder der letzte Satz, wenn der lange her ist.
    var suggestedEnd: Date { session.suggestedEnd(at: Date()) }

    var isPaused: Bool { if case .paused = session.phase(at: Date()) { return true } else { return false } }
    /// Was die Seite zeigt. Eine Pause gilt, bis ihr Ende verarbeitet ist: So wechseln Leiste, Kapsel und Grund im selben Moment.
    enum Stage { case ready, working, resting, paused, allDone }
    var stage: Stage {
        if isPaused { return .paused }
        if session.runningSet != nil { return .working }
        if session.rest != nil { return .resting }
        return session.upcoming == nil ? .allDone : .ready
    }
    /// Der Satz, der läuft, sonst der, der als Nächstes dran ist. Fehlt, wenn alle erledigt sind.
    var current: StrengthSet? {
        if let running = session.runningSet { return set(running.setID) }
        return session.upcoming.map { session.blocks[$0.block].sets[$0.set] }
    }
    /// Beginn für die laufende Anzeige, alle Uhren der Seite springen im selben Takt.
    var clockStart: Date { session.start }
    /// Dauer ohne die Unterbrechungen. Der kleine Zuschlag gleicht Rundungsfehler aus, sonst spränge die Uhr ab und zu um zwei Sekunden.
    func activeSeconds(at now: Date) -> Int { Int(session.activeSeconds(from: session.start, to: now) + 0.05) }
    /// So lange läuft der begonnene Satz schon.
    func workingSeconds(at now: Date) -> Int { session.runningSet.map { Int(session.activeSeconds(from: $0.start, to: now) + 0.05) } ?? 0 }
    /// Der Satz, der den bisherigen Bestwert dieser Übung schlägt.
    func record(of exerciseID: String) -> UUID? {
        StrengthMath.record(in: TrainingSets.counted(session.blocks, exerciseID: exerciseID), since: earlier[exerciseID] ?? [])?.setID
    }
    func set(_ id: UUID) -> StrengthSet? { session.blocks.block(containing: id)?.sets.first { $0.id == id } }

    // MARK: Ändern

    func edit(_ change: (inout StrengthSession) -> Void) {
        let before = session.blocks
        change(&session)
        remember(before)
        if before != session.blocks { hint = nil }
        scheduleSave()
        refreshDisplay()
    }
    private func remember(_ before: [ExerciseBlock]) {
        guard before != session.blocks else { return }
        let old = Dictionary(before.flatMap(\.sets).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for set in session.blocks.flatMap(\.sets) where !set.done && planned[set.id] == nil {
            if let was = old[set.id], was.weightKg != set.weightKg || was.reps != set.reps { planned[set.id] = was }
        }
    }
    func change(_ set: StrengthSet) {
        edit { session in
            for b in session.blocks.indices { if let s = session.blocks[b].sets.firstIndex(where: { $0.id == set.id }) { session.blocks[b].sets[s] = set } }
        }
    }
    func removeSet(_ id: UUID) { edit { session in for b in session.blocks.indices { session.blocks[b].sets.removeAll { $0.id == id } } } }

    /// Nach Zeit oder nach Wiederholungen, für diesen und die folgenden offenen Sätze der Übung.
    func count(byTime: Bool, from id: UUID) {
        guard let block = session.blocks.block(containing: id), let i = session.blocks.firstIndex(where: { $0.id == block.id }) else { return }
        for set in block.sets where set.isTimed != byTime {
            var known = switched[set.id] ?? set
            if set.isTimed { known.seconds = set.seconds } else { known.reps = set.reps }
            switched[set.id] = known
        }
        let known = switched
        edit { $0.blocks[i].count(byTime: byTime, from: id, earlier: known) }
    }

    func add(_ exercises: [Exercise]) {
        guard let model else { return }
        let blocks = exercises.map { model.newBlock(for: $0) }
        for exercise in exercises { loadLast(exercise.id) }
        edit { $0.blocks.append(contentsOf: blocks) }
    }

    /// Erledigte Sätze bleiben bei der alten Übung; die neue übernimmt nur, was noch offen war.
    func replaceExercise(in id: UUID, with exercise: Exercise) {
        guard let model, let i = session.blocks.firstIndex(where: { $0.id == id }), session.blocks[i].exerciseID != exercise.id else { return }
        loadLast(exercise.id)
        var fresh = model.newBlock(for: exercise)
        fresh.supersetGroup = session.blocks[i].supersetGroup
        let done = session.blocks[i].sets.filter(\.done)
        edit { session in
            if done.isEmpty { session.blocks[i] = fresh } else {
                session.blocks[i].sets = done
                session.blocks[i].supersetGroup = nil
                session.blocks.insert(fresh, at: i + 1)
            }
            session.blocks.normalizeSupersets()
        }
    }

    // MARK: Satz

    /// Play. Ein angehaltenes Training läuft dabei weiter.
    func start(_ setID: UUID) {
        step { $0.startSet(setID, at: Date()) }
        hint = nil; checkedCount += 1
    }

    /// Haken am laufenden Satz. Fehlen die Wiederholungen, bleibt er offen, und das Feld dafür kommt zurück.
    func finishSet() -> SatzFeld? {
        guard let running = session.runningSet, let current = set(running.setID) else { return nil }
        let timed = current.isTimed, id = running.setID
        let fills = model?.data.settings.strength.fillsSets == true, plan = planned[id]
        var result = StrengthSession.CheckResult.missing
        // Wurde die Übung mitten im Training auf „Nur Wdh.“ umgestellt, ist das Gewicht nicht mehr zu sehen und zählt auch nicht.
        let exercise = session.blocks.block(containing: id).flatMap { model?.exercise($0.exerciseID) }
        step {
            if let i = $0.blocks.firstIndex(where: { $0.sets.contains { $0.id == id } }) { $0.blocks[i] = $0.blocks[i].fitted(to: exercise) }
            result = $0.finishSet(isTimed: timed, at: Date())
            if case .done = result, fills, let plan { $0.fillOpenSets(after: id, planned: plan) }
        }
        switch result {
        case .done(let next): hint = text(for: next); checkedCount += 1; planned[id] = nil
        case .needsAmount:
            hint = "Trag zuerst die Wiederholungen ein."
            refusedCount += 1
            return SatzFeld(setID: id, part: .amount)
        case .reopened, .missing: break
        }
        return nil
    }

    func reopen(_ setID: UUID) {
        step { $0.reopen(setID, at: Date()) }
        hint = nil; checkedCount += 1
    }

    func skip(_ blockID: UUID) { step { $0.skip(blockID, at: Date()) }; hint = nil }
    func canSkip(_ blockID: UUID) -> Bool { session.setAfterSkipping(blockID) != nil }

    func pause() { step { $0.pauseTraining(at: Date()) } }
    func resume() { step { $0.resumeTraining(at: Date()) } }

    private func text(for next: StrengthSession.NextStep) -> String? {
        switch next {
        case .partner(let index): "Ohne Pause weiter: \(model?.exerciseName(session.blocks[index].exerciseID) ?? "nächste Übung")"
        case .dropSet: "Dropsatz: Gewicht runter, ohne Pause weiter."
        case .rest, .ready, .allDone: nil
        }
    }

    // MARK: Pause

    private var nextText: String {
        guard let next = session.upcoming else { return "Weiter geht's." }
        let block = session.blocks[next.block]
        return "Weiter mit \(model?.exerciseName(block.exerciseID) ?? "der nächsten Übung"), \(block.sets.title(of: block.sets[next.set]))."
    }

    func extendRest(by seconds: TimeInterval) { step { $0.adjustRest(by: seconds, at: Date()) } }
    func changeRest(after setID: UUID, to seconds: Int) { step { $0.changeRest(after: setID, to: seconds, at: Date()) } }
    func changeRest(ofBlock id: UUID, to seconds: Int) { step { $0.changeRest(ofBlock: id, to: seconds, at: Date()) } }

    /// Ein Schritt im Ablauf. Anders als beim Tippen in ein Feld wird sofort gesichert, damit ein Absturz höchstens den laufenden Moment kostet.
    private func step(_ change: (inout StrengthSession) -> Void) {
        let before = session, now = Date()
        change(&session)
        guard session != before else { return }
        // Auch Anhalten und Fortsetzen zählen dazu, obwohl die Pause selbst dabei stehen bleibt.
        if session.restToAwait(at: now) != before.restToAwait(at: now) { restChanged() }
        saveNow()
        refreshDisplay()
    }

    /// Der Ton wurde an- oder ausgeschaltet: Die schon gestellte Mitteilung soll es wissen.
    func soundChanged() { if session.restToAwait(at: Date()) != nil { restChanged() } }

    /// Mitteilung und Warten folgen der Pause.
    private func restChanged() {
        restTask?.cancel(); noticeTask?.cancel()
        KraftMitteilung.cancel()
        guard let rest = session.restToAwait(at: Date()) else { return }
        waitForRest(rest)
        let notice = KraftMitteilung.schedule(at: rest.end, text: nextText, playsSound: model?.data.settings.strength.playsSound ?? true)
        noticeTask = Task { [weak self] in
            let isPlanned = await notice.value
            if !Task.isCancelled { self?.notificationsDenied = !isPlanned }
        }
    }

    private func waitForRest(_ rest: SetRest) {
        restTask?.cancel()
        restTask = Task { [weak self] in
            await Kurzmeldung.wait(.seconds(rest.remaining(at: Date())))
            guard !Task.isCancelled, let self, self.rest == rest else { return }
            // Nicht über `step`: Die Mitteilung kommt in diesem Moment und darf nicht mehr zurückgezogen werden.
            self.session.endRest()
            self.saveNow()
            self.restEndedCount += 1
            if Date().timeIntervalSince(rest.end) < 2 { self.restSoundCount += 1 }
            self.refreshDisplay()
        }
    }

    // MARK: Live-Aktivität

    private var stand: KraftStand {
        var stand = KraftStand(doneSets: doneSets, totalSets: doneSets + openSets)
        if let next = session.upcoming {
            let block = session.blocks[next.block]
            stand.exercise = model?.exerciseName(block.exerciseID)
            stand.set = next.set + 1; stand.sets = block.sets.count
        }
        if let rest = session.restToAwait(at: Date()) { stand.restStart = rest.end.addingTimeInterval(-rest.total); stand.restEnd = rest.end }
        return stand
    }

    /// Fasst zusammen, was in einem Zug passiert: Abhaken und Pausenbeginn ergeben eine Aktualisierung.
    private func refreshDisplay() {
        displayTask?.cancel()
        displayTask = Task { [weak self] in
            guard !Task.isCancelled, let self, !self.isClosed, self.model != nil else { return }
            KraftAnzeige.update(self.session.id, stand: self.stand)
        }
    }

    // MARK: Sichern und beenden

    private func loadLast(_ exerciseID: String) {
        guard lastSets[exerciseID] == nil, let model else { return }
        lastSets[exerciseID] = model.progress(exerciseID).lastSets
        earlier[exerciseID] = model.finishedSessions.filter { $0.id != session.id && $0.start < session.start }.flatMap { TrainingSets.counted($0.blocks, exerciseID: exerciseID) }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Sichert die offene Einheit sofort, z. B. beim Wechsel in den Hintergrund.
    func saveNow() {
        saveTask?.cancel()
        guard !isClosed, let model else { return }
        let current = session
        model.update(\.sessions, recompute: false) { list in
            if let i = list.firstIndex(where: { $0.id == current.id }) { list[i] = current } else { list.append(current) }
        }
    }

    /// Die Einheit, wie sie gespeichert würde: nur erledigte Sätze.
    func result(end: Date, effort: Double?, note: String) -> StrengthSession {
        var done = session
        for i in done.blocks.indices { done.blocks[i].sets.removeAll { !$0.done } }
        done.blocks.removeAll { $0.sets.isEmpty }
        done.blocks.normalizeSupersets()
        done.close(at: end); done.effort = effort; done.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let reflection = (session.reflection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        done.reflection = reflection.isEmpty ? nil : reflection
        return done
    }

    func finish(_ done: StrengthSession) {
        guard let model, !isClosed else { return }
        close()
        if let plan = session.live?.planID, let unit = session.live?.unitID { model.setUnit(unit, in: plan, done: true) }
        Task { await model.finishSession(done) }
    }

    func discard() {
        guard let model, !isClosed else { return }
        close()
        let id = session.id
        model.update(\.sessions, recompute: false) { $0.removeAll { $0.id == id } }
    }

    private func close() {
        isClosed = true
        saveTask?.cancel(); displayTask?.cancel()
        restTask?.cancel(); noticeTask?.cancel()
        KraftMitteilung.cancel()
        session.endRest()
        KraftAnzeige.end(except: nil)
    }
}
