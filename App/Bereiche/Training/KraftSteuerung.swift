import Foundation
import LichtstandKit
import LichtstandUI
import Observation
import SwiftUI
import UIKit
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

/// Knopf für Play und Haken: der in der Leiste, der eines Satzes oder der in der Live-Aktivität.
enum SatzKnopf: Hashable { case bar, set(UUID), save, activity }

/// Wo jemand auf Play oder Haken getippt hat: in der großen Leiste, in der kleinen oder am Satz selbst.
enum KraftOrt: Equatable { case bar, small, set(UUID) }

/// Haptik zu einem angenommenen Tipp. `number` zählt mit, damit auch zweimal dasselbe spielt.
struct KraftWirkung: Equatable { let place: KraftOrt, haptic: Haptic, number: Int }

extension View {
    /// An den Knopf für Play und Haken, dessen Stil selbst still ist: Erst die Steuerung weiß, ob es ein Haken, ein Rekord oder eine fehlende Angabe ist.
    /// Der gesperrte zweite Tipp eines Doppeltipps bewirkt nichts und spielt deshalb auch nichts.
    func haptic(at place: KraftOrt, of control: KraftSteuerung) -> some View {
        onChange(of: control.feedback) { _, new in if let new, new.place == place { new.haptic.play() } }
    }
}

/// Ein gesichertes Training und was der Abschluss dazu zeigt. Gerechnet wird einmal beim Sichern, danach zählt es selbst zu den früheren.
struct KraftFertig {
    /// `full`: mit allem, was offen blieb. Nur damit lässt sich die Routine vergleichen.
    var session: StrengthSession
    let full: StrengthSession, records: [KraftBestwert]
    var load: (score: Int, level: StrengthMath.LoadLevel)?
    /// „Woche 3“, wenn das Training aus einem Plan stammt.
    let week: String?
}

/// Ein Satz, der bei seiner Übung einen oder mehrere Rekorde hält.
struct KraftBestwert: Identifiable {
    let exerciseID: String, set: StrengthSet, values: [StrengthRecord.Value]
    /// Die Rekorde der Übung verteilen sich auf mehrere Sätze: Dann steht dabei, worin dieser der beste ist.
    let isOneOfMany: Bool
    var id: UUID { self.set.id }
}

/// Bedient ein laufendes Krafttraining: Mitteilung, Anzeige, Sicherung. Was ein Haken oder die Pause bewirkt, steht in `Satzablauf.swift`.
@MainActor @Observable
final class KraftSteuerung {
    /// Dieselbe Kennung wie das Training. Wer nur sie braucht, zeichnet sich nicht bei jedem Haken neu.
    nonisolated let id: UUID
    private(set) var session: StrengthSession
    private(set) var restEndedCount = 0
    /// Jeder Haken in der App, der einen Rekord brachte.
    private(set) var recordCount = 0
    /// Was der letzte angenommene Tipp auf Play oder Haken bewirkt hat. Gespielt wird es an genau diesem Knopf, siehe `haptic(at:of:)`.
    private(set) var feedback: KraftWirkung?
    private(set) var notificationsDenied = false
    /// Zählt nur Pausen, deren Ende die App rechtzeitig mitbekam. Nach der Rückkehr aus dem Hintergrund kam schon die Mitteilung, dann bleibt es still.
    private(set) var restSoundCount = 0
    /// Kurzer Hinweis über der Leiste, z. B. zum Supersatz.
    private(set) var hint: String?
    private(set) var lastSets: [String: [StrengthSet]] = [:]
    /// Das Training ist gesichert, die Seite zeigt den Abschluss.
    private(set) var finished: KraftFertig?
    /// Alles, was je Übung vor diesem Training geschafft war, für den Rekord.
    @ObservationIgnored private var earlier: [String: [StrengthSet]] = [:]

