import Foundation
import LichtstandHealth
import LichtstandKit

/// Das laufende Krafttraining auf der Uhr: lädt sie ein, hält beide auf demselben Stand und reicht den Puls weiter. Gerechnet wird hier nichts,
/// das tun `KraftSteuerung` und der Abgleich im Paket.
@MainActor
final class KraftUhr {
    static let shared = KraftUhr()
    private init() {}

    private var model: AppModel?
    private var mirror: WatchMirror?
    /// Nachrichten laufen nacheinander, auch wenn eine erst auf die eigenen Daten wartet.
    private var inbox: Task<Void, Never>?
    private var sending: Task<Void, Never>?
    private var waiting: Task<Void, Never>?
    /// Welches Training die Uhr gerade zeigen soll und noch nicht beantwortet hat.
    private var invited: UUID?

    /// Früh beim Start: iOS weckt die App für die Uhr auch ohne Fenster.
    func connect(_ model: AppModel) {
        self.model = model
        PhoneLink.shared.onTraining = { [weak self] in self?.receive($0) }
        mirror = WatchMirror(onConnect: { [weak self] in self?.receive(.ask) }, onData: { [weak self] data in if let message = TrainingMessage(data: data) { self?.receive(message) } })
    }

    // MARK: Senden

    /// Bittet die Uhr mitzumachen. Antwortet sie nicht, geht das Training hier weiter, und die Person erfährt es.
    func invite(_ id: UUID) {
        invited = id
        waiting?.cancel()
        #if DEBUG
        if let answers = Pruefansicht.watchAnswers { if answers { play(id) } else { giveUp(id) }; return }
        #endif
        waiting = Task { [weak self] in
            do {
                try await self?.mirror?.startWatchApp()
                try await Task.sleep(for: .seconds(30))
            } catch is CancellationError { return } catch {}
            if !Task.isCancelled { self?.giveUp(id) }
        }
    }
    private func giveUp(_ id: UUID, because reason: String = "Die Apple Watch antwortet nicht.") {
        guard invited == id else { return }
        invited = nil; waiting?.cancel()
        guard let control = self.control(id) else { return }
        model?.notice = "\(reason) Dein Training läuft auf dem iPhone, ohne Puls."
        if !KraftMitteilung.isTrainingVisible, control.doneSets == 0 { TrainingAblauf.shared.open() }
    }

    /// Nach jedem Schritt. Was in einem Zug passiert, geht zusammen hinaus.
    func changed(_ id: UUID) {
        sending?.cancel()
        sending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            if !Task.isCancelled { self?.sendState(id) }
        }
    }
    private func sendState(_ id: UUID) {
        guard let model, let control = self.control(id), control.session.isShared else { return }
        send(.state(of: control.session, own: model.data.customExercises))
    }
    /// `last`: der Stand vor dem Beenden, mit allem, was offen blieb.
    func finished(_ session: StrengthSession, last: StrengthSession) { sending?.cancel(); send(.finished(session.wire, last: last.wire)) }
    func hasRecord(_ id: UUID) { send(.record(sessionID: id)) }
    /// `false`: Die Verbindung zur Uhr steht noch nicht, etwa gleich nach dem Start. Dann ging nichts hinaus.
    @discardableResult func deleted(_ id: UUID) -> Bool { send(.deleted(sessionID: id)) }
    /// Verworfen oder mit allen Daten gelöscht. Gemerkt wird es, damit ein später Stand der Uhr es nicht zurückbringt.
    func discarded(_ id: UUID) {
        sending?.cancel()
        PhoneLink.shared.remember(id, as: .removed)
        send(.discarded(sessionID: id))
    }

    /// Über beide Wege: Die gespiegelte Sitzung erreicht die Uhr auch mit dunklem Bildschirm, der andere auch ohne Sitzung. Doppelt schadet nicht.
    @discardableResult private func send(_ message: TrainingMessage) -> Bool {
        guard let model else { return false }
        guard !model.showsSamples else { return true }
        if let data = message.data { mirror?.send(data) }
        return PhoneLink.shared.send(message)
    }

    // MARK: Empfangen

    private func receive(_ message: TrainingMessage) {
        let previous = inbox
        inbox = Task { [weak self] in
            await previous?.value
            await self?.handle(message)
        }
    }

    /// Nach allem, was die Uhr bis hierher geschickt hat. Für Ereignisse, die denselben Inhalt noch einmal bringen, aber ungenauer.
    func afterMessages(_ work: @escaping @MainActor () -> Void) {
        let previous = inbox
        inbox = Task { await previous?.value; work() }
    }

    private func control(_ id: UUID) -> KraftSteuerung? { TrainingAblauf.shared.control.flatMap { $0.id == id && !$0.isClosed ? $0 : nil } }

    private func handle(_ message: TrainingMessage) async {
        guard let model else { return }
        await KraftFern.ownData(model)
        // Ungelesene Daten sagen nicht, ob es das Training schon gibt. Die Uhr schickt ihren Stand beim nächsten Schritt wieder.
        guard model.isFullyLoaded, !model.showsSamples else { return }
        TrainingAblauf.shared.follow(model)
        switch PhoneLink.shared.closed.answer(to: message) {
        case .handle: break
        case .ignore: return
        case .reply(let answer): send(answer); return
        }
        switch message {
        case .state(let session, _): take(session, model)
        case .pulse(let id, let bpm, let date):
            // Ein Puls je paar Sekunden ist nichts zum Sichern.
            if let control = self.control(id), let pulse = TrainingPulse(bpm: bpm, measuredAt: date) { control.receive(pulse) }
            return
        case .restEnded(let id, let end): control(id)?.restReported(end: end); return
        case .busy(let id): giveUp(id, because: "Auf der Apple Watch läuft schon ein anderes Training."); return
        case .finished(let session, let last): model.takeFinished(session, last: last, writesIfNeeded: true)
        case .interrupted(let session, let last):
            // Die Uhr war lange aus. Läuft das Training hier noch, geht es weiter, und sie macht wieder mit.
            if let control = self.control(session.id) { _ = control.merge(last); sendState(session.id) } else { model.takeFinished(session, last: last, writesIfNeeded: true) }
        case .discarded(let id):
            // Hier schon beendet: Es bleibt, und die Uhr trägt es nicht mehr ein.
            if let control = self.control(id) { control.discard(isFromWatch: true) } else { model.watchDidNotRecord(id) }
        case .recorded(let id): model.watchRecorded(id)
        case .notRecorded(let id): model.watchDidNotRecord(id)
        case .ask: if let id = TrainingAblauf.shared.control?.id { sendState(id) }
        case .record, .deleted: return
        }
        // Sobald diese Funktion endet, darf iOS die App wieder anhalten.
        try? await model.saveNow()
        if let control = TrainingAblauf.shared.control { await control.displayed() }
    }

    private func take(_ session: StrengthSession, _ model: AppModel) {
        if invited == session.id { invited = nil; waiting?.cancel() }
        if let known = model.data.sessions.first(where: { $0.id == session.id && $0.end != nil }) { send(.finished(known.wire, last: nil)); return }
        if let control = self.control(session.id) {
            if control.merge(session) { sendState(session.id) }
        } else { TrainingAblauf.shared.adopt(session, model: model) }
    }

    #if DEBUG
    /// Eine gedachte Uhr für die Bedientests: Sie macht mit und misst einen Puls.
    private func play(_ id: UUID) {
        invited = nil
        control(id)?.playPulse()
    }
    #endif
}
