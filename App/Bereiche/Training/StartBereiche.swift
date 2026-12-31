import LichtstandKit
import LichtstandUI
import SwiftUI

/// Wohin die Startseite führt. Alle Ziele hängen an der Seite selbst: Ein Link in einer Karte verschwände mit ihr, während die Seite dahinter noch offen ist.
enum StartZiel: Hashable {
    case calendar, history, allPlans, routines, exercises
    case onePlan(UUID), unit(plan: UUID, unit: UUID), workout(Workout), routine(UUID)
    case load(LoadBalance.Kind), endurance, strength, muscles(TrainingMuskelnView.Ansicht)
}

/// Die Seite hinter einem Ziel.
struct StartZielSeite: View {
    let target: StartZiel
    @Binding var day: DayKey

    var body: some View {
        switch target {
        case .calendar: TrainingKalender(day: $day)
        case .history: TrainingVerlauf()
        case .allPlans: PlaeneView()
        case .routines: RoutinenView()
        case .exercises: UebungenView()
        case .onePlan(let id): PlanDetailView(planID: id)
        case .unit(let plan, let unit): VorDemStart(planID: plan, unitID: unit)
        case .workout(let workout): TrainingDetailView(workout: workout)
        case .routine(let id): RoutineVorDemStart(routineID: id)
        case .load(let kind): TrainingBelastungView(kind: kind)
        case .endurance: TrainingAusdauerView()
        case .strength: TrainingKraftverlaufView(metric: .weight)
        case .muscles(let view): TrainingMuskelnView(page: view)
        }
    }
}

/// Plus neben einer Überschrift.
struct StartPlus: View {
    let name: String, action: () -> Void
    // Haptik: der Stil von `TrainingAbschnitt`
    var body: some View { Button(action: action) { TrainingPlus() }.accessibilityLabel(name).padding(.trailing, -5) }
}

/// Unterstrichener Weg neben einer Überschrift.
private struct StartLink: View {
    let title: String, name: String, action: () -> Void
    init(_ title: String, name: String, action: @escaping () -> Void) { self.title = title; self.name = name; self.action = action }
    // Haptik: der Stil von `TrainingAbschnitt`
    var body: some View { Button(action: action) { LinkText(title) }.accessibilityLabel(name) }
}

/// Kopf einer Kachel: Name und Pfeil.
private struct StartKopf: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text.ganz(title).massSchrift(15, .semibold).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            TrainingPfeil()
        }
    }
}

/// Eine Karte mit Zeichen, Titel und Unterzeile.
struct StartZeile: View {
    let kind: WorkoutKind, look: PlanKreis.Look, title: String, detail: String
    var body: some View {
        HStack(spacing: 14) {
            ZeichenReihe(alignment: .center, spacing: 14) { PlanKreis(kind: kind, look: look) } content: {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(title).massSchrift(15, .semibold).foregroundStyle(Theme.text)
                    Text.ganz(detail).massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            TrainingPfeil()
        }
        .fitnessKarte(vertical: 14).accessibilityElement(children: .combine)
    }
}

// MARK: Plan

/// Der laufende Plan mit dem Stand der Woche, in der der gewählte Tag liegt, sonst der Weg zu einem.
struct StartPlan: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    @Binding var way: PlanWeg?
    let open: (StartZiel) -> Void

    /// Ganz am Anfang gibt es noch nichts, was ohne Plan weiterginge.
    private var isNew: Bool { model.data.plans.isEmpty && model.data.routines.isEmpty && model.trainingHistory.isEmpty }

    var body: some View {
        TrainingAbschnitt("Trainingspläne") {
            if !isNew { StartLink("Alle anzeigen", name: "Alle Trainingspläne") { open(.allPlans) } }
        } content: {
            if let plan = model.activePlan {
                Button { open(.onePlan(plan.id)) } label: { PlanKarte(plan: plan, day: day) }.buttonStyle(.card)
                GeaendertVon(planID: plan.id)
            } else if isNew { first } else { none }
        }
    }

