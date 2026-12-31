import Foundation
import Testing
import LichtstandKit

/// Ersatz für den Mitteilungsdienst von iOS. Entfernen kehrt wie dort erst mit der Antwort zurück.
private final class FakeNotices: @unchecked Sendable {
    private let lock = NSLock(), answer = DispatchSemaphore(value: 0)
    private var stuck: Bool, asked = false, held = false, ids: Set<String> = [], removals = 0, unanswered: [@Sendable (Bool) -> Void] = []
    private static let isMain = DispatchSpecificKey<Bool>()

    init(isStuck: Bool = false) { stuck = isStuck; DispatchQueue.main.setSpecific(key: Self.isMain, value: true) }
    private func locked<Value>(_ read: () -> Value) -> Value { lock.lock(); defer { lock.unlock() }; return read() }
    var isAsked: Bool { locked { asked } }
    /// Ein Aufruf kam auf dem Hauptthread an und hätte ihn angehalten.
    var hasHeldMain: Bool { locked { held } }
    var finishedRemovals: Int { locked { removals } }
    var pending: Set<String> { locked { ids } }

    func remove(_ old: [String]) {
        let isMain = DispatchQueue.getSpecific(key: Self.isMain) == true
        let waits = locked { asked = true; held = held || isMain; return stuck && !isMain }
        // Ohne Zeitgrenze: Neben allen anderen Tests kommt der Hauptthread manchmal erst nach Minuten wieder dran, in Lauf 52989340495 nach 395 Sekunden, und zwei Grenzen waren schon zu knapp.
        // Einen echten Hänger beendet die Grenze des CI-Jobs. Wer mit `isStuck` beginnt, ruft deshalb auf jedem Weg `recover`.
        if waits { answer.wait() }
        locked { ids.subtract(old); removals += 1 }
    }
    func add(_ id: String, _ done: @escaping @Sendable (Bool) -> Void) { locked { _ = ids.insert(id) }; done(true) }
    /// Wie bei iOS kommt die Antwort später und auf einem anderen Thread.
    func isAllowed(_ done: @escaping @Sendable (Bool) -> Void) { DispatchQueue.global().asyncAfter(deadline: .now() + 0.01) { done(true) } }
    /// Die Antwort bleibt aus, bis `answerAll` sie nachholt.
    func isAllowedSomeday(_ done: @escaping @Sendable (Bool) -> Void) { locked { asked = true; unanswered.append(done) } }
    func answerAll() { for done in locked({ let all = unanswered; unanswered = []; return all }) { done(true) } }
    func recover() { locked { stuck = false }; answer.signal() }
}

@MainActor @Suite("Dienst von iOS, der nicht antwortet")
struct DienstreiheTests {
    private enum Topic { case reminders, rest }

    /// Derselbe Ablauf wie in `Reminders.reschedule`: alles entfernen, Erlaubnis lesen, neu stellen.
    @discardableResult
    private func plan(_ wanted: [String], _ line: ServiceLine<Topic>, _ service: FakeNotices, neverAnswers: Bool = false) -> Task<Void, Never> {
        line.run(.reminders) { turn in
            line.send(turn) { service.remove(["abend", "morgen"]) }
            guard await line.ask({ neverAnswers ? service.isAllowedSomeday($0) : service.isAllowed($0) }) else { return }
            for id in wanted { let _: Bool? = await line.ask(turn) { done in service.add(id, done) } }
        }
    }
    /// Derselbe Ablauf wie in `KraftMitteilung`.
    private func startRest(_ line: ServiceLine<Topic>, _ service: FakeNotices) -> Task<Bool, Never> {
        line.run(.rest) { turn in
            guard await line.ask({ service.isAllowed($0) }) else { return false }
            return await line.ask(turn) { done in service.add("pause", done) } ?? false
        }
    }
    private func cancelRest(_ line: ServiceLine<Topic>, _ service: FakeNotices) { line.send(line.begin(.rest)) { service.remove(["pause"]) } }
    private func finish(_ line: ServiceLine<Topic>) async { let _: Bool = await line.ask { done in done(true) } }

