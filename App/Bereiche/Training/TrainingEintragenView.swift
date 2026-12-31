import Foundation
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein früheres Training nachtragen, mit den Sätzen einer Routine oder nur mit Zeit und Anstrengung. Als Sheet gedacht, bringt seinen NavigationStack mit.
struct TrainingEintragenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let preset: TrainingEintragVorgabe?
    @State private var group = Gruppe.strength
    @State private var kind: WorkoutKind = .strength
    @State private var routineID: UUID?
    @State private var takesSets = true
    @State private var start = Date()
    @State private var minutes = 60
    @State private var effort: Double?
    @State private var title = ""
    @State private var startTouched = false
    @State private var isPrepared = false
    /// Tag, an dem das Blatt aufging.
    @State private var opened = DayKey.today
    @State private var sheet: Blatt?

    private enum Gruppe: Hashable, CaseIterable {
        case strength, endurance, other
        var name: String { switch self { case .strength: "Krafttraining"; case .endurance: "Ausdauer"; case .other: "Anderes" } }
        var kinds: [WorkoutKind] {
            switch self {
            case .strength: [.strength]
            case .endurance: WorkoutKind.allCases.filter(\.isCardio)
            case .other: WorkoutKind.allCases.filter { !$0.isCardio && $0 != .strength }
            }
        }
        static func of(_ kind: WorkoutKind) -> Gruppe { allCases.first { $0.kinds.contains(kind) } ?? .other }
    }
    private enum Blatt: String, Identifiable { case name, day, start, minutes; var id: String { rawValue } }

    init(vorgabe: TrainingEintragVorgabe? = nil) { preset = vorgabe }

    private var end: Date { start.addingTimeInterval(Double(minutes) * 60) }
    private var span: TrainingSpan { TrainingSpan(start: start, end: end) }
    private var routine: Routine? { group == .strength ? model.data.routines.first { $0.id == routineID } : nil }
    /// So viele Sätze hat die gewählte Routine.
    private var sets: Int { routine?.blocks.reduce(0) { $0 + $1.sets.count } ?? 0 }
    private var problem: String? { span.problem(now: Date()).map { TrainingSpan.text($0, span) } }
    private var overlap: Workout? { model.trainingActivities(on: DayKey(start)).first { min($0.end, end) > max($0.start, start) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FitnessSegment(name: "Art des Trainings", options: Gruppe.allCases.map { (value: $0, name: $0.name) }, selection: Binding(get: { group }, set: { choose($0) })).padding(.bottom, 14)
                    facts
                    if sets > 0 {
                        FitnessGruppe { FitnessSchalter("Sätze aus der Routine übernehmen", detail: "\(TrainingText.count(sets, "Satz", "Sätze")) wie geplant, danach änderbar", symbol: "list.bullet", isOn: $takesSets) }.padding(.top, Theme.Space.m)
                    }
                    question
                    notes
                }
                .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xl)
            }
            .unterLeisteAusblenden().pageBackground()
            .fitnessUnten { FitnessKnopf("Training sichern", action: save).disabled(problem != nil || effort == nil) }
            .navigationTitle("Nachtragen").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", systemImage: "xmark") { Haptic.tap.play(); dismiss() } } }
        }
        .onAppear(perform: prepare)
        .sheet(item: $sheet) { sheet in content(sheet) }
    }

    // MARK: Angaben

    private var facts: some View {
        FitnessGruppe {
            if group == .strength, !model.data.routines.isEmpty {
                TrainingAuswahl(title: "Routine", value: routine?.name ?? "Ohne", symbol: "list.bullet.rectangle", options: routines, selection: $routineID)
            }
            if group != .strength {
                TrainingAuswahl(title: "Sportart", value: kind.name, symbol: kind.trainingSymbol, options: group.kinds.map { (value: $0, name: $0.name) }, selection: $kind)
            }
            // Mit einer Routine heißt das Training wie sie.
            if routine == nil { TrainingAngabe("Name", value: title.isEmpty ? kind.name : title, symbol: "pencil") { sheet = .name } }
            TrainingAngabe("Tag", value: AuswertungText.day(start), symbol: "calendar") { sheet = .day }
            TrainingAngabe("Beginn", value: Format.time(start), symbol: "clock") { sheet = .start }
            TrainingAngabe("Dauer", value: AuswertungText.duration(Double(minutes)), symbol: "stopwatch") { sheet = .minutes }
        }
    }

    private var routines: [(value: UUID?, name: String)] {
        var list: [(value: UUID?, name: String)] = [(value: nil, name: "Ohne Routine")]
        for routine in model.data.routines { list.append((value: routine.id, name: routine.name)) }
        return list
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text.ganz("Wie anstrengend war es?").massSchrift(17, .semibold).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if let effort { Text.ganz("\(TrainingEffort.index(effort) + 1), \(TrainingEffort.word(effort))").massSchrift(15, .semibold).foregroundStyle(Theme.Fitness.workSign).multilineTextAlignment(.trailing) }
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            AnstrengungSkala(value: $effort)
        }
        .padding(.top, 22)
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            TrainingHinweiszeile("Ohne Puls rechnet die App die Belastung aus \(sets > 0 && takesSets ? "Dauer, Sätzen und Anstrengung" : "Dauer und Anstrengung")." + (place.map { " Zählt für \($0)." } ?? ""))
            if let problem { TrainingHinweiszeile(problem, color: Theme.attention) }
            if let overlap {
                TrainingHinweiszeile("In dieser Zeit gibt es schon ein Training: \(overlap.title ?? overlap.kind.name), \(Format.time(overlap.start)). Überschneiden sie sich zum großen Teil, zählt nur eines davon.", color: Theme.attention)
            }
        }
        .padding(.top, 18)
    }

    // MARK: Plan

    /// Die Einheit, für die das Training zählt: die, von der aus jemand hierher kam, sonst eine offene derselben Art an diesem Tag.
    private var unit: (plan: TrainingPlan, unit: PlannedWorkout)? {
        if let plan = model.data.plans.first(where: { $0.id == preset?.planID }), let unit = plan.weeks.joined().first(where: { $0.id == preset?.unitID }) { return (plan: plan, unit: unit) }
        guard let plan = model.activePlan else { return nil }
        return openUnits(of: plan, on: DayKey(start)).first { $0.kind == kind }.map { (plan: plan, unit: $0) }
    }
    private func openUnits(of plan: TrainingPlan, on day: DayKey) -> [PlannedWorkout] {
        let units = plan.units(on: day), done = PlanMatching.completedUnits(units, workouts: model.trainingActivities(on: day))
        return units.filter { !done.contains($0.id) && $0.isSkipped != true }
    }
    /// „Woche 2 von „Muskelaufbau““
    private var place: String? {
        guard let found = unit, let week = found.plan.weeks.firstIndex(where: { $0.contains { $0.id == found.unit.id } }) else { return nil }
        return "\(PlanText.week(week, of: found.plan)) von „\(found.plan.name)“"
    }

    // MARK: Handlungen

    private func choose(_ new: Gruppe) {
        group = new
        if !new.kinds.contains(kind) { kind = new.kinds.first ?? .other }
    }

    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true; opened = .today
        minutes = min(max(preset?.minutes ?? 60, 5), 600)
        title = preset?.title ?? ""
        let day = preset?.day ?? .today
        if day < .today {
            // Vergangene Tage: üblicher Trainingsabend als Ausgangspunkt.
            start = day.start().addingTimeInterval(18 * 3600)
            startTouched = true
        } else { start = justFinished }
        // Steht an diesem Tag noch etwas im Plan, geht es wohl darum.
        let open = model.activePlan.map { openUnits(of: $0, on: day) } ?? []
        kind = preset?.kind ?? open.first?.kind ?? model.data.manualWorkouts.last?.kind ?? .strength
        group = .of(kind)
        let planned = unit?.unit.routineID
        routineID = model.data.routines.first { $0.id == planned }?.id
    }

    /// Ohne eigene Zeitangabe endet das Training jetzt, nach Mitternacht bleibt es am Tag des Öffnens.
    private func setMinutes(_ value: Int) {
        minutes = value
        if !startTouched { start = justFinished }
    }
    private var justFinished: Date { opened.trainingStart(minutes: minutes, now: Date(), keeping: start) }

    @ViewBuilder private func content(_ sheet: Blatt) -> some View {
        switch sheet {
        case .name: TrainingNameBlatt(name: title, prompt: kind.name) { title = $0 }
        case .day:
            let day = DayKey(start)
            TrainingTagBlatt(day: day, range: TrainingSpan.days(with: day)) { new in if new != day { start = span.moved(to: new).start; startTouched = true } }
        case .start: TrainingZeitBlatt(span: span, hasEnd: false) { start = $0.start; startTouched = true }
        case .minutes: TrainingDauerBlatt(minutes: minutes) { setMinutes($0) }
        }
    }

    private func save() {
        guard problem == nil, let effort else { return }
        let tick = preset?.planID.flatMap { plan in preset?.unitID.map { PlanTick(planID: plan, unitID: $0) } }, name = routine?.name ?? title
        if let routine, sets > 0, takesSets {
            let session = StrengthSession(backfilling: routine.blocks.map { model.prefilled($0) }, routineID: routine.id, title: routine.name, start: start, minutes: minutes, effort: effort)
            // Eine Routine ganz ohne Angaben hat keine Sätze, die stattgefunden haben könnten.
            if !session.blocks.isEmpty { model.addSession(session, for: tick); dismiss(); return }
        }
        model.addManualWorkout(Workout(kind: kind, start: start, end: end, title: name.isEmpty ? nil : name, effort: effort, isManual: true))
        if let tick { model.setUnit(tick.unitID, in: tick.planID, done: true, trainedOn: DayKey(start)) }
        dismiss()
    }
}