    private var first: some View {
        VStack(spacing: 4) {
            PlanMarke(symbol: "calendar", sign: Theme.Plan.sign, fill: Theme.Plan.sign.opacity(0.15), size: 41)
            Text.ganz("Noch kein Plan").massSchrift(17, .semibold).foregroundStyle(Theme.text).padding(.top, 4)
            Text.ganz("Ein Plan sagt dir, was wann dran ist, und zählt deine Wochen mit.").massSchrift(15).foregroundStyle(Theme.Fitness.mid).frame(maxWidth: 290).padding(.bottom, 10)
            PlanNeuKnopf(way: $way) { Text.ganz("Plan erstellen") }.buttonStyle(.fitness(.main, height: 50))
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).fitnessCard()
    }

    private var none: some View {
        VStack(spacing: 11) {
            ZeichenReihe(alignment: .center, spacing: 13) { PlanMarke(symbol: "calendar", sign: Theme.Plan.sign, fill: Theme.Plan.sign.opacity(0.15)) } content: {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz("Kein laufender Plan").massSchrift(16, .semibold).foregroundStyle(Theme.text)
                    Text.ganz("Trainings und Routinen sind noch da.").massSchrift(13).foregroundStyle(Theme.Fitness.mid)
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            PlanNeuKnopf(way: $way) { Text.ganz("Plan erstellen") }.buttonStyle(.fitness(.main, height: 46))
        }
        .fitnessKarte(vertical: 14)
    }
}

// MARK: Tag

/// Was am gewählten Tag geplant, im Gange oder geschafft ist.
struct StartAktivitaet: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    let day: DayKey, open: (StartZiel) -> Void

    var body: some View {
        TrainingAbschnitt(title) { trailing } content: {
            StartTagesliste(day: day, units: model.activePlan.map { model.planProgress($0).units.filter { $0.day == day } } ?? [], open: open)
        }
    }

    private var title: String {
        if day == .today { return "Heutige Aktivität" }
        return day == DayKey.today.adding(-1) || day == DayKey.today.adding(1) ? TrainingText.day(day) : TrainingText.shortDay(day)
    }

    private var trailing: some View {
        HStack(spacing: 2) {
            if day == .today { WetterKapsel() }
            if day <= .today { StartPlus(name: "Training eintragen") { flow.entry = TrainingEintragVorgabe(day: day) } }
        }
    }
}

