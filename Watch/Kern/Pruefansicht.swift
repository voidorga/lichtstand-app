#if DEBUG
import Foundation
import LichtstandKit

/// Nur im Debug-Build: öffnet eine Seite mit Beispieldaten, damit die CI sie fotografieren kann. Start: `-pruefansicht nacht`
/// Wirkt nur im Simulator, eine echte Uhr zeigt immer echte Daten.
enum Pruefansicht {
    /// Zustände rund ums Training, die sonst eine echte Messung brauchen. Außer `lauf` gehört jeder zum Krafttraining, in der Reihenfolge des Entwurfs.
    enum Training: String {
        case auswahl, satz, laeuft, pause, gewicht, wiederholungen, pausiert, uebungen, anstrengung, fertig, immeran, immeranpause, halten, beenden, steuerung, supersatz
        case saetze, ungewaehlt, gesperrt
        /// Was am ehesten nicht passt: ein langer Name über Gewicht und Menge, und eine Pause über einer Stunde.
        case langername, langepause
        /// Lange Namen an den Stellen, an denen sie neben etwas anderem stehen: nächste Übung in der Pause, Partner im Supersatz, Always-On.
        case pausewechsel, supersatzlang, immeranlang
        case lauf
    }

    /// Zustände des Weckers, die sonst eine Nacht brauchen.
    enum Wecker: String {
        case wecker, weckerleer, weckerproblem, weckerstumm, weckerstellt, weckerweit, weckerakku, weckereinmal
        case weckerlauscht, weckerklingelt, weckerstopp, weckersendet, weckeraus, weckeroffline, weckernoch, weckerunklar, weckermorgen
    }

    private static let name: String? = {
        #if !targetEnvironment(simulator)
        return nil
        #else
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-pruefansicht"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
        #endif
    }()
    static let page = name.flatMap(WatchModel.Page.init)
    static let training = name.flatMap(Training.init)
    static let wecker = name.flatMap(Wecker.init)
    /// `-unten`: Die Wecker-Seite beginnt am Ende, für Bilder des unteren Teils.
    static let startsAtBottom = name != nil && ProcessInfo.processInfo.arguments.contains("-unten")
    /// Always-On: So sieht die Seite mit gesenktem Handgelenk aus.
    static let isDimmed = training == .immeran || training == .immeranpause || training == .immeranlang
    static let isOpen = page != nil || training != nil || wecker != nil

    static func sampleState() -> PhoneState {
        let demo = DemoData.make(), now = DemoData.clock(), profile = demo.input.profile
        let snapshot = Snapshot(output: Engine.run(demo.input, now: now), day: .today, record: demo.input.records[.today], profile: profile, now: now)
        let routines = [routine] + demo.routines.map { StrengthMath.filled($0, from: demo.input.strength, library: ExerciseLibrary.find) }
        let planned = PlannedStrength(day: .today, planID: UUID(), unitID: UUID(), title: routine.name, routineID: routine.id)
        // Wie vom iPhone: nur die Übungen, die in den Routinen vorkommen.
        let used = Set(routines.flatMap(\.blocks).map(\.exerciseID))
        return PhoneState(snapshot: snapshot, routines: routines, exercises: ExerciseLibrary.all.filter { used.contains($0.id) }, maxHeartRate: 190, plannedToday: planned)
    }

    /// Eine Routine, in der alles vorkommt: Gewicht, ein Supersatz und eine Halteübung.
    static let routine: Routine = {
        func block(_ id: String, _ sets: Int, _ reps: Int, _ kg: Double, superset: Int? = nil) -> ExerciseBlock {
            ExerciseBlock(exerciseID: id, sets: (0..<sets).map { _ in StrengthSet(weightKg: kg, reps: reps) }, restSeconds: 120, supersetGroup: superset)
        }
        let plank = ExerciseBlock(exerciseID: "plank", sets: (0..<2).map { _ in StrengthSet(seconds: 45) }, restSeconds: 60)
        return Routine(name: "Oberkörper A", blocks: [
            block("barbell-bench-press", 4, 8, 62.5), block("barbell-row", 3, 10, 55), block("dumbbell-curl", 3, 12, 12, superset: 1), block("rope-pushdown", 3, 12, 24, superset: 1), plank,
        ])
    }()
}