    @ObservationIgnored private var model: AppModel?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    /// Wartet auf weitere Änderungen, bevor der Stand zu iOS geht. `nil`: Es wartet keiner.
    @ObservationIgnored private var displayTask: Task<Void, Never>?
    /// Beendet, verworfen oder verlassen. Danach sichert nichts mehr.
    @ObservationIgnored private(set) var isClosed = false
    /// Die kleine Leiste verschwindet sofort, das Sichern im Abschluss dauert einen Moment länger.
    @ObservationIgnored private var closed: () -> Void = {}
    /// Hier fehlte beim Haken in der kleinen Leiste die Menge. Die Trainingsseite öffnet das Feld, sobald sie zu sehen ist.
    @ObservationIgnored var missingField: SatzFeld?
    /// Zählt Tipps in der Live-Aktivität, die zu diesem Feld führen. So merkt es auch eine Seite, die schon offen ist.
    private(set) var fieldRequests = 0
    /// Angefangene Notizen, deren Blatt ein anderes verdrängt hat. Nur im Speicher, mit dem Training sind sie weg.
    @ObservationIgnored var noteDrafts = NoteDrafts<KraftNotiz>()
    /// Die gewählte Anstrengung, solange der Abschluss noch nicht gesichert ist.
    @ObservationIgnored var keptEffort: Int?
    /// Der Satz, dessen Rekord noch nicht zu sehen war.
    @ObservationIgnored private var freshRecord: UUID?
    @ObservationIgnored private let taps = TapGuard<SatzKnopf>()
    /// Der letzte Puls, solange er aktuell ist. Das iPhone misst selbst keinen, er kommt aus der Trainingssitzung der Uhr.
    private(set) var pulse: TrainingPulse?
    /// Ob es ein Gerät gibt, das einen Puls liefert. Solange nicht, fehlt auch der Schalter dafür in den Einstellungen.
    static var hasPulseSource: Bool {
        #if DEBUG
        if Pruefansicht.hasPulse { return true }
        #endif
        return PhoneLink.shared.watch == .ok
    }
    /// Der Tipp kam aus der Live-Aktivität. Die Seite dahinter spürte ihn sonst nach, sobald sie wieder zu sehen ist.
    @ObservationIgnored private var isRemote = false
    @ObservationIgnored private var pulseTask: Task<Void, Never>?
    /// iOS hat die Live-Aktivität abgelehnt.
    @ObservationIgnored private var missesActivity = false

    init(session: StrengthSession) { id = session.id; self.session = session }

    func attach(_ model: AppModel, closed: @escaping () -> Void = {}) {
        guard self.model == nil else { return }
        self.model = model; self.closed = closed
        // Der gesicherte Stand ist neuer als eine übergebene Kopie.
        if let stored = model.data.sessions.first(where: { $0.id == session.id && $0.end == nil }) { session = stored }
        for block in session.blocks { loadLast(block.exerciseID) }
        for i in session.blocks.indices where model.exercise(session.blocks[i].exerciseID)?.isTimed == true { session.blocks[i].countHoldsByTime() }
        session.recover(at: Date())
        // Auch die Mitteilung neu: Nach einem Wechsel der Daten gibt es sie nicht mehr. Ist die Pause vorbei, steht vielleicht noch der Rückfall von vor dem Neustart.
        restChanged()
        saveNow()
        #if DEBUG
        if Pruefansicht.hasPulse { playPulse() }
        #endif
        refreshDisplay()
    }
    /// Erst mit der Trainingsseite beginnt eine Live-Aktivität. Nach einem Neustart steht zuerst nur die kleine Leiste da, dort geht höchstens eine vorhandene weiter.
    func showActivity() { if !isClosed, model != nil { missesActivity = !KraftAnzeige.start(session, stand: stand) } }
    /// Auf der Uhr begonnen, während diese App im Hintergrund war: Dort lässt iOS keine neue Live-Aktivität zu, sie kommt beim nächsten Öffnen.
    func retryActivity() { if missesActivity { showActivity() } }

    // MARK: Lesen

    /// Zum Anzeigen, auch angehalten. Worauf gewartet und was gemeldet wird, sagt `restToAwait`.
    var rest: SetRest? { session.rest }
    var doneSets: Int { session.blocks.flatMap(\.sets).filter(\.done).count }
    var openSets: Int { session.blocks.flatMap(\.sets).filter { !$0.done }.count }
    func block(_ id: UUID) -> ExerciseBlock? { session.blocks.first { $0.id == id } }

    /// Vorschlag für das Ende: jetzt, oder der letzte Satz, wenn der lange her ist.
    var suggestedEnd: Date { session.suggestedEnd(at: Date()) }

