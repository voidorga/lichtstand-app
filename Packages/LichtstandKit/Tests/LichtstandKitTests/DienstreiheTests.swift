import Foundation
import Testing
import LichtstandKit

/// Ersatz für den Mitteilungsdienst von iOS. Entfernen kehrt wie dort erst mit der Antwort zurück.
private final class FakeNotices: @unchecked Sendable {
    private let lock = NSLock(), answer = DispatchSemaphore(value: 0)
    private var stuck: Bool, asked = false, held = false, ids: Set<String> = [], removals = 0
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
        // Die Grenze ist nur die Notbremse. Neben allen anderen Tests kommt der Hauptthread manchmal erst nach Minuten wieder dran.
        if waits { _ = answer.wait(timeout: .now() + 300) }
        locked { ids.subtract(old); removals += 1 }
    }
    func add(_ id: String, _ done: @escaping @Sendable (Bool) -> Void) { locked { _ = ids.insert(id) }; done(true) }
    /// Wie bei iOS kommt die Antwort später und auf einem anderen Thread.
    func isAllowed(_ done: @escaping @Sendable (Bool) -> Void) { DispatchQueue.global().asyncAfter(deadline: .now() + 0.01) { done(true) } }
    func recover() { locked { stuck = false }; answer.signal() }
}

@MainActor @Suite("Dienst von iOS, der nicht antwortet")
struct DienstreiheTests {
    /// Derselbe Ablauf wie in `Reminders.reschedule`: alles entfernen, Erlaubnis lesen, neu stellen.
    @discardableResult
    private func plan(_ wanted: [String], _ line: ServiceLine, _ service: FakeNotices) -> Task<Void, Never> {
        line.run {
            line.send { service.remove(["abend", "morgen"]) }
            guard await line.ask({ service.isAllowed($0) }) else { return }
            for id in wanted { _ = await line.ask { (done: @escaping @Sendable (Bool) -> Void) in service.add(id, done) } }
        }
    }

    @Test("Der Hauptthread läuft weiter, während der Dienst nicht antwortet")
    func hauptthreadWartetNie() async throws {
        let line = ServiceLine("test"), service = FakeNotices(isStuck: true)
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
        let line = ServiceLine("test"), service = FakeNotices()
        plan(["abend", "morgen"], line, service)
        await plan([], line, service).value
        #expect(service.pending.isEmpty)
        for count in 0..<10 { plan(count.isMultiple(of: 2) ? [] : ["abend"], line, service) }
        await plan(["morgen"], line, service).value
        #expect(service.pending == ["morgen"])
    }

    @Test("Ein Auftrag endet erst, wenn auch sein letzter Aufruf durch ist")
    func endetNachDemLetztenAufruf() async {
        let line = ServiceLine("test"), service = FakeNotices()
        await line.run { line.send { Thread.sleep(forTimeInterval: 0.05); service.remove(["abend"]) } }.value
        #expect(service.finishedRemovals == 1)
    }
}
