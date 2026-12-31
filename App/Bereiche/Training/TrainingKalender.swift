import LichtstandKit
import LichtstandUI
import SwiftUI

extension TrainingMeasure {
    var trainingName: String { switch self { case .trainings: "Trainings"; case .load: "Belastung"; case .duration: "Dauer"; case .volume: "Bewegtes Gewicht" } }
    fileprivate var symbol: String { switch self { case .trainings: "checkmark.circle"; case .load: "gauge.with.needle"; case .duration: "clock"; case .volume: "scalemass" } }
}

extension TrainingFilter {
    fileprivate var menuName: String { switch self { case .all: "Kraft und Ausdauer"; case .strength: "Nur Kraft"; case .endurance: "Nur Ausdauer" } }
}

/// Alle Tage auf einen Blick: was war, was geplant ist, und darunter die Tage ab dem gewählten. Der Tag gilt auch auf der Startseite.
struct TrainingKalender: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var day: DayKey
    /// Startet leer, weil `scrollPosition(id:)` einen Startwert nicht übernimmt.
    @State private var month: Int?
    @State private var isFolded = false
    @State private var measure = TrainingMeasure.trainings
    @State private var filter = TrainingFilter.all
    @State private var headHeight: CGFloat = 0
    @State private var page: StartZiel?
    @State private var move: KalenderZiel?
    /// Im Blatt „Starten“ getippt.
    @State private var starting: KalenderZiel?
    @State private var draft: PlanEinheitEntwurf?

    private var months: [TrainingMonth] { let now = TrainingMonth(model.day); return (-12...12).map { now.adding($0) } }
    private var shownMonth: TrainingMonth { isFolded ? TrainingMonth(day) : months.first { $0.id == month } ?? TrainingMonth(day) }
    private var side: CGFloat { 44 * typeSize.frameScale }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headHeight = $0 }
                days.padding(.horizontal, Theme.Space.l).padding(.top, 14).padding(.bottom, Theme.Space.xl)
            }
        }
        .unterLeisteAusblenden().kopfFlaeche(headHeight, color: Theme.Fitness.calendar, radius: 34).pageBackground()
        .fitnessUnten { bottom }
        .navigationBarBackButtonHidden().navigationBarTitleDisplayMode(.inline)
        .toolbar { bar }
        .navigationDestination(item: $page) { page in StartZielSeite(target: page, day: $day) }
        // Gestartet wird erst, wenn das Blatt ganz weg ist, sonst nähme iOS das nächste nicht immer an.
        .sheet(item: $move, onDismiss: startPending) { target in KalenderTagBlatt(target: target) { starting = target } }
        .sheet(item: $draft) { draft in PlanEinheitEditor(entwurf: draft, save: { add($0, week: draft.week) }, remove: nil) }
    }

    private func startPending() {
        guard let target = starting else { return }
        starting = nil
        guard let plan = model.data.plans.first(where: { $0.id == target.planID }), let unit = plan.trainingUnits.first(where: { $0.id == target.unitID }) else { return }
        flow.start(unit, plan: plan, day: target.day, model: model)
    }

    // MARK: Leisten

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { Button("Schließen", systemImage: "xmark") { Haptic.tap.play(); dismiss() } }
        ToolbarItem(placement: .topBarTrailing) {
            Menu { choices } label: {
                HStack(spacing: 6) { Text(measure == .trainings ? "Nach Messwert" : measure.trainingName).lineLimit(1); Image(systemName: "chevron.right").imageScale(.small).accessibilityHidden(true) }
                    .font(.callout.weight(.semibold)).foregroundStyle(Theme.text).fixedSize().padding(.horizontal, Theme.Space.xs)
            }
            .accessibilityLabel("Nach Messwert").accessibilityValue(measure.trainingName)
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) { Menu("Filtern", systemImage: "line.3.horizontal.decrease") { choices }.accessibilityValue(filter.menuName) }
    }

    @ViewBuilder private var choices: some View {
        Picker("Messwert", selection: $measure.haptic(.select)) { ForEach(TrainingMeasure.allCases) { item in Label(item.trainingName, systemImage: item.symbol).lineLimit(1).tag(item) } }.pickerStyle(.inline).labelsHidden()
        Picker("Sportarten", selection: $filter.haptic(.select)) { ForEach(TrainingFilter.allCases) { item in Text(item.menuName).lineLimit(1).tag(item) } }.pickerStyle(.inline).labelsHidden()
    }

    private var bottom: some View {
        HStack {
            Button { show(.today) } label: { Text.ganz("Heute").foregroundStyle(Theme.Fitness.toToday) }.buttonStyle(.fitness(.second, haptic: .select)).fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: Theme.Space.m)
            Button { flow.entry = TrainingEintragVorgabe(day: min(day, .today)) } label: {
                Image(systemName: "plus").font(.system(size: 21, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 54, height: 54)
                    .background(Theme.Fitness.second, in: .circle).overlay { Circle().strokeBorder(Theme.Fitness.buttonRim) }.contentShape(.circle)
            }
            .buttonStyle(.tap).accessibilityLabel("Training nachtragen")
        }
    }

    // MARK: Monat

    private var head: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(reducesMotion ? nil : .smooth) { fold() } } label: {
                HStack(spacing: Theme.Space.s) {
                    Text.ganz(shownMonth.title).massSchrift(23, .semibold).foregroundStyle(Theme.text)
                    Image(systemName: "chevron.up").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Fitness.soft).rotationEffect(.degrees(isFolded ? 180 : 0)).accessibilityHidden(true)
                }
                .tapArea(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.tap).padding(.horizontal, 20).accessibilityHint(isFolded ? "Zeigt den ganzen Monat" : "Zeigt nur eine Woche")
            weekdays.padding(.vertical, 6)
            if isFolded { row((0..<7).map { day.trainingMonday.adding($0) }, KalenderTage(day.trainingMonday, count: 7, measure, filter, model), month: nil) } else { pager }
        }
        .padding(.bottom, 24)
    }

    /// Eingeklappt steht die Woche des gewählten Tages da, aufgeklappt wieder sein Monat.
    private func fold() {
        isFolded.toggle()
        month = nil
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(TrainingText.weekdaysShort.indices, id: \.self) { index in
                Text(TrainingText.weekdaysShort[index]).lineLimit(1).font(.system(size: 13 * typeSize.frameScale, weight: .semibold))
                    .foregroundStyle(index + 1 == DayKey.today.trainingWeekday ? Theme.Fitness.link : Theme.Fitness.unit).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Theme.Space.l).accessibilityHidden(true)
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) { ForEach(months) { month in grid(month).containerRelativeFrame(.horizontal).id(month.id) } }.scrollTargetLayout()
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.paging).scrollPosition(id: $month).defaultScrollAnchor(.center)
        .frame(height: 6 * side + 5)
        .onAppear { if month == nil { month = TrainingMonth(day).id } }
    }

    private func grid(_ month: TrainingMonth) -> some View {
        let days = month.days, marks = KalenderTage(days[0], count: days.count, measure, filter, model)
        return VStack(spacing: 1) { ForEach(0..<6, id: \.self) { week in row(Array(days[(week * 7)..<(week * 7 + 7)]), marks, month: month) } }
    }

    private func row(_ days: [DayKey], _ marks: KalenderTage, month: TrainingMonth?) -> some View {
        HStack(spacing: 0) {
            ForEach(days) { item in
                KalenderTag(day: item, mark: marks.marks[item] ?? .empty, share: measure == .trainings ? nil : marks.shares[item] ?? 0, value: marks.spoken[item], isSelected: item == day) { tap(item) }
                    .opacity(month?.contains(item) == false ? (item < .today ? 0.35 : 0.55) : 1).frame(height: side)
            }
        }
        .padding(.horizontal, Theme.Space.l)
    }

    /// Eine offene Einheit lässt sich verschieben, ein einzelnes Training öffnet sich, sonst zeigt die Liste den Tag.
    private func tap(_ target: DayKey) {
        let isSame = target == day
        day = target
        // Mit Messwert geht es um Zahlen, nicht um den Plan.
        guard measure == .trainings else { return }
        let workouts = model.trainingActivities(on: target).filter { filter.includes($0.kind) }
        if let plan = model.activePlan, target >= model.day {
            let open = model.planProgress(plan).units.filter { $0.day == target && filter.includes($0.unit.kind) && ($0.state == .today || $0.state == .upcoming) }
            if let first = open.first, StartTagesliste.running(on: target, model, flow)?.live?.unitID != first.id { move = KalenderZiel(planID: plan.id, unitID: first.id, day: target); return }
        }
        if workouts.count == 1, let workout = workouts.first, isSame || target < model.day { page = .workout(workout) }
    }

    private func show(_ target: DayKey) {
        withAnimation(reducesMotion ? nil : .smooth) { day = target; month = TrainingMonth(target).id }
    }

    // MARK: Tage darunter

    private var days: some View {
        let units = Dictionary(grouping: model.activePlan.map { model.planProgress($0).units } ?? [], by: \.day)
        return VStack(alignment: .leading, spacing: 18) {
            ForEach((0..<7).map { day.adding($0) }) { item in
                TrainingAbschnitt(title(item)) { plus(item) } content: { StartTagesliste(day: item, units: units[item] ?? [], filter: filter) { page = $0 } }
            }
        }
    }

    /// „Heute, 30. Dezember“, sonst „Do. 31. Dezember“.
    private func title(_ day: DayKey) -> String { day == .today ? "Heute, \(PlanWorte.longDay(day))" : "\(TrainingText.weekdaysShort[day.trainingWeekday - 1]). \(PlanWorte.longDay(day))" }

    @ViewBuilder private func plus(_ day: DayKey) -> some View {
        if day <= .today { StartPlus(name: "Training eintragen") { flow.entry = TrainingEintragVorgabe(day: day) } } else if let plan = model.activePlan, let week = plan.weekIndex(for: day), !plan.isRest(week) {
            StartPlus(name: "Training einplanen") { draft = PlanEinheitEntwurf(week: week, unit: PlannedWorkout(weekday: day.trainingWeekday, title: "", kind: .strength), isNew: true) }
        }
    }

    private func add(_ unit: PlannedWorkout, week: Int) {
        guard let plan = model.activePlan, plan.weeks.indices.contains(week) else { return }
        var next = plan
        next.weeks[week].append(unit)
        model.savePlan(next, since: plan)
    }
}