    var isPaused: Bool { stage == .paused }
    typealias Stage = StrengthSession.Stage
    /// Was die Seite zeigt.
    var stage: Stage { session.stage(at: Date()) }
    /// Der Satz, der läuft, sonst der, der als Nächstes dran ist. Fehlt, wenn alle erledigt sind.
    var current: StrengthSet? { session.currentSetID.flatMap { set($0) } }
    /// Beginn für die laufende Anzeige, alle Uhren der Seite springen im selben Takt.
    var clockStart: Date { session.start }
    /// Dauer ohne die Unterbrechungen.
    func activeSeconds(at now: Date) -> Int { session.wholeSeconds(since: session.start, at: now) }
    /// So lange läuft der begonnene Satz schon.
    func workingSeconds(at now: Date) -> Int { session.runningSet.map { session.wholeSeconds(since: $0.start, at: now) } ?? 0 }
    /// Die Sätze, die einen bisherigen Bestwert dieser Übung schlagen.
    func recordSets(of exerciseID: String) -> Set<UUID> { Set(records(of: exerciseID).map(\.setID)) }
    private func records(of exerciseID: String) -> [StrengthRecord] {
        StrengthMath.records(in: TrainingSets.counted(session.blocks, exerciseID: exerciseID), since: earlier[exerciseID] ?? [])
    }
    /// Einmal nach dem Haken: Dann springt „Neuer Rekord“ auf, beim Zurückrollen nicht noch einmal.
    func takeFreshRecord(_ id: UUID) -> Bool {
        guard freshRecord == id else { return false }
        freshRecord = nil
        return true
    }
    func set(_ id: UUID) -> StrengthSet? { session.blocks.block(containing: id)?.sets.first { $0.id == id } }

    // MARK: Tippen

    /// Ob ein Tipp auf Play oder Haken zählt. Der zweite eines Doppeltipps auf denselben Knopf tut es nicht, dort steht schon der nächste Schritt.
    func accepts(_ button: SatzKnopf) -> Bool { taps.accepts(button) }
    /// Nach einem Tipp in einer Zeile rollt die Seite erst, wenn ein zweiter nicht mehr zählt. Sonst träfe er den Knopf, der gerade unter dem Finger ankommt.
    func rowSettled() async { if case .set? = taps.last { await taps.settled() } }
    /// Nach „Training sichern“ stehen dort die Knöpfe des Abschlusses.
    func saveSettled() async { if taps.last == .save { await taps.settled() } }

    // MARK: Ändern

    func edit(_ change: (inout StrengthSession) -> Void) {
        let before = session.blocks
        apply { $0.edit(change) }
        if before != session.blocks { hint = nil }
        scheduleSave()
        refreshDisplay()
    }
    /// Jede Änderung der Person geht hier durch. Danach passt die Mitteilung zur Pause und zum Satz danach, auch wenn der beim Löschen, Tauschen oder Sortieren wechselt.
    private func apply(_ change: (inout StrengthSession) -> Void) {
        let before = session, now = Date(), isStep = session.step(by: .phone, at: now, change)
        if isStep { KraftUhr.shared.changed(id) }
        // Auch Anhalten und Fortsetzen zählen dazu, obwohl die Pause selbst dabei stehen bleibt.
        if session.restNotice(at: now) != before.restNotice(at: now) { restChanged() } else if isStep { dropBackup(at: now) }
    }
    func change(_ set: StrengthSet) {
        edit { session in
            for b in session.blocks.indices { if let s = session.blocks[b].sets.firstIndex(where: { $0.id == set.id }) { session.blocks[b].sets[s] = set } }
        }
    }
    func removeSet(_ id: UUID) { edit { session in for b in session.blocks.indices { session.blocks[b].sets.removeAll { $0.id == id } } } }

    /// Nach Zeit oder nach Wiederholungen, für diesen und die folgenden offenen Sätze der Übung.
    func count(byTime: Bool, from id: UUID) {
        edit { $0.count(byTime: byTime, from: id) }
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
        // In einem Zug: Dazwischen wäre womöglich nichts mehr offen, und die Pause endete.
        var blocks = session.blocks
        if done.isEmpty { blocks[i] = fresh } else {
            blocks[i].sets = done
            blocks[i].supersetGroup = nil
            blocks.insert(fresh, at: i + 1)
        }
        blocks.normalizeSupersets()
        edit { $0.blocks = blocks }
    }