/// Die Karten eines Tages: laufendes Training, Einheiten des Plans und Trainings. Eine Einheit und ihr Training stehen nur einmal da.
struct StartTagesliste: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    let day: DayKey
    /// Einheiten des laufenden Plans an diesem Tag.
    let units: [PlanProgress.Unit]
    var filter = TrainingFilter.all
    let open: (StartZiel) -> Void

    /// Das laufende Training, wenn es an diesem Tag begann. Aus der Steuerung, dort ist es am neuesten.
    static func running(on day: DayKey, _ model: AppModel, _ flow: TrainingAblauf) -> StrengthSession? {
        guard let session = flow.bar?.session ?? model.openSession, session.end == nil, DayKey(session.start) == day else { return nil }
        return session
    }

    var body: some View {
        let running = filter.includes(.strength) ? Self.running(on: day, model, flow) : nil
        // Hinter einer erledigten Einheit kann ein Training eines anderen Tages stehen, das gehört zu seinem Tag.
        let activities = model.trainingActivities(on: day).filter { filter.includes($0.kind) }, shown = Set(activities.map(\.id))
        let open = units.filter { unit in
            filter.includes(unit.unit.kind) && unit.id != running?.live?.unitID && !(unit.workout.map { shown.contains($0.id) } ?? false)
        }
        if let running { Button { flow.open() } label: { StartZeile(kind: .strength, look: .done, title: running.title, detail: text(running)) }.buttonStyle(.card) }
        if let plan = model.activePlan {
            ForEach(open) { item in
                Button { self.open(.unit(plan: plan.id, unit: item.id)) } label: { StartZeile(kind: item.unit.kind, look: look(item.state), title: item.unit.title, detail: text(item)) }.buttonStyle(.card)
            }
        }
        ForEach(activities) { workout in
            Button { self.open(.workout(workout)) } label: { StartZeile(kind: workout.kind, look: .done, title: workout.title ?? workout.kind.name, detail: TrainingText.joined(model.trainingLine(workout))) }.buttonStyle(.card)
        }
        if open.isEmpty, activities.isEmpty, running == nil { nothing }
    }

    @ViewBuilder private var nothing: some View {
        // Ausgeblendetes ist kein Ruhetag.
        if filter != .all { StartFrei(title: filter == .strength ? "Kein Krafttraining" : "Keine Ausdauer", isRest: false) }
        else if model.activePlan?.weekIndex(for: day) != nil { StartFrei(title: "Ruhetag", isRest: true) }
        else { StartFrei(title: day > .today ? "Nichts geplant" : day == .today ? "Noch kein Training" : "Kein Training", isRest: false) }
    }

    private func look(_ state: PlanProgress.State) -> PlanKreis.Look { switch state { case .done: .done; case .skipped: .skipped; case .today, .upcoming, .waiting: .open } }

    private func text(_ session: StrengthSession) -> String {
        let total = session.blocks.flatMap(\.sets).filter(\.kind.countsAsWork).count, isPaused = session.smallBar(at: Date()).stage == .paused
        let start = isPaused ? "Angehalten" : "Läuft seit \(Format.time(session.start))"
        return TrainingText.joined([start, total == 0 ? nil : "\(session.workingSets) von \(TrainingText.count(total, "Satz", "Sätzen"))"].compactMap { $0 })
    }

    private func text(_ item: PlanProgress.Unit) -> String {
        let routine = model.data.routines.first { $0.id == item.unit.routineID }
        let word: String? = switch item.state { case .done: "Erledigt"; case .skipped: "Ausgelassen"; case .today, .upcoming, .waiting: nil }
        return TrainingText.joined([word].compactMap { $0 } + (routine.map(PlanWorte.amount) ?? [PlanText.time(Double(item.unit.targetMinutes))]))
    }
}

/// Kein Training: gestrichelt, weil der Tag noch Platz hat.
private struct StartFrei: View {
    let title: String, isRest: Bool
    var body: some View {
        ZeichenReihe(alignment: .center, spacing: 14) { if isRest { StartZeichen(mark: .rest, size: 41).accessibilityHidden(true) } } content: {
            Text.ganz(title).massSchrift(15).foregroundStyle(Theme.Fitness.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Theme.Space.l).frame(minHeight: 74)
        .overlay { RoundedRectangle(cornerRadius: 27, style: .continuous).strokeBorder(Theme.Fitness.barRim, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
        .accessibilityElement(children: .combine)
    }
}

/// Die letzten Trainings, solange kein Plan läuft und heute noch nichts war.
struct StartLetzte: View {
    @Environment(AppModel.self) private var model
    let open: (StartZiel) -> Void

    var body: some View {
        TrainingAbschnitt("Letzte Trainings") { StartLink("Alle", name: "Alle Trainings") { open(.history) } } content: {
            ForEach(Array(model.trainingHistory.prefix(3))) { workout in
                Button { open(.workout(workout)) } label: {
                    StartZeile(kind: workout.kind, look: .done, title: workout.title ?? workout.kind.name,
                               detail: TrainingText.joined([AuswertungText.day(workout.start)] + model.trainingLine(workout, isShort: true)))
                }
                .buttonStyle(.card)
            }
        }
    }
}

// MARK: Routinen

struct StartRoutinen: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    @Environment(\.dynamicTypeSize) private var typeSize
    let open: (StartZiel) -> Void
    @State private var new: Routine?

    /// Angeheftete zuerst, wie auf der Seite Routinen.
    private var shown: [Routine] { Array(RoutineShelf.sections(model.data.routines, only: nil).flatMap(\.routines).prefix(4)) }

    var body: some View {
        let shown = self.shown
        TrainingAbschnitt("Routinen") {
            if !shown.isEmpty {
                HStack(spacing: Theme.Space.s) {
                    StartLink("Alle", name: "Alle Routinen") { open(.routines) }
                    StartPlus(name: "Neue Routine") { new = Routine(name: "") }
                }
            }
        } content: {
            if shown.isEmpty { empty } else { TrainingKacheln { ForEach(shown) { routine in tile(routine) } } }
        }
        .sheet(item: $new) { routine in RoutineEditor(routine: routine) }
    }

    private func tile(_ routine: Routine) -> some View {
        Button { open(.routine(routine.id)) } label: {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                StartKopf(routine.name).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) { ForEach(PlanWorte.amount(routine), id: \.self) { line in Text.ganz(line).massSchrift(13).foregroundStyle(Theme.Fitness.soft) } }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading).fitnessCard()
        }
        .buttonStyle(.card).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(routine.name).accessibilityValue(PlanWorte.amount(routine).joined(separator: ", "))
    }