/// Was die Felder eines Monats zeigen, in einem Zug gerechnet.
@MainActor private struct KalenderTage {
    var marks: [DayKey: TrainingMonth.Mark] = [:]
    /// Nur nach Messwert: Anteil am höchsten Tag und der Wert zum Vorlesen.
    var shares: [DayKey: Double] = [:]
    var spoken: [DayKey: String] = [:]

    init(_ first: DayKey, count: Int, _ measure: TrainingMeasure, _ filter: TrainingFilter, _ model: AppModel) {
        let sessions = Dictionary(grouping: model.finishedSessions) { DayKey($0.start) }, plan = model.activePlan
        var values: [DayKey: Double] = [:]
        for offset in 0..<count {
            let day = first.adding(offset), workouts = model.trainingActivities(on: day, sessions: sessions[day] ?? []), units = plan?.units(on: day) ?? []
            marks[day] = TrainingMonth.mark(day, today: .today, units: units, completed: PlanMatching.completedUnits(units, workouts: workouts), workouts: workouts, isInPlan: plan?.weekIndex(for: day) != nil, filter: filter)
            let shown = workouts.filter { filter.includes($0.kind) }
            guard measure != .trainings, !shown.isEmpty else { continue }
            switch measure {
            case .trainings: break
            case .load:
                let loads = shown.compactMap { model.output.workoutLoads[$0.id] }
                guard !loads.isEmpty else { continue }
                values[day] = StrengthMath.combined(loads: loads); spoken[day] = "Belastung \(Format.number(values[day] ?? 0))"
            case .duration:
                values[day] = shown.reduce(0) { $0 + model.activeMinutes(of: $1) }; spoken[day] = AuswertungText.spokenDuration(values[day] ?? 0)
            case .volume:
                let volume = shown.compactMap { model.strengthSession(for: $0)?.volumeKg }.reduce(0, +)
                guard volume > 0 else { continue }
                values[day] = volume; spoken[day] = "\(Format.number(volume)) Kilogramm"
            }
        }
        shares = TrainingMonth.shares(values)
    }
}