    @Test("Der Hauptthread läuft weiter, während der Dienst nicht antwortet")
    func hauptthreadWartetNie() async throws {
        let line = ServiceLine<Topic>("test"), service = FakeNotices(isStuck: true)
        // Auch wenn das Warten unten abbricht. Ein zweiter Ruf schadet nicht.
        defer { service.recover() }
        let planned = plan(["abend"], line, service)
        while !service.isAsked { try await Task.sleep(for: .milliseconds(1)) }
        // Hier ist der Hauptthread schon wieder frei, der Aufruf hängt noch.
        #expect(!service.hasHeldMain)
        #expect(service.finishedRemovals == 0)
        service.recover()
        await planned.value
        #expect(service.pending == ["abend"])
    }

    @Test("Abschalten gleich nach dem Einschalten lässt keine Erinnerung zurück")
    func neuererAuftragGewinnt() async {
        let line = ServiceLine<Topic>("test"), service = FakeNotices()
        let first = plan(["abend", "morgen"], line, service)
        await plan([], line, service).value; await first.value
        #expect(service.pending.isEmpty)
        let earlier = (0..<10).map { plan($0.isMultiple(of: 2) ? [] : ["abend"], line, service) }
        await plan(["morgen"], line, service).value
        for task in earlier { await task.value }
        #expect(service.pending == ["morgen"])
    }

    @Test("Kommt eine Antwort nie, läuft der nächste Auftrag trotzdem, und der alte schreibt nichts mehr")
    func antwortBleibtAus() async throws {
        let line = ServiceLine<Topic>("test"), service = FakeNotices()
        let stuck = plan(["abend"], line, service, neverAnswers: true)
        while !service.isAsked { try await Task.sleep(for: .milliseconds(1)) }
        await plan(["morgen"], line, service).value
        #expect(service.pending == ["morgen"])
        // Die Antwort kommt doch noch.
        service.answerAll()
        await stuck.value
        #expect(service.pending == ["morgen"])
    }

    @Test("Eine abgesagte Trainingspause meldet sich nicht mehr", arguments: [false, true])
    func pauseAbgesagt(isStuck: Bool) async {
        let line = ServiceLine<Topic>("test"), service = FakeNotices(isStuck: isStuck)
        if isStuck { plan([], line, service) }
        let rest = startRest(line, service)
        cancelRest(line, service)
        if isStuck { service.recover() }
        _ = await rest.value; await finish(line)
        #expect(service.pending.isEmpty)
        #expect(await startRest(line, service).value)
        #expect(service.pending == ["pause"])
        cancelRest(line, service); await finish(line)
        #expect(service.pending.isEmpty)
    }

    /// Derselbe Ablauf wie bei den Schaltern in den Einstellungen.
    @Test("An, dann aus, während die Erlaubnis noch aussteht: Es bleibt aus")
    func letzterTippZaehlt() async throws {
        let line = ServiceLine<Topic>("test"), service = FakeNotices(), taps = Turns<String>()
        var isOn = false
        let on = taps.begin("abend")
        let asking = Task {
            let isAllowed: Bool = await line.ask { service.isAllowedSomeday($0) }
            guard on.isCurrent, isAllowed else { return }
            isOn = true
        }
        while !service.isAsked { try await Task.sleep(for: .milliseconds(1)) }
        let other = taps.begin("morgen"), off = taps.begin("abend")
        isOn = false
        service.answerAll(); await asking.value
        #expect(!isOn)
        #expect(off.isCurrent && other.isCurrent)
    }

    @Test("Die Laufzeit reicht vom ersten Aufruf, bis auch der letzte durch ist")
    func haeltLaufzeit() async {
        var began = 0, drained = 0
        let line = ServiceLine<Topic>("test", began: { began += 1 }, drained: { drained += 1 }), service = FakeNotices(isStuck: true)
        cancelRest(line, service)
        #expect(began == 1)
        let planned = plan(["abend"], line, service)
        #expect(began == 2)
        #expect(drained == 0)
        service.recover()
        await planned.value
        while drained == 0 { await Task.yield() }
        #expect(drained == 1)
        #expect(service.finishedRemovals == 2)
    }

    @Test("Ein Auftrag endet erst, wenn auch sein letzter Aufruf durch ist")
    func endetNachDemLetztenAufruf() async {
        let line = ServiceLine<Topic>("test"), service = FakeNotices()
        await line.run(.reminders) { turn in line.send(turn) { Thread.sleep(forTimeInterval: 0.05); service.remove(["abend"]) } }.value
        #expect(service.finishedRemovals == 1)
    }
}