extension TrainingRunner {
    /// Stellt einen Trainingszustand ohne Messung her, damit die CI ihn fotografieren kann. Jeder entsteht mit denselben Schritten wie beim Tippen.
    func preview(_ page: Pruefansicht.Training) {
        let now = Date()
        var reading = Reading(heartRate: 138, heartRateAt: now, average: 126, highest: 158, kcal: 212, meters: nil)
        if page == .lauf {
            reading.meters = 5230
            show(.active, kind: .running, title: "Laufen draußen", started: now.addingTimeInterval(-1884), reading: reading, training: nil)
            return
        }
        guard page != .auswahl else { return }
        let training = Self.sample(page, at: now)
        guard [.anstrengung, .ungewaehlt, .fertig, .gesperrt].contains(page) else {
            show(.active, kind: .strength, title: training.title, started: training.start, reading: reading, training: training)
            return
        }
        let done = training.ended(at: now, measuredByWatch: true)
        let summary = Summary(kind: .strength, title: done.title, seconds: 1884, reading: reading, workoutID: page == .gesperrt ? nil : UUID(), waitsForUnlock: page == .gesperrt, strength: done, measuresDistance: false,
                              asksEffort: page == .anstrengung || page == .ungewaehlt, hasRecord: true)
        show(.summary(summary), kind: .strength, title: done.title, started: nil, reading: reading, training: nil)
    }

    private static func sample(_ page: Pruefansicht.Training, at now: Date) -> StrengthSession {
        let start = now.addingTimeInterval(-1884)
        var session = StrengthSession.begun(Pruefansicht.routine, title: Pruefansicht.routine.name, at: start, library: ExerciseLibrary.find)
        /// Hakt den Satz ab, der dran ist, zuletzt vor so vielen Sekunden.
        func finish(_ count: Int, last secondsAgo: Double) {
            for step in 0..<count {
                guard let id = session.currentSetID, let set = session.set(id) else { return }
                let end = now.addingTimeInterval(-secondsAgo - Double(count - 1 - step) * 180)
                session.startSet(id, at: end.addingTimeInterval(-40))
                _ = session.finishSet(isTimed: set.isTimed, at: end)
            }
        }
        func begin(_ secondsAgo: Double) { if let id = session.currentSetID { session.startSet(id, at: now.addingTimeInterval(-secondsAgo)) } }

        switch page {
        case .auswahl, .lauf: break
        case .satz, .gewicht: finish(1, last: 200); session.endRest()
        case .laeuft, .immeran, .beenden, .steuerung: finish(1, last: 200); begin(28)
        case .pause, .wiederholungen, .immeranpause: finish(2, last: 32)
        case .pausiert: finish(2, last: 200); session.endRest(); session.pauseTraining(at: now.addingTimeInterval(-20))
        case .uebungen, .saetze: finish(5, last: 200); session.endRest()
        case .langername:
            session.blocks[1].exerciseID = "incline-neutral-grip-dumbbell-press"      // 50 Zeichen, einer der längsten Namen
            session.choose(session.blocks[1].id)
        case .pausewechsel:
            session.blocks[1].exerciseID = "neutral-grip-bent-over-row"      // 52 Zeichen, keiner ist länger
            finish(4, last: 32)
        case .supersatzlang:
            session.blocks[3].exerciseID = "bent-over-dumbbell-row"
            session.choose(session.blocks[2].id); begin(18)
        case .immeranlang:
            session.blocks[0].exerciseID = "neutral-grip-dumbbell-press"
            finish(1, last: 200); begin(28)
        case .langepause: finish(2, last: 5); session.adjustRest(by: 3600, at: now)
        case .supersatz: session.choose(session.blocks[2].id); finish(1, last: 60); begin(18)
        case .halten: session.choose(session.blocks[4].id); begin(14)
        case .anstrengung, .ungewaehlt, .fertig, .gesperrt: finish(8, last: 60)
        }
        return session
    }
}
#endif
