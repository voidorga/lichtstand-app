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
    static func schedule(at end: Date, text: String) -> Task<Bool, Never> {
        Mitteilungsdienst.run(.rest) { turn in
            guard await Mitteilungsdienst.requestPermission() else { return false }
            let seconds = end.timeIntervalSinceNow
            guard seconds > 1 else { return true }
            let content = UNMutableNotificationContent()
            content.title = "Pause vorbei"
            content.body = text
            content.sound = .default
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
    /// Kurzer Hinweis unter den Übungen, z. B. zum Supersatz.
    private(set) var hint: String?
    private(set) var lastSets: [String: [StrengthSet]] = [:]

    @ObservationIgnored private var model: AppModel?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var displayTask: Task<Void, Never>?
    @ObservationIgnored private var isClosed = false

    init(session: StrengthSession) { self.session = session }

    func attach(_ model: AppModel) {
        guard self.model == nil else { return }
        self.model = model
        // Der gesicherte Stand ist neuer als eine übergebene Kopie.
        if let stored = model.data.sessions.first(where: { $0.id == session.id && $0.end == nil }) { session = stored }
        for block in session.blocks { loadLast(block.exerciseID) }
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

    // MARK: Ändern

    func edit(_ change: (inout StrengthSession) -> Void) {
        change(&session)
        scheduleSave()
        refreshDisplay()
    }
    func replace(_ block: ExerciseBlock) {
        edit { if let i = $0.blocks.firstIndex(where: { $0.id == block.id }) { $0.blocks[i] = block } }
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

    enum CheckResult { case done, reopened, needsAmount(SatzFeld) }

    /// Satz abhaken oder wieder öffnen. Ohne Wiederholungen oder Sekunden wird nicht abgehakt.
    func toggle(_ setID: UUID, in blockID: UUID) -> CheckResult {
        guard let block = self.block(blockID) else { return .reopened }
        let timed = TrainingSets.isTimed(block, model?.exercise(block.exerciseID))
        var result = StrengthSession.CheckResult.missing
        step { result = $0.check(setID, isTimed: timed, at: Date()) }
        switch result {
        case .done(let next): hint = text(for: next); checkedCount += 1; return .done
        case .reopened: checkedCount += 1; return .reopened
        case .missing: return .reopened
        case .needsAmount:
            hint = timed ? "Trag zuerst die Sekunden ein." : "Trag zuerst die Wiederholungen ein."
            refusedCount += 1
            return .needsAmount(SatzFeld(setID: setID, part: .amount))
        }
    }

    private func text(for next: StrengthSession.NextStep) -> String? {
        switch next {
        case .allDone: "Alle Sätze sind erledigt."
        case .partner(let index): "Ohne Pause weiter: \(model?.exerciseName(session.blocks[index].exerciseID) ?? "nächste Übung")"
        case .dropSet: "Reduktionssatz: Gewicht runter, ohne Pause weiter."
        case .rest, .ready: nil
        }
    }

    // MARK: Pause

    private var nextText: String {
        guard let next = session.nextSet(after: session.live?.lastSetID) else { return "Weiter geht's." }
        return "Weiter mit \(model?.exerciseName(session.blocks[next.block].exerciseID) ?? "der nächsten Übung"), Satz \(next.set + 1)."
    }

    func extendRest(by seconds: TimeInterval) { step { $0.adjustRest(by: seconds, at: Date()) } }
    func stopRest() { step { $0.endRest() } }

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

    /// Mitteilung und Warten folgen der Pause.
    private func restChanged() {
        restTask?.cancel(); noticeTask?.cancel()
        KraftMitteilung.cancel()
        guard let rest = session.restToAwait(at: Date()) else { return }
        waitForRest(rest)
        let notice = KraftMitteilung.schedule(at: rest.end, text: nextText)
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
            self.refreshDisplay()
        }
    }

    // MARK: Live-Aktivität

    private var stand: KraftStand {
        var stand = KraftStand(doneSets: doneSets, totalSets: doneSets + openSets)
        if let next = session.nextSet(after: session.live?.lastSetID) {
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
