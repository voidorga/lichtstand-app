import Foundation
import LichtstandKit
import Observation

/// Womit eine Krafteinheit beginnt.
struct TrainingStart {
    var title: String, routineID: UUID?
    var planID: UUID?, unitID: UUID?
    /// Übungen ohne Routine, etwa beim Wiederholen eines freien Trainings.
    var blocks: [ExerciseBlock]
    init(title: String, routineID: UUID? = nil, planID: UUID? = nil, unitID: UUID? = nil, blocks: [ExerciseBlock] = []) {
        self.title = title; self.routineID = routineID; self.planID = planID; self.unitID = unitID; self.blocks = blocks
    }
}

/// Vorbelegung für das Eintragen von Hand.
struct TrainingEintragVorgabe: Identifiable {
    let id = UUID()
    var kind: WorkoutKind?, day: DayKey = .today, minutes: Int?, title = ""
    var planID: UUID?, unitID: UUID?
}

/// Das laufende Krafttraining und das Eintragen von Hand. Es gibt nur ein Training zur Zeit, deshalb hängt es an der Wurzel und nicht an einer Seite:
/// groß als Blatt über der App, sonst als kleine Leiste über den Bereichen.
@MainActor @Observable
final class TrainingAblauf {
    static let shared = TrainingAblauf()
    private init() {}

    private(set) var control: KraftSteuerung? { didSet { barFollows() } }
    /// Dasselbe für die kleine Leiste, immer erst im nächsten Durchlauf, wie `AppRouter.barShowsClose`: Eine Änderung mitten in einer Geste erreicht
    /// die Wurzel nicht immer.
    private(set) var bar: KraftSteuerung?
    var entry: TrainingEintragVorgabe?
    /// Angefangene eigene Übungen, deren Blatt ein anderes verdrängt hat. Nur im Speicher. Hier und nicht am Training, weil es das Blatt auch ohne eines gibt.
    @ObservationIgnored var exerciseDrafts = ExerciseDrafts()
    @ObservationIgnored private weak var router: AppRouter?
    /// Ein Tipp auf die Live-Aktivität, bevor das Training geladen war.
    @ObservationIgnored private var pendingTarget: KraftZiel?

    /// Hält sich an die gespeicherten Daten: Nach einem Neustart steht das offene Training als Leiste da, ein gelöschtes verschwindet.
    func follow(_ model: AppModel, _ router: AppRouter? = nil) {
        if let router { self.router = router }
        let open = model.openSession
        // Ungelesene Daten sagen nicht, ob es das Training noch gibt. Sonst endet hier jede Live-Aktivität ohne offenes Training, etwa nach einem Absturz.
        if model.isFullyLoaded { KraftAnzeige.end(except: open?.id) }
        defer { if self.router != nil, let target = pendingTarget { pendingTarget = nil; if control != nil { self.open(target) } } }
        // Auch ein gerade beendetes: Bis es gesichert ist, steht es in den Daten noch offen.
        if let control, control.id == open?.id { return }
        if let control, !control.isClosed { closeSheet(); control.leave() }
        if let open { take(open, model: model) } else { control = nil }
    }

    /// Läuft schon ein Training, öffnet es sich. Ein zweites beginnt nie daneben.
    /// `device`: Womit trainiert wird. Bleibt das iPhone in der Tasche, öffnet sich hier keine Seite, nur die Leiste und die Live-Aktivität stehen da.
    func start(_ start: TrainingStart, device chosen: KraftGeraet? = nil, model: AppModel) {
        if let control, !control.isClosed { open(); return }
        if control == nil, let open = model.openSession { take(open, model: model); self.open(); return }
        let blocks = (model.data.routines.first { $0.id == start.routineID }?.blocks ?? start.blocks).map { model.prefilled($0) }
        let device = chosen ?? .standard
        var new = StrengthSession(routineID: start.routineID, title: start.title, blocks: blocks, live: LiveTraining(planID: start.planID, unitID: start.unitID))
        if device != .phone {
            for i in new.blocks.indices where model.exercise(new.blocks[i].exerciseID)?.isTimed == true { new.blocks[i].countHoldsByTime() }
            new.share()
        }
        let session = new
        model.update(\.sessions, recompute: false) { $0.append(session) }
        take(session, model: model)
        if device == .watch { control?.showActivity() } else { open() }
        if device != .phone { KraftUhr.shared.invite(session.id) }
    }

    /// Auf der Uhr begonnen. Läuft hier schon ein anderes, bleibt es dabei: Das der Uhr kommt dann nach seinem Ende.
    func adopt(_ session: StrengthSession, model: AppModel) {
        guard control.map(\.isClosed) ?? true, model.openSession == nil else { return }
        let routines = model.data.routines, missing = StarterRoutines.missing([session.routineID].compactMap { $0 }, in: routines)
        if !missing.isEmpty { model.update(\.routines) { $0 += missing } }
        var new = session
        new.takeNotes(from: (routines + missing).first { $0.id == session.routineID })
        let adopted = new
        model.update(\.sessions, recompute: false) { $0.append(adopted) }
        take(adopted, model: model)
        control?.showActivity()
    }

    /// Die Trainingsseite als Blatt. Ist sie schon offen, bleibt alles, wie es ist.
    func open() { if let control, !control.isClosed { router?.show(.kraft(control)) } }

    /// Jemand tippt die Live-Aktivität an. Beim Start der App wartet das, bis das Training da ist.
    func open(_ target: KraftZiel) {
        guard let control, router != nil else { pendingTarget = target; return }
        if target == .amount { control.askForAmount() }
        open()
    }

    /// Zuerst, bevor alle Daten verschwinden oder andere erscheinen. Was danach noch sichern wollte, brächte das Training sonst zurück.
    func leave() {
        closeSheet()
        // Sonst schickte die Uhr es mit ihrem nächsten Stand zurück.
        if let control, !control.isClosed, control.session.isShared { KraftUhr.shared.discarded(control.id) }
        control?.leave()
        control = nil; bar = nil; pendingTarget = nil
        exerciseDrafts = ExerciseDrafts()
        KraftMitteilung.cancel(); KraftAnzeige.end(except: nil)
    }

    private func take(_ session: StrengthSession, model: AppModel) {
        let new = KraftSteuerung(session: session)
        control = new
        new.attach(model) { [weak self] in self?.barFollows() }
    }
    private func barFollows() { DispatchQueue.main.async { self.bar = self.control.flatMap { $0.isClosed ? nil : $0 } } }
    private func closeSheet() { if case .kraft? = router?.sheet { router?.sheet = nil } }

    /// Planeinheit beginnen: Kraft läuft live, alles andere wird eingetragen.
    func start(_ unit: PlannedWorkout, plan: TrainingPlan, day: DayKey, device: KraftGeraet? = nil, model: AppModel) {
        if unit.kind.isStrength {
            start(TrainingStart(title: unit.title, routineID: unit.routineID, planID: plan.id, unitID: unit.id), device: device, model: model)
        } else {
            entry = TrainingEintragVorgabe(kind: unit.kind, day: min(day, .today), minutes: unit.targetMinutes, title: unit.title, planID: plan.id, unitID: unit.id)
        }
    }
}