/// Ein Feld im Kalender.
private struct KalenderTag: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: DayKey, mark: TrainingMonth.Mark
    /// `nil`: Es geht um Trainings, sonst der Anteil des Werts.
    let share: Double?
    let value: String?, isSelected: Bool, select: () -> Void

    var body: some View {
        let size = 34 * typeSize.frameScale
        // Haptik: der Stil am Ende des Knopfs
        Button(action: select) {
            Group { if let share { measured(share, size) } else { sign(size) } }
                .frame(width: size, height: size)
                .overlay(alignment: .bottomTrailing) {
                    if day == .today { Circle().fill(Theme.Fitness.link).frame(width: 9, height: 9).padding(2).background(Theme.Fitness.calendar, in: .circle).offset(x: 3, y: 2) }
                }
                .padding(4).background { if isSelected, day != .today { Circle().fill(Theme.Fitness.line) } }
                .tapArea(maxWidth: .infinity)
        }
        .buttonStyle(.tap(.select)).accessibilityElement(children: .ignore)
        .accessibilityLabel("\(TrainingText.day(day)), \(share == nil ? spoken : value ?? "kein Wert")").accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var number: some View { Text("\(day.day)").fixedSize().font(.system(size: 13 * typeSize.frameScale, weight: .semibold).monospacedDigit()) }

    @ViewBuilder private func sign(_ size: CGFloat) -> some View {
        switch mark {
        case .done(let kind): PlanKreis(kind: kind, look: .done, size: size)
        case .planned(let kind): PlanKreis(kind: kind, look: .open, size: size)
        case .skipped(let kind): PlanKreis(kind: kind, look: .skipped, size: size)
        case .plannedRest: number.foregroundStyle(Theme.Fitness.mid).frame(width: size, height: size).overlay { Circle().strokeBorder(Theme.Fitness.barRim, style: StrokeStyle(lineWidth: 2, dash: [4, 4])) }
        case .empty: number.foregroundStyle(day > .today ? Theme.Fitness.unit : Theme.text)
        }
    }

    /// Je mehr, desto kräftiger. Tage ohne Wert bleiben ohne Fläche.
    private func measured(_ share: Double, _ size: CGFloat) -> some View {
        number.foregroundStyle(share == 0 && day > .today ? Theme.Fitness.unit : Theme.text).frame(width: size, height: size)
            .background { if share > 0 { Circle().fill(Theme.Fitness.curve.opacity(0.18 + 0.57 * share)) } }
    }

    private var spoken: String {
        switch mark {
        case .done(let kind): "\(kind.name) erledigt"
        case .planned(let kind): "\(kind.name) geplant"
        case .skipped(let kind): "\(kind.name) ausgelassen"
        case .plannedRest: "Ruhetag"
        case .empty: "kein Training"
        }
    }
}