    private var empty: some View {
        VStack(spacing: 11) {
            VStack(spacing: 2) {
                Text.ganz("Keine Routinen").massSchrift(16, .semibold).foregroundStyle(Theme.text)
                Text.ganz("Leg eine an und starte sie mit einem Tipp.").massSchrift(15).foregroundStyle(Theme.Fitness.mid)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button { new = Routine(name: "") } label: { Text.ganz("Routine anlegen").massSchrift(15, .semibold) }.buttonStyle(.fitness(.quiet, height: 46))
                Button { flow.startFree(model) } label: { Text.ganz("Leer starten").massSchrift(15, .semibold) }.buttonStyle(.fitness(.quiet, height: 46))
            }
        }
        .frame(maxWidth: .infinity).fitnessCard()
    }
}

// MARK: Belastung

/// Belastung je Art als Tacho mit dem eigenen Bereich.
struct StartBelastung: View {
    @Environment(AppModel.self) private var model
    let open: (StartZiel) -> Void
    var body: some View {
        TrainingAbschnitt("Trainingsbelastung") {
            TrainingKacheln { ForEach(LoadBalance.Kind.allCases) { kind in tile(kind, model.output.analysis?.balance(kind)) } }
        }
    }

    private func tile(_ kind: LoadBalance.Kind, _ balance: LoadBalance?) -> some View {
        let name = kind == .cardio ? "Cardio" : "Muskulär"
        // Mit Trainings, aber noch ohne eigenen Bereich, gibt es einen Wert und keinen Zustand.
        let state = balance.map { $0.state?.trainingName ?? "Noch offen" } ?? "Keine Werte"
        return Button { open(.load(kind)) } label: {
            VStack(alignment: .leading, spacing: 1) {
                StartKopf(name)
                Text.ganz(state).massSchrift(18).foregroundStyle(Theme.Fitness.soft)
                StartTacho(balance: balance).padding(.top, 6)
                Group {
                    if let range = balance?.range {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text.ganz("Optimal:").massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                            Text.ganz("\(range.lowerBound) bis \(range.upperBound)").massSchrift(13, .semibold).foregroundStyle(Theme.text)
                        }
                    } else { Text.ganz(balance == nil ? "Ab dem ersten Training" : "Braucht mehr Trainings").massSchrift(13).foregroundStyle(Theme.Fitness.soft) }
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .multilineTextAlignment(.leading).fitnessCard()
        }
        .buttonStyle(.card).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(name).accessibilityValue(spoken(balance, state))
    }

    private func spoken(_ balance: LoadBalance?, _ state: String) -> String {
        guard let balance else { return "Noch keine Werte" }
        return ["\(Format.number(balance.value)) von \(Format.number(balance.ceiling))", state, balance.range.map { "optimal \($0.lowerBound) bis \($0.upperBound)" }].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Tacho über 240 Grad: außen der eigene Bereich, innen Striche bis zum heutigen Wert.
private struct StartTacho: View {
    let balance: LoadBalance?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var share: Double { balance.map { $0.ceiling > 0 ? min(max($0.value / $0.ceiling, 0), 1) : 0 } ?? 0 }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in dial(scale: geo.size.width / TachoForm.size.width) }
            .aspectRatio(TachoForm.size.width / TachoForm.size.height, contentMode: .fit).frame(maxWidth: 200).frame(maxWidth: .infinity)
    }

    private func dial(scale: CGFloat) -> some View {
        ZStack {
            TachoForm(part: .arc(0, 1)).stroke(Theme.Plan.tick, style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round))
            if let balance, let range = balance.range, balance.ceiling > 0 {
                TachoForm(part: .arc(Double(range.lowerBound) / balance.ceiling, min(1, Double(range.upperBound) / balance.ceiling)))
                    .stroke(Theme.Plan.barDone, style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round))
            }
            TachoForm(part: .ticks(share, 1)).stroke(Theme.Fitness.knob, lineWidth: 2.6 * scale)
            if let balance {
                TachoForm(part: .ticks(0, share)).stroke(Theme.Fitness.unit, lineWidth: 2.6 * scale)
                TachoForm(part: .knob(share)).fill(Theme.raised)
                TachoForm(part: .knob(share)).stroke(Theme.Fitness.caption, lineWidth: 3 * scale)
                label("0", x: 34, scale); label(Format.number(balance.ceiling), x: 126, scale)
            }
            Text(balance.map { Format.number($0.value) } ?? "–").lineLimit(1).minimumScaleFactor(0.5).massSchrift(22, .semibold).foregroundStyle(Theme.text)
                .frame(maxWidth: 76 * scale).position(x: 80 * scale, y: 82 * scale)
        }
        .accessibilityHidden(true)
    }

    private func label(_ text: String, x: CGFloat, _ scale: CGFloat) -> some View {
        Text(text).lineLimit(1).fixedSize().font(.system(size: 11 * scale, weight: .semibold)).foregroundStyle(Theme.Fitness.soft).position(x: x * scale, y: 125 * scale)
    }
}

