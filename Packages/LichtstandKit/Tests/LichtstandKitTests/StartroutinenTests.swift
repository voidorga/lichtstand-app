import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

/// Unter „Routinen“ steht nur, was jemand angelegt hat oder ein Plan braucht. Was die App früher mitbrachte, verschwindet nur ungenutzt.
@Suite struct StartroutinenTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("routinen-\(UUID().uuidString)", isDirectory: true)
    private let mine = Routine(name: "Meine", blocks: [ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(seconds: 30)], restSeconds: 30)])
    private let a = StarterRoutines.fullBodyA
    private func store() -> FileStore { FileStore(folder: folder, confidentialFolder: folder.appendingPathComponent("vertraulich")) }
    private func file(_ name: String) -> URL { folder.appendingPathComponent(name) }
    private func clean() { try? FileManager.default.removeItem(at: folder) }

    /// Die vier, wie sie auf einem anderen Gerät entstanden: Übungen und Sätze haben andere Kennungen.
    private var starters: [Routine] {
        StarterRoutines.all.map { routine in
            var copy = routine
            for b in copy.blocks.indices {
                copy.blocks[b].id = UUID()
                for s in copy.blocks[b].sets.indices { copy.blocks[b].sets[s].id = UUID() }
            }
            return copy
        }
    }
    private func own(_ change: (inout UserCollections) -> Void = { _ in }) -> UserCollections {
        var own = UserCollections()
        own.routines = starters + [mine]
        change(&own)
        return own
    }
    /// Sichert, lädt und nennt, was danach da ist. Auch nach einem beschädigten Teil.
    private func load() throws -> UserCollections {
        var files = store(), read: UserCollections
        do { read = try files.load() } catch let problem as FileStore.LoadProblem { read = problem.collections }
        try? files.save(UserData(own: read))
        return read
    }
    private func afterLoading(_ own: UserCollections) throws -> [Routine] {
        clean()
        defer { clean() }
        var files = store()
        try files.save(UserData(own: own))
        return try load().routines
    }
    private func plan(_ status: TrainingPlan.Status) -> TrainingPlan {
        var plan = TrainingPlan(name: "Plan", start: lastDay.monday, weeks: [[PlannedWorkout(weekday: 2, title: "Kraft", kind: .strength, routineID: a)]])
        plan.status = status
        return plan
    }
    private func row(_ state: ChangeRecord.State, edits: [Edit] = [], arguments: JSONValue? = nil) -> ChangeRecord {
        ChangeRecord(id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_000), source: .assistant, actionID: "save_routine", summary: "", edits: edits, state: state, arguments: arguments)
    }

    @Test func neuInstalliertIstLeer() throws {
        defer { clean() }
        #expect(try UserCollections().routines.isEmpty && load().routines.isEmpty)
    }

    @Test func ungenutzteVerschwinden() throws {
        #expect(try afterLoading(own()) == [mine])
    }

    /// Eine einzige Änderung an einer Routine hält genau diese, die übrigen drei gehen.
    @Test func geaenderteBleiben() throws {
        let changes: [(String, (inout Routine) -> Void)] = [
            ("Name", { $0.name += " neu" }), ("Notiz", { $0.note = "" }), ("Herkunft", { $0.textsFromAI = ["Ganzkörper A"] }), ("Gewicht", { $0.blocks[0].sets[2].weightKg = 60 }),
            ("Wiederholungen", { $0.blocks[0].sets[2].reps += 1 }), ("Pause", { $0.blocks[0].restSeconds += 15 }), ("Notiz an der Übung", { $0.blocks[0].note = "Tief" }),
            ("Satz weg", { $0.blocks[0].sets.removeLast() }), ("Übung weg", { $0.blocks.removeLast() }), ("Reihenfolge", { $0.blocks.swapAt(0, 1) }), ("Supersatz", { $0.blocks[0].supersetGroup = 3 }),
        ]
        for (name, change) in changes {
            let own = own { change(&$0.routines[0]) }
            #expect(try afterLoading(own) == [own.routines[0], mine], "\(name)")
        }
    }

    @Test func benutzteBleiben() throws {
        let used: [(String, (inout UserCollections) -> Void)] = [
            ("beendetes Training", { $0.sessions = [StrengthSession(routineID: a, title: "Kraft", start: at(lastDay, 9), end: at(lastDay, 10))] }),
            ("laufendes Training", { $0.sessions = [StrengthSession(routineID: a, title: "Kraft", start: at(lastDay, 9))] }),
            ("Entwurf", { $0.plans = [plan(.draft)] }), ("laufender Plan", { $0.plans = [plan(.active)] }), ("angehaltener Plan", { $0.plans = [plan(.paused)] }), ("beendeter Plan", { $0.plans = [plan(.finished)] }),
            ("Änderung im Verlauf", { $0.changes = [row(.applied, edits: [.routine(before: $0.routines[0], after: $0.routines[0])])] }),
        ]
        for (name, use) in used {
            let own = own(use)
            #expect(try afterLoading(own) == [own.routines[0], mine], "\(name)")
        }
    }

    /// Ein offener Vorschlag nennt die Routine vielleicht nur mit dem Anfang der Kennung, und der ist bei allen gleich.
    @Test func offenerVorschlagHaeltAlle() throws {
        for id in [a.uuidString, String(a.uuidString.prefix(8)).lowercased()] {
            #expect(try afterLoading(own { $0.changes = [row(.waiting, arguments: ["id": .string(id)])] }).count == 5, "\(id)")
        }
        #expect(try afterLoading(own { $0.changes = [row(.running, arguments: ["id": .string(a.uuidString)])] }).count == 5, "läuft gerade")
        #expect(try afterLoading(own { $0.changes = [row(.waiting, arguments: ["name": "Neu"])] }) == [mine])
    }

    /// Fehlt etwas, das die Benutzung belegt hätte, bleibt alles stehen.
    @Test(arguments: ["krafttrainings.json", "plaene.json", "aenderungen.json"]) func beschaedigtesRaeumtNichtsWeg(_ name: String) throws {
        defer { clean() }
        var files = store()
        try files.save(UserData(own: own()))
        try Data("kaputt".utf8).write(to: file(name))
        #expect(try load().routines.count == 5)
        // Beim nächsten Start ist die leere Liste längst eine heile Datei. Ohne Verlauf gibt es auch nichts mehr zurückzunehmen.
        #expect(try load().routines.count == (name == "aenderungen.json" ? 1 : 5))
    }

    /// Ein Ordner an der Stelle der Datei lässt sich nicht lesen, wie eine gesperrte Datei.
    @Test func gesperrtesRaeumtNichtsWeg() throws {
        defer { clean() }
        var files = store()
        try files.save(UserData(own: own()))
        try FileManager.default.removeItem(at: file("krafttrainings.json"))
        try FileManager.default.createDirectory(at: file("krafttrainings.json"), withIntermediateDirectories: true)
        #expect(try load().routines.count == 5)
    }

    /// Sind die Routinen selbst unlesbar, hat ein Plan seine mitgelieferte trotzdem wieder.
    @Test func planBehaeltSeineRoutine() throws {
        defer { clean() }
        var files = store()
        try files.save(UserData(own: own { $0.plans = [plan(.active)] }))
        try Data("kaputt".utf8).write(to: file("vorlagen.json"))
        #expect(try load().routines.map(\.id) == [a])
        #expect(try load().routines.map(\.id) == [a])
    }

    /// Selbst gelöscht bleibt gelöscht, auch wenn ein Plan sie nennt.
    @Test func geloeschteKommtNichtVonSelbstWieder() throws {
        #expect(try afterLoading(own { $0.routines = [mine]; $0.plans = [plan(.active)] }) == [mine])
    }

    /// Hat eine KI eine mitgelieferte Routine geändert, holt „Rückgängig“ sie nach dem Aufräumen so zurück, wie sie war.
    @Test func ruecknahmeNachDemAufraeumen() throws {
        defer { clean() }
        var changed = own()
        let before = changed.routines[0]
        changed.routines[0].name = "Anders"
        let edit = Edit.routine(before: before, after: changed.routines[0])
        changed.changes = [row(.applied, edits: [edit])]
        var files = store()
        try files.save(UserData(own: changed))
        var read = try load()
        #expect(read.routines.count == 2 && read.editable.isApplied(edit))
        read.editable.apply(.routine(before: changed.routines[0], after: before))
        #expect(read.routines == [before, mine])
    }

    /// Die Uhr meldet ein Training erst nach dem Aufräumen: Dann fehlt genau die Routine, die es benutzt hat.
    @Test func trainingVonDerUhrBringtSeineRoutineZurueck() {
        #expect(StarterRoutines.missing([a], in: [mine]).map(\.id) == [a])
        #expect(StarterRoutines.missing([a], in: starters).isEmpty && StarterRoutines.missing([mine.id], in: []).isEmpty)
    }

    /// Eine gestartete Planvorlage bringt genau ihre Routinen mit, auch wenn sie inzwischen gelöscht sind.
    @Test func vorlageBringtIhreRoutinenMit() {
        var own = UserCollections(), plan = StarterPlans.all(start: lastDay)[0]
        plan.status = .active
        for _ in 0..<2 {
            own.editable.save(plan, completed: [])
            #expect(own.routines.map(\.id) == [StarterRoutines.fullBodyA, StarterRoutines.fullBodyB])
            own.routines = []
        }
        plan.status = .paused
        own.editable.save(plan, completed: [])
        #expect(own.routines.isEmpty)
    }
}