// MARK: Tag verschieben

/// Eine offene Einheit, die jemand im Kalender angetippt hat, mit dem Tag, an dem sie da lag.
private struct KalenderZiel: Identifiable {
    let planID: UUID, unitID: UUID, day: DayKey
    var id: UUID { unitID }
}

/// Eine Einheit auf einen anderen Tag legen, auslassen oder starten.
private struct KalenderTagBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let target: KalenderZiel, start: () -> Void
    @State private var picked: DayKey?

    var body: some View {
        if let plan = model.data.plans.first(where: { $0.id == target.planID }), let unit = plan.trainingUnits.first(where: { $0.id == target.unitID }) {
            let days = (plan.movableDays(for: unit.id, on: model.day).map { Self.days($0) } ?? []).filter { $0 != target.day }
            let chosen = picked ?? days.first { $0 > target.day } ?? days.first
            CompactSheet(unit.title, subtitle: "\(name(target.day)) · geplant", look: .fitness) {
                if !days.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text.ganz("Verschieben auf").massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 9) { ForEach(days) { day in chip(day, isOn: day == chosen) } }.frame(height: 64 * typeSize.frameScale)
                        }
                        .scrollIndicators(.hidden)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, Theme.Space.s)
                }
            } actions: { actions(plan, unit, chosen) }
        }
    }

    /// Ab dem Tag, der als nächster geht, höchstens vier Wochen: Weiter weg führt der Zeitplan.
    private static func days(_ range: ClosedRange<DayKey>) -> [DayKey] { (0..<28).map { range.lowerBound.adding($0) }.filter { $0 <= range.upperBound } }

    private func name(_ day: DayKey) -> String { "\(TrainingText.weekdaysShort[day.trainingWeekday - 1]). \(PlanWorte.longDay(day))" }

    private func chip(_ day: DayKey, isOn: Bool) -> some View {
        let scale = typeSize.frameScale, isTaken = !model.plannedUnits(on: day).isEmpty
        return Button { picked = day } label: {
            VStack(spacing: 2) {
                Text(TrainingText.weekdaysShort[day.trainingWeekday - 1]).fixedSize().font(.system(size: 13 * scale, weight: .medium))
                Text("\(day.day)").fixedSize().font(.system(size: 17 * scale, weight: .semibold).monospacedDigit())
                Circle().fill(isTaken ? Theme.Fitness.tint : Color.clear).frame(width: 5, height: 5)
            }
            .foregroundStyle(isOn ? Theme.onAccent : Theme.text).frame(width: 52 * scale, height: 64 * scale)
            .background(isOn ? Theme.selected : Theme.Fitness.group, in: .rect(cornerRadius: 20, style: .continuous)).contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.tap(.select)).accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name(day))\(isTaken ? ", dort ist schon ein Training" : "")").accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func actions(_ plan: TrainingPlan, _ unit: PlannedWorkout, _ chosen: DayKey?) -> some View {
        let isWaiting = model.isWaiting(plan)
        if let chosen {
            Button { model.savePlan(plan.moving(unit: unit.id, to: chosen), since: plan); dismiss() } label: { Text.ganz("Auf \(name(chosen)) verschieben") }.buttonStyle(.fitness).disabled(isWaiting)
        }
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(spacing: 9))
        layout {
            Button { model.changeUnit(unit.id, in: plan) { $0.isSkipped = true }; dismiss() } label: { Text.ganz("Auslassen") }.buttonStyle(.fitness(.quiet)).disabled(isWaiting)
            // Ausdauer an einem späteren Tag lässt sich noch nicht eintragen.
            if unit.kind.isStrength || target.day == model.day {
                Button { start(); dismiss() } label: {
                    if unit.kind.isStrength { PlanKnopftext(title: "Starten", symbol: "play.fill") } else { PlanKnopftext(title: "Eintragen", symbol: "plus") }
                }
                .buttonStyle(.fitness(.quiet))
            }
        }
    }
}