/// Die Formen des Tachos, gezeichnet auf 160 × 134 Punkt.
private struct TachoForm: Shape {
    enum Part { case arc(Double, Double), ticks(Double, Double), knob(Double) }
    static let size = CGSize(width: 160, height: 134)
    let part: Part

    private func point(_ share: Double, _ radius: Double) -> CGPoint {
        let angle = (150 + 240 * share) * Double.pi / 180
        return CGPoint(x: 80 + radius * cos(angle), y: 82 + radius * sin(angle))
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch part {
        case .arc(let from, let to): path.addArc(center: CGPoint(x: 80, y: 82), radius: 73, startAngle: .degrees(150 + 240 * from), endAngle: .degrees(150 + 240 * to), clockwise: false)
        case .ticks(let from, let to):
            for index in 0...48 {
                let share = Double(index) / 48
                guard share >= from, share <= to else { continue }
                path.move(to: point(share, 52)); path.addLine(to: point(share, 61))
            }
        case .knob(let share):
            let middle = point(share, 56.5)
            path.addEllipse(in: CGRect(x: middle.x - 6.5, y: middle.y - 6.5, width: 13, height: 13))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / Self.size.width, y: rect.width / Self.size.width))
    }
}

// MARK: Ausdauer und Kraft

struct StartAusdauer: View {
    @Environment(AppModel.self) private var model
    let open: (StartZiel) -> Void, edit: () -> Void