    // MARK: Satz

    /// Play. Ein angehaltenes Training läuft dabei weiter.
    func start(_ setID: UUID, at place: KraftOrt? = nil) {
        step { $0.startSet(setID, at: Date()) }
        hint = nil
        feel(.toggle, at: place)
    }

    /// Haken am laufenden Satz. Fehlen die Wiederholungen, bleibt er offen, und das Feld dafür kommt zurück.
    func finishSet(at place: KraftOrt? = nil) -> SatzFeld? {
        guard let running = session.runningSet, let current = set(running.setID) else { return nil }
        let fills = model?.data.settings.strength.fillsSets == true
        var result = StrengthSession.CheckResult.missing
        // Wurde die Übung mitten im Training auf „Nur Wdh.“ umgestellt, ist das Gewicht nicht mehr zu sehen und zählt auch nicht.
        let exercise = session.blocks.block(containing: running.setID).flatMap { model?.exercise($0.exerciseID) }
        step { session in
            if let i = session.blocks.firstIndex(where: { $0.sets.contains { $0.id == running.setID } }) { session.blocks[i] = session.blocks[i].fitted(to: exercise) }
            result = session.finishSet(isTimed: current.isTimed, fills: fills, at: Date())
        }
        switch result {
        case .done(let next):
            hint = text(for: next)
            let exerciseID = session.blocks.block(containing: running.setID)?.exerciseID
            if let exerciseID, recordSets(of: exerciseID).contains(running.setID) {
                freshRecord = running.setID
                if !isRemote { recordCount += 1 }
                feel(.success, at: place)
            } else { feel(.toggle, at: place) }
        case .needsAmount:
            hint = "Trag zuerst die Wiederholungen ein."
            feel(.warning, at: place)
            return SatzFeld(setID: running.setID, part: .amount)
        case .reopened, .missing: break
        }
        return nil
    }

    func reopen(_ setID: UUID, at place: KraftOrt) {
        step { $0.reopen(setID, at: Date()) }
        hint = nil; feel(.toggle, at: place)
    }

    /// Ohne Ort kam der Tipp vom Sperrbildschirm, dort spielt iOS.
    func feel(_ haptic: Haptic, at place: KraftOrt?) { if let place { feedback = KraftWirkung(place: place, haptic: haptic, number: (feedback?.number ?? 0) + 1) } }

    func skip(_ blockID: UUID) { step { $0.skip(blockID, at: Date()) }; hint = nil }
    func canSkip(_ blockID: UUID) -> Bool { session.setAfterSkipping(blockID) != nil }

    func pause() { step { $0.pauseTraining(at: Date()) } }
    /// `place` nur am Knopf in einer Leiste. Alle anderen Knöpfe bringen ihre Haptik selbst mit.
    func resume(at place: KraftOrt? = nil) { step { $0.resumeTraining(at: Date()) }; feel(.toggle, at: place) }

    private func text(for next: StrengthSession.NextStep) -> String? {
        switch next {
        case .partner(let index): "Ohne Pause weiter: \(model?.exerciseName(session.blocks[index].exerciseID) ?? "nächste Übung")"
        case .dropSet: "Dropsatz: Gewicht runter, ohne Pause weiter."
        case .rest, .ready, .allDone: nil
        }
    }

    // MARK: Live-Aktivität

    /// Ein Tipp auf dem Sperrbildschirm oder in der Dynamic Island. Er zählt nur, wenn er zu dem passt, was gerade läuft, und nach einem Schritt
    /// zählt der zweite eines Doppeltipps auf keinem Knopf: Dort steht dann schon der nächste. −15 und +15 zählen dagegen jedes Mal.
    func press(_ button: KraftKnopf) {
        guard !isClosed, session.allows(button, at: Date()), taps.last != .activity else { return }
        if !button.isShift, !accepts(.activity) { return }
        isRemote = true; defer { isRemote = false }
        switch button {
        case .start(let id): start(id)
        // Die Anzeige bietet den Haken nur mit Wiederholungen an. Fehlen sie doch, öffnet die Seite beim nächsten Mal das Feld.
        case .finish: missingField = finishSet()
        case .resume: resume()
        case .longer: extendRest(by: 15)
        case .shorter: extendRest(by: -15)
        }
    }
    /// Der Tipp auf „Wiederholungen eintragen“ in der Live-Aktivität: Die Seite öffnet sich gleich mit dem Feld.
    func askForAmount() {
        guard let running = session.runningSet, set(running.setID)?.done == false else { return }
        missingField = SatzFeld(setID: running.setID, part: .amount); fieldRequests += 1
    }

