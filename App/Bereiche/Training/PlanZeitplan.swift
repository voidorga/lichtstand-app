import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alle Wochen eines Plans, eine davon offen mit jedem Tag.
struct PlanZeitplanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let planID: UUID
    /// Womit die Seite aufgeht. Ohne: die laufende Woche.
    var opened: Int?
    @State private var open: Int?
    @State private var isPrepared = false
    @State private var action: PlanAktion?
    @State private var way: PlanWeg?

    var body: some View { PlanHalter(planID: planID) { plan in page(plan, model.planProgress(plan)) } }

    private func page(_ plan: TrainingPlan, _ progress: PlanProgress) -> some View {
        let groups = Self.groups(progress.weeks)
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 11) {
                    ForEach(groups, id: \.first?.index) { group in
                        if let first = group.first {
                            Group { if first.number == nil { PlanRuhewochen(weeks: group, isDated: PlanWochenKopf.dates(first, of: plan) != nil) } else { card(first, plan) } }.id(first.index)
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
            }
            .unterLeisteAusblenden()
            .planGrund()
            .onAppear {
                guard !isPrepared else { return }
                isPrepared = true
                let start = opened ?? progress.current ?? (plan.status == .finished ? progress.weeks.last { $0.done > 0 }?.index : nil) ?? 0
                open = start
                // Erst wenn die Woche offen steht, stimmt ihr Platz.
                // Eine Ruhewoche steht mit den anderen in einer Karte, die heißt wie ihre erste.
                let place = groups.compactMap(\.first?.index).last { $0 <= start } ?? start
                Task { @MainActor in reader.scrollTo(place, anchor: .top) }
            }
        }
        .navigationTitle(plan.name).navigationSubtitle(PlanWorte.since(plan, today: model.day)).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { PlanMenue(plan: plan, progress: progress, action: $action) } }
        .planAktionen(plan, progress, action: $action, way: $way)
        .planWeg($way)
    }

    /// Ruhewochen hintereinander stehen in einer Karte.
    private static func groups(_ weeks: [PlanProgress.Week]) -> [[PlanProgress.Week]] {
        weeks.reduce(into: []) { groups, week in
            if week.number == nil, groups.last?.first.map({ $0.number == nil }) == true { groups[groups.count - 1].append(week) } else { groups.append([week]) }
        }
    }

    private func card(_ week: PlanProgress.Week, _ plan: TrainingPlan) -> some View {
        let isOpen = open == week.index
        return VStack(spacing: 0) {
            Button { withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { open = isOpen ? nil : week.index } } label: {
                PlanWochenKopf(week: week, dates: PlanWochenKopf.dates(week, of: plan, hasYear: true), symbol: isOpen ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(.tap).accessibilityLabel(PlanWochenKopf.spoken(week, of: plan)).accessibilityValue(isOpen ? "Aufgeklappt" : "Zugeklappt")
            if isOpen { ForEach(PlanTagZeile.rows(week, of: plan)) { row in line(row, plan) }.transition(.opacity) }
        }
        .planKarte()
    }

    @ViewBuilder private func line(_ row: PlanTagZeile, _ plan: TrainingPlan) -> some View {
        switch row.content {
        case .unit(let unit): PlanEinheitZeile(plan: plan, item: unit)
        case .extra(let workout): PlanZusatzZeile(workout: workout)
        case .rest(let name): PlanRuheZeile(date: name)
        }
    }
}

/// Eine Zeile im Zeitplan, in der Reihenfolge der Tage.
private struct PlanTagZeile: Identifiable {
    enum Content { case unit(PlanProgress.Unit), extra(Workout), rest(String) }
    let id: String, content: Content

    static func rows(_ week: PlanProgress.Week, of plan: TrainingPlan) -> [PlanTagZeile] {
        let isDated = PlanWochenKopf.dates(week, of: plan) != nil
        // Vorgezogenes, Nachgeholtes und vor dem Verschieben Erledigtes behält seinen Tag, der kann außerhalb dieser Woche liegen.
        func outside(_ isHere: (PlanProgress.Unit) -> Bool) -> [PlanTagZeile] { week.units.filter(isHere).map { PlanTagZeile(id: "\($0.id)", content: .unit($0)) } }
        var rows = outside { $0.day < week.start }
        for offset in 0..<7 {
            let day = week.start.adding(offset), units = week.units.filter { $0.day == day }, extra = week.extra.filter { DayKey($0.start) == day }
            rows += units.map { PlanTagZeile(id: "\($0.id)", content: .unit($0)) } + extra.map { PlanTagZeile(id: "\($0.id)", content: .extra($0)) }
            if units.isEmpty, extra.isEmpty { rows.append(PlanTagZeile(id: "ruhe-\(offset)", content: .rest(isDated ? PlanText.weekdayDate(day) : TrainingText.weekday(offset + 1)))) }
        }
        return rows + outside { $0.day > week.lastDay }
    }
}

/// Grundform einer Zeile: Marke, Datum, Titel und was darunter steht, mit einem feinen Strich darüber.
private struct PlanZeile<Mark: View, Lines: View>: View {
    let mark: Mark, lines: Lines
    init(@ViewBuilder mark: () -> Mark, @ViewBuilder lines: () -> Lines) { self.mark = mark(); self.lines = lines() }
    var body: some View {
        ZeichenReihe(alignment: .center, spacing: 14) { mark } content: {
            VStack(alignment: .leading, spacing: 1) { lines }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .tapArea(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PlanZeilenRand: ViewModifier {
    var isRest = false
    func body(content: Content) -> some View {
        content.padding(.horizontal, Theme.Space.l).padding(.vertical, 11).background(isRest ? Theme.Plan.restRow : .clear)
            .overlay(alignment: .top) { Theme.Plan.line.frame(height: 1).accessibilityHidden(true) }
    }
}

/// Eine Einheit mit ihrem Zustand. Erledigtes öffnet das Training, Offenes die Seite vor dem Start.
struct PlanEinheitZeile: View {
    @Environment(AppModel.self) private var model
    /// Fehlt, wenn der Plan nicht unter Fitness offen ist, sondern als Blatt über dem Gespräch. Dann lässt sich hier nichts beginnen.
    @Environment(TrainingAblauf.self) private var flow: TrainingAblauf?
    @Environment(\.dynamicTypeSize) private var typeSize
    let plan: TrainingPlan, item: PlanProgress.Unit
    var showsState = true

    private var unit: PlannedWorkout { item.unit }
    private var isLive: Bool { flow != nil && plan.status == .active }
    private var routine: Routine? { model.data.routines.first { $0.id == unit.routineID } }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        layout {
            if item.state == .done, let workout = item.workout {
                NavigationLink { TrainingDetailView(workout: workout) } label: { linked }.buttonStyle(.tap).accessibilityValue(doneValue)
            } else if item.state != .done, isLive {
                NavigationLink { VorDemStart(planID: plan.id, unitID: unit.id) } label: { if hasButton { row } else { linked } }.buttonStyle(.tap)
            } else { row.accessibilityElement(children: .combine).accessibilityValue(doneValue) }
            if hasButton { button }
        }
        .modifier(PlanZeilenRand())
    }

    /// Steht „Abgeschlossen“ nicht in der Zeile, sagt es VoiceOver trotzdem.
    private var doneValue: String { item.state == .done && !showsState ? "Abgeschlossen" : "" }
    private var linked: some View { HStack(spacing: Theme.Space.m) { row; TrainingPfeil() } }

    private var row: some View {
        PlanZeile { PlanKreis(kind: unit.kind, look: item.state == .done ? .done : item.state == .skipped ? .skipped : .open) } lines: {
            date.font(.footnote).foregroundStyle(Theme.Fitness.soft)
            Text.ganz(unit.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            if !detail.isEmpty { Text.ganz(detail).font(.footnote).foregroundStyle(Theme.Fitness.soft) }
            if item.state == .done, showsState {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
                    Text.ganz("Abgeschlossen").font(.footnote.weight(.medium))
                }
                .foregroundStyle(Theme.Fitness.doneText)
            }
        }
    }

    @ViewBuilder private var date: some View {
        if item.state == .waiting { Text.ganz(TrainingText.weekday(unit.weekday)) } else {
            let day = PlanText.weekdayDate(item.day)
            if item.day == model.day, item.state != .done {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) { Text.ganz("\(day) ·"); today }
                    VStack(alignment: .leading, spacing: 0) { Text.ganz(day); today }
                }
            } else { Text.ganz(item.workout.map { TrainingText.joined([day, Format.time($0.start)]) } ?? day) }
        }
    }
    private var today: some View { Text.ganz("Heute").fontWeight(.semibold).foregroundStyle(Theme.Fitness.restSign) }

    private var detail: String {
        switch item.state {
        case .done:
            guard let workout = item.workout else { return PlanText.time(Double(unit.targetMinutes)) }
            return PlanWorte.values(workout, minutes: item.reachedMinutes, load: model.output.workoutLoads[workout.id])
        case .skipped: return "Ausgelassen"
        case .today, .upcoming, .waiting: return TrainingText.joined([PlanText.time(Double(unit.targetMinutes))] + (routine.map(PlanWorte.amount) ?? []))
        }
    }

    // MARK: Knopf rechts

    private var isMissed: Bool { item.day < model.day }
    private var hasButton: Bool { isLive && (item.state == .today || item.state == .skipped) }

    @ViewBuilder private var button: some View {
        if item.state == .today {
            let isStrength = unit.kind.isStrength
            Button { flow?.start(unit, plan: plan, day: item.day, model: model) } label: {
                FitnessKreis(isStrength ? "play.fill" : "plus", size: 36, fill: Theme.Fitness.button, hasRim: false)
            }
            .buttonStyle(.tap).accessibilityLabel("\(unit.title) \(isStrength ? "starten" : "eintragen")")
        } else if isMissed {
            Button { flow?.entry = TrainingEintragVorgabe(kind: unit.kind, day: item.day, minutes: unit.targetMinutes, title: unit.title, planID: plan.id, unitID: unit.id) } label: { word("Nachtragen") }
                .buttonStyle(TextButtonStyle(alignment: .trailing)).accessibilityLabel("\(unit.title) nachtragen")
        } else {
            Button { model.changeUnit(unit.id, in: plan) { $0.isSkipped = nil } } label: { word("Doch machen") }
                .buttonStyle(TextButtonStyle(alignment: .trailing)).disabled(model.isWaiting(plan)).accessibilityLabel("\(unit.title) doch machen")
        }
    }
    private func word(_ title: String) -> some View { Text.ganz(title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Fitness.restSign) }
}

extension PlanWorte {
    /// „Belastung 46 · 262 kcal“, ohne gemessene Kalorien mit der Dauer.
    static func values(_ workout: Workout, minutes: Double, load: Double?) -> String {
        let amount = workout.energyKcal.flatMap { $0 >= 1 ? "\(Format.number($0)) kcal" : nil } ?? "\(Int(minutes.rounded())) min"
        return TrainingText.joined([load.map { "Belastung \(Format.number($0))" }, amount].compactMap { $0 })
    }
}

/// Ein Training, das nicht im Plan stand.
private struct PlanZusatzZeile: View {
    @Environment(AppModel.self) private var model
    let workout: Workout
    var body: some View {
        NavigationLink { TrainingDetailView(workout: workout) } label: {
            HStack(spacing: Theme.Space.m) {
                PlanZeile { PlanKreis(kind: workout.kind, look: .done) } lines: {
                    Text.ganz(TrainingText.joined([PlanText.weekdayDate(DayKey(workout.start)), Format.time(workout.start)])).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                    Text.ganz(workout.title ?? workout.kind.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Text.ganz(TrainingText.joined(["Zusätzlich", amount])).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                }
                TrainingPfeil()
            }
        }
        .buttonStyle(.tap).modifier(PlanZeilenRand())
    }
    private var amount: String { workout.trainingKilometers.map { "\(Format.number($0, digits: 1)) km" } ?? "\(Int(model.activeMinutes(of: workout).rounded())) min" }
}

private struct PlanRuheZeile: View {
    let date: String
    var body: some View {
        PlanZeile {
            Text("zZ").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.Fitness.mid).frame(width: 41, height: 41).background(Theme.Plan.restMark, in: .circle).accessibilityHidden(true)
        } lines: {
            Text.ganz(date).font(.footnote).foregroundStyle(Theme.Fitness.soft)
            Text.ganz("Ruhetag").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.soft)
        }
        .modifier(PlanZeilenRand(isRest: true)).accessibilityElement(children: .combine)
    }
}

/// Eine oder mehrere Wochen ohne geplante Trainings, etwa nach einer Pause. Was darin trotzdem war, steht darunter.
private struct PlanRuhewochen: View {
    let weeks: [PlanProgress.Week], isDated: Bool
    var body: some View {
        let extra = isDated ? weeks.flatMap(\.extra) : []
        VStack(spacing: 0) {
            head
            ForEach(extra) { workout in PlanZusatzZeile(workout: workout) }
        }
        .planKarte()
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 1) {
            if isDated, let first = weeks.first, let last = weeks.last { Text.ganz(PlanText.range(first.start, last.lastDay, hasYear: true)).font(.footnote).foregroundStyle(Theme.Fitness.soft) }
            Text.ganz(weeks.count == 1 ? "Ruhewoche" : "\(weeks.count) Ruhewochen").font(.headline).foregroundStyle(Theme.Fitness.mid)
        }
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(Theme.Space.l).accessibilityElement(children: .combine)
    }
}