    var body: some View {
        if let analysis = model.output.analysis, !analysis.endurance.isEmpty {
            let summary = analysis.enduranceSummary(nil, .month), isEmpty = summary.entries.isEmpty
            TrainingAbschnitt("Ausdauer", detail: "30 Tage") { StartLink("Bearbeiten", name: "Fitness bearbeiten", action: edit) } content: {
                TrainingKacheln {
                    tile(AuswertungText.duration(summary.minutes), "Gesamtdauer", spoken: AuswertungText.spokenDuration(summary.minutes))
                    // Trainings ohne Strecke haben keine von 0 Kilometern.
                    tile(isEmpty || summary.kilometers > 0 ? "\(AuswertungText.kilometers(summary.kilometers)) km" : "–", "Strecke",
                         spoken: isEmpty || summary.kilometers > 0 ? "\(AuswertungText.kilometers(summary.kilometers)) Kilometer" : "keine Angabe")
                }
            }
        } else {
            TrainingAbschnitt("Ausdauer") {
                Button { open(.endurance) } label: {
                    HStack(spacing: 14) {
                        ZeichenReihe(alignment: .center, spacing: 14) { PlanKreis(kind: .running, look: .done) } content: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text.ganz("Noch keine Ausdauer").massSchrift(15, .semibold).foregroundStyle(Theme.text)
                                Text.ganz("Läufe und Radfahrten kommen von selbst aus Apple Health.").massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                            }
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        FitnessPfeil()
                    }
                    .fitnessCard().accessibilityElement(children: .combine)
                }
                .buttonStyle(.card)
            }
        }
    }

    private func tile(_ value: String, _ name: String, spoken: String) -> some View {
        Button { open(.endurance) } label: {
            VStack(alignment: .leading, spacing: 0) {
                StartKopf("Alle Aktivitäten")
                Spacer(minLength: Theme.Space.s)
                Text.ganz(value).massSchrift(20, .semibold).foregroundStyle(Theme.text)
                Text.ganz(name).massSchrift(13).foregroundStyle(Theme.Fitness.caption)
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading).fitnessCard()
        }
        .buttonStyle(.card).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(name) aller Aktivitäten").accessibilityValue(spoken)
    }
}

struct StartKraft: View {
    @Environment(AppModel.self) private var model
    let open: (StartZiel) -> Void, edit: () -> Void

    var body: some View {
        if let analysis = model.output.analysis, !analysis.strength.isEmpty {
            TrainingAbschnitt("Krafttraining", detail: "30 Tage") { StartLink("Bearbeiten", name: "Fitness bearbeiten", action: edit) } content: { tiles(analysis) }
        } else { TrainingAbschnitt("Krafttraining") { tiles(nil) } }
    }

    private func tiles(_ analysis: TrainingAnalysis?) -> some View {
        TrainingKacheln {
            tile(analysis, .sets, unit: "", name: "Sätze gesamt", ziel: .muscles(.sets))
            tile(analysis, .weight, unit: " kg", name: "Gewicht gesamt", ziel: .strength)
        }
    }

    private func tile(_ analysis: TrainingAnalysis?, _ metric: StrengthPeriod.Metric, unit: String, name: String, ziel: StartZiel) -> some View {
        let summary = analysis?.strengthSummary(metric, .month)
        // Trainings ohne Sätze sagen dazu nichts, gar kein Training ist eine echte 0.
        let value = summary?.total.map { "\(Format.number($0))\(unit)" } ?? ((summary?.trainings ?? 0) > 0 ? "–" : "0\(unit)")
        return Button { open(ziel) } label: {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    StartKopf("Alle Muskeln").padding(.bottom, 9)
                    Text.ganz(value).massSchrift(20, .semibold).foregroundStyle(Theme.text)
                    Text.ganz(name).massSchrift(13).foregroundStyle(Theme.Fitness.caption)
                }
                .padding(.horizontal, Theme.Space.l)
                StartKurve(values: analysis?.strengthGrowth(metric, .month) ?? []).padding(.top, 6)
            }
            .multilineTextAlignment(.leading).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.m).fitnessCard(padding: 0)
            .clipShape(.rect(cornerRadius: 27, style: .continuous))
        }
        .buttonStyle(.card).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(name).accessibilityValue(value == "–" ? "keine Angabe" : value)
    }
}