    /// Ein neuer Messwert. Kommt keiner mehr nach, verschwindet er von selbst, statt als alter Wert stehen zu bleiben.
    func receive(_ pulse: TrainingPulse) {
        guard !isClosed, pulse.end > Date() else { return }
        self.pulse = pulse
        pulseTask?.cancel()
        pulseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(pulse.end.timeIntervalSinceNow))
            guard !Task.isCancelled, let self else { return }
            self.pulse = nil
            self.refreshDisplay()
        }
        refreshDisplay()
    }
    #if DEBUG
    /// Eine gedachte Uhr für die Bedientests. Sie misst weiter, sonst verschwände der Puls wie bei einer echten nach 30 Sekunden.
    func playPulse() {
        Task { [weak self] in
            while let self, !self.isClosed {
                if let pulse = TrainingPulse(bpm: 131, measuredAt: Date()) { self.receive(pulse) }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }
    #endif

    // MARK: Pause

    private var nextText: String {
        session.restText { block, set in (exercise: model?.exerciseName(block.exerciseID) ?? "der nächsten Übung", title: block.sets.title(of: set)) }
    }

    func extendRest(by seconds: TimeInterval) { step { $0.adjustRest(by: seconds, at: Date()) } }
    func changeRest(after setID: UUID, to seconds: Int) { step { $0.changeRest(after: setID, to: seconds, at: Date()) } }
    func changeRest(ofBlock id: UUID, to seconds: Int) { step { $0.changeRest(ofBlock: id, to: seconds, at: Date()) } }

    /// Ein Schritt im Ablauf. Anders als beim Tippen in ein Feld wird sofort gesichert, damit ein Absturz höchstens den laufenden Moment kostet.
    private func step(_ change: (inout StrengthSession) -> Void) {
        let before = session
        apply(change)
        guard session != before else { return }
        saveNow()
        refreshDisplay()
    }

    /// Der Ton wurde an- oder ausgeschaltet: Die schon gestellte Mitteilung soll es wissen.
    func soundChanged() { if session.restToAwait(at: Date()) != nil { restChanged() } }

    /// Mitteilung und Warten folgen der Pause.
    private func restChanged() {
        restTask?.cancel(); noticeTask?.cancel()
        KraftMitteilung.cancel()
        let now = Date()
        guard let rest = session.restToAwait(at: now), let alert = session.restAlert(at: now) else { return }
        waitForRest(rest)
        // Misst die Uhr mit, tippt sie am Ende der Pause ans Handgelenk und sagt es hier. Die Mitteilung steht trotzdem, kurz danach: Fällt die Uhr aus,
        // merkte es bei gesperrtem iPhone sonst niemand.
        let notice = KraftMitteilung.schedule(at: alert, text: nextText, playsSound: model?.data.settings.strength.playsSound ?? true)
        noticeTask = Task { [weak self] in
            let isPlanned = await notice.value
            if !Task.isCancelled { self?.notificationsDenied = !isPlanned }
        }
    }

    /// Die Uhr hat das Ende dieser Pause gemeldet.
    func restReported(end: Date) {
        if session.isRestReported(end: end, at: Date()) { KraftMitteilung.cancel() }
    }
    /// Nach der Pause steht der Rückfall noch einige Sekunden. Ging es hier oder auf der Uhr schon weiter, braucht ihn niemand.
    private func dropBackup(at now: Date) {
        if session.restToAwait(at: now) == nil { KraftMitteilung.cancel() }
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

    // MARK: Stand der Live-Aktivität

    private var stand: KraftStand {
        let showsPulse = model?.data.settings.strength.showsPulse ?? true
        return session.activityState(at: Date(), pulse: showsPulse ? pulse : nil) { block, set in
            KraftStand.SetLine(exercise: model?.exerciseName(block.exerciseID) ?? TrainingText.unknownExercise, title: block.sets.title(of: set), amount: TrainingText.planned(set))
        }
    }
    /// „Puls auf dem Sperrbildschirm“ wurde umgeschaltet.
    func pulseSettingChanged() { refreshDisplay() }

    /// Kehrt zurück, wenn iOS den letzten Stand hat und die Knöpfe wieder zählen. Hielte iOS die App vorher an, liefe die Sperre erst beim
    /// nächsten Tipp ab, und der zählte nicht.
    func displayed() async {
        sendWaitingDisplay()
        await KraftAnzeige.settled()
        await taps.settled()
    }

    /// Solange die App offen ist, sieht niemand die Live-Aktivität. Dann geht erst der letzte Stand hinaus, 300 Millisekunden nach der letzten Änderung:
    /// iOS zeichnet nach vielen schnellen Tipps sonst jeden einzeln und kommt nicht nach. Tipps in der Anzeige selbst und alles im Hintergrund gehen sofort.
    private func refreshDisplay() {
        guard !isRemote, UIApplication.shared.applicationState == .active else { return sendDisplay() }
        displayTask?.cancel()
        displayTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.sendDisplay() }
        }
    }
    private func sendDisplay() {
        displayTask?.cancel(); displayTask = nil
        guard !isClosed, model != nil else { return }
        KraftAnzeige.update(id, stand: stand)
    }
    /// Beim Verlassen der App: Hielte iOS sie an, bliebe der Sperrbildschirm sonst auf dem Stand davor.
    func sendWaitingDisplay() { if displayTask != nil { sendDisplay() } }

    // MARK: Uhr

    /// Der Stand der Uhr. Liefert, ob sie etwas von hier noch nicht weiß.
    func merge(_ other: StrengthSession) -> Bool {
        guard !isClosed else { return false }
        let before = session, now = Date(), result = session.merge(other)
        guard result.isChanged else { return result.knowsMore }
        for block in session.blocks { loadLast(block.exerciseID) }
        if session.restNotice(at: now) != before.restNotice(at: now) || session.recorder != before.recorder { restChanged() } else { dropBackup(at: now) }
        if session.blocks != before.blocks { hint = nil }
        saveNow()
        refreshDisplay()
        return result.knowsMore
    }

    /// Auf der Uhr beendet. Hier kommt dazu, was sie noch geschafft hat, dann endet es auf demselben Weg wie sonst.
    func finish(with other: StrengthSession, last: StrengthSession?) {
        guard !isClosed else { return }
        session.gather(other, last: last)
        // Ohne einen erledigten Satz bleibt hier nichts, außer es hängen Fotos daran. Die gemessene Zeit steht als Training der Uhr in Apple Health.
        let keepsPhotos = model.map { Trainingsfotos.shared.mayHave(of: id, $0) } ?? false
        guard doneSets > 0 || keepsPhotos else { PhoneLink.shared.remember(id, as: .empty); remove(); return }
        finish(end: other.end ?? Date(), effort: other.effort, isFromWatch: true, measuredByWatch: other.watchEntry != nil)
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
        model.update(\.sessions, recompute: false) { $0.updateOpen(current) }
    }

    /// Die Einheit, wie sie gespeichert wird: nur erledigte Sätze.
    private func result(end: Date, effort: Double?) -> StrengthSession {
        var done = session
        for i in done.blocks.indices { done.blocks[i].sets.removeAll { !$0.done } }
        done.blocks.removeAll { $0.sets.isEmpty }
        done.blocks.normalizeSupersets()
        done.close(at: end); done.effort = effort; done.note = session.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let reflection = (session.reflection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        done.reflection = reflection.isEmpty ? nil : reflection
        return done
    }

    /// Sichert das Training, genau einmal. `effort` fehlt, wenn die Frage übersprungen wurde.
    func finish(end: Date, effort: Double?) { finish(end: end, effort: effort, isFromWatch: false, measuredByWatch: session.recorder == .watch) }
    private func finish(end: Date, effort: Double?, isFromWatch: Bool, measuredByWatch: Bool) {
        guard let model, !isClosed else { return }
        var done = result(end: end, effort: effort)
        done.assignEntry(measuredByWatch: measuredByWatch)
        let full = session, load = self.load(of: done, model)
        let plan = model.data.plans.first { $0.id == session.live?.planID }, week = plan.flatMap { plan in plan.weekIndex(for: DayKey(done.start)).map { PlanText.week($0, of: plan) } }
        let bests = bestSets
        close()
        if let plan, done.doneSets > 0, let id = full.live?.unitID { done.planTick = model.tickUnit(id, in: plan.id, on: DayKey(done.start)) }
        model.finishSession(done)
        if full.isShared {
            if !isFromWatch { KraftUhr.shared.finished(done, last: full) }
            if !bests.isEmpty { KraftUhr.shared.hasRecord(done.id) }
        }
        finished = KraftFertig(session: done, full: full, records: bests, load: load, week: week)
    }

    /// Rekorde für den Abschluss, dieselben wie auf der Seite. Hält ein Satz mehrere, steht er einmal da.
    private var bestSets: [KraftBestwert] {
        var seen = Set<String>(), result: [KraftBestwert] = []
        for id in session.blocks.map(\.exerciseID) where seen.insert(id).inserted {
            let all = records(of: id), holders: [UUID] = all.indices.filter { i in !all[..<i].contains { $0.setID == all[i].setID } }.map { all[$0].setID }
            for holder in holders {
                guard let set = set(holder) else { continue }
                result.append(KraftBestwert(exerciseID: id, set: set, values: all.filter { $0.setID == holder }.map(\.value), isOneOfMany: holders.count > 1))
            }
        }
        return result
    }

    /// Löscht das eben gesicherte Training wieder, auch aus Apple Health und dem Plan.
    func deleteFinished() {
        guard let model, let finished else { return }
        model.deleteSession(finished.session.id)
    }

    /// Unter „Training ansehen“ lässt sich die Anstrengung ändern und das Training löschen. `false`: Es gibt es nicht mehr.
    func rereadFinished() -> Bool {
        guard let model, let finished, let stored = model.data.sessions.first(where: { $0.id == finished.session.id }) else { return false }
        guard stored != finished.session else { return true }
        self.finished?.session = stored
        self.finished?.load = self.load(of: stored, model)
        return true
    }

    private func load(of done: StrengthSession, _ model: AppModel) -> (score: Int, level: StrengthMath.LoadLevel)? {
        StrengthMath.load(of: done, earlier: model.finishedSessions.filter { $0.id != done.id && $0.start < done.start }) { model.exercise($0) }
    }

    func discard(isFromWatch: Bool = false) {
        guard !isClosed else { return }
        if session.isShared, !isFromWatch { KraftUhr.shared.discarded(id) }
        if isFromWatch { PhoneLink.shared.remember(id, as: .removed) }
        remove()
    }
    private func remove() {
        guard let model else { return }
        close()
        let id = session.id
        model.update(\.sessions, recompute: false) { $0.removeAll { $0.id == id && $0.end == nil } }
        Trainingsfotos.shared.removeAll(of: id, model)
    }

    /// Sichert ein letztes Mal und lässt das Training offen in seinen Daten stehen. Danach ändert hier nichts mehr etwas.
    func leave() { saveNow(); if !isClosed { close() } }

    private func close() {
        isClosed = true
        noteDrafts = NoteDrafts(); keptEffort = nil
        closed()
        saveTask?.cancel(); displayTask?.cancel()
        restTask?.cancel(); noticeTask?.cancel(); pulseTask?.cancel()
        KraftMitteilung.cancel()
        session.endRest()
        KraftAnzeige.end(except: nil)
    }
}

extension AppModel {
    /// Die Sätze eines beendeten Trainings, die damals ein Rekord waren, gerechnet wie währenddessen.
    func recordSets(of session: StrengthSession) -> Set<UUID> {
        let before = finishedSessions.filter { $0.id != session.id && $0.start < session.start }.flatMap(\.blocks)
        var result = Set<UUID>()
        for id in Set(session.blocks.map(\.exerciseID)) {
            result.formUnion(StrengthMath.records(in: TrainingSets.counted(session.blocks, exerciseID: id), since: TrainingSets.counted(before, exerciseID: id)).map(\.setID))
        }
        return result
    }
}