/// Wie die Summe im Zeitraum wuchs, bis an den Rand der Kachel. Ohne Werte nur die gestrichelte Grundlinie.
private struct StartKurve: View {
    let values: [Double]

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let points = self.points(geo.size), ground = geo.size.height * 52 / 60
            Path { path in path.move(to: CGPoint(x: 0, y: ground)); path.addLine(to: CGPoint(x: geo.size.width, y: ground)) }
                .stroke(Theme.Fitness.glass, style: StrokeStyle(lineWidth: 1.5, dash: values.isEmpty ? [4, 5] : []))
            if let last = points.last {
                Path { path in path.addLines(points) }.stroke(Theme.Fitness.curve, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                Circle().fill(Theme.Fitness.curve).frame(width: 10, height: 10).padding(2).background(Theme.raised, in: .circle).position(last)
            }
        }
        .aspectRatio(3, contentMode: .fit).accessibilityHidden(true)
    }

    private func points(_ size: CGSize) -> [CGPoint] {
        guard let sum = values.last, sum > 0, values.count > 1 else { return [] }
        return values.enumerated().map { index, value in
            CGPoint(x: size.width * 164 / 180 * CGFloat(index) / CGFloat(values.count - 1), y: size.height * (52 - 42 * value / sum) / 60)
        }
    }
}

// MARK: Muskeln

/// Die Muskeln, die am längsten noch brauchen, die übrigen stehen dahinter.
struct StartMuskeln: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let open: (StartZiel) -> Void

    var body: some View {
        let items = Array((model.output.analysis?.muscles?.recovery ?? []).prefix(6))
        Button { open(.muscles(.recovery)) } label: {
            VStack(alignment: .leading, spacing: 13) {
                StartKopf("Muskelerholung")
                if items.isEmpty { Text.ganz("Ab dem ersten Training").massSchrift(13).foregroundStyle(Theme.Fitness.soft) } else {
                    let column = GridItem(.flexible(), spacing: 8, alignment: .topLeading)
                    LazyVGrid(columns: typeSize.isAccessibilitySize ? [column] : [column, column], alignment: .leading, spacing: 18) { ForEach(items) { item in cell(item) } }.padding(.bottom, 4)
                }
            }
            .multilineTextAlignment(.leading).fitnessCard()
        }
        .buttonStyle(.card).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("Muskelerholung").accessibilityValue(items.isEmpty ? "Noch keine Werte" : items.map { "\($0.group.name) \(Format.percent($0.freshness))" }.joined(separator: ", "))
    }

    private func cell(_ item: MuscleStatus.Recovery) -> some View {
        let color = item.isReady ? Theme.Analysis.ready : Theme.Analysis.waiting, filled = min(max(Int((item.freshness * 10).rounded()), 1), 10)
        return ZeichenReihe(alignment: .top, spacing: 10) { AuswertungMuskelbild(group: item.group, color: color) } content: {
            VStack(alignment: .leading, spacing: 0) {
                Text.ganz(item.group.name).massSchrift(15, .semibold).foregroundStyle(Theme.text)
                Text.ganz("\(Format.percent(item.freshness)) erholt").massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                HStack(spacing: 3) {
                    ForEach(1...10, id: \.self) { step in
                        RoundedRectangle(cornerRadius: 4).fill(step > filled ? Theme.Plan.tick : color.opacity(step == filled ? 1 : 0.45)).frame(maxWidth: 8).frame(height: 12)
                    }
                }
                .padding(.top, 6)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
