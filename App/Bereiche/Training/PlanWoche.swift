import LichtstandKit
import LichtstandUI
import SwiftUI

/// Eine Zahl je Woche in einer wischbaren Reihe, die gewählte hell. Auf dem Vorschlag, der Planseite und im Editor dieselbe.
struct Wochenwahl: View {
    let count: Int
    @Binding var selection: Int
    /// Anteil der erledigten Einheiten je Woche als Ring. Leer: ohne Ring.
    var shares: [Double] = []
    /// Die laufende Woche, ihre Zahl ist grün.
    var current: Int?
    /// Hängt eine Woche an. Ohne: kein Plus am Ende.
    var add: (() -> Void)?

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(0..<count, id: \.self) { index in week(index).id(index) }
                    if let add {
                        Button(action: add) { Image(systemName: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).tapSquare().overlay { dashes } }
                            .buttonStyle(.tap(nil)).accessibilityLabel("Woche hinzufügen")
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onAppear { reader.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) { _, new in withAnimation(.smooth(duration: 0.25)) { reader.scrollTo(new, anchor: .center) } }
        }
        .fixedSize(horizontal: false, vertical: true).dynamicTypeSize(...DynamicTypeSize.xxLarge).haptic(.select, trigger: selection)
    }

    private var dashes: some View { Circle().strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [5, 4])) }

    private func week(_ index: Int) -> some View {
        let isOn = index == selection
        return Button { selection = index } label: {
            Text.ganz("\(index + 1)").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(isOn ? Theme.onAccent : index == current ? Theme.good : Theme.text)
                .tapSquare().background(isOn ? Theme.selected : Theme.cardStrong, in: .circle)
                .overlay { if shares.indices.contains(index), shares[index] > 0 { MiniRing(shares[index], color: Theme.good, lineWidth: 3, track: .clear) } }
        }
        .buttonStyle(.plain).accessibilityLabel("Woche \(index + 1)").accessibilityValue(spoken(index)).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func spoken(_ index: Int) -> String {
        var parts = index == current ? ["diese Woche"] : []
        if shares.indices.contains(index) { parts.append("\(Int((shares[index] * 100).rounded())) % erledigt") }
        return parts.joined(separator: ", ")
    }
}

/// Der Plan Woche für Woche: oben die Wochen, darunter die gewählte von Montag bis Sonntag. Beginnt in der laufenden.
struct PlanWochen: View {
    @Environment(AppModel.self) private var model
    let plan: TrainingPlan
    @State private var chosen: Int?
    /// Womit ein Plan öffnet, der nicht läuft. Festgehalten, sonst spränge die Seite beim Abhaken weiter.
    @State private var opened: Int?

    /// Entwurf und Vorlage haben noch nichts Erledigtes.
    private var hasProgress: Bool { plan.status != .draft }
    private var hasDates: Bool { plan.status == .active || plan.status == .paused }

    var body: some View {
        let completed = hasProgress ? model.completedUnits(in: plan) : [], current = plan.status == .active ? plan.weekIndex(for: model.day) : nil
        let shown = min(chosen ?? current ?? (plan.status == .active ? start : opened ?? start), max(0, plan.weeks.count - 1))
        TrainingAbschnitt(TrainingText.week(shown)) {
            if hasDates { Text.ganz(dates(shown)) }
        } content: {
            if plan.weeks.count > 1 {
                Wochenwahl(count: plan.weeks.count, selection: Binding(get: { shown }, set: { chosen = $0 }), shares: hasProgress ? shares(completed) : [], current: current)
                    .padding(.bottom, Theme.Space.xs)
            }
            if plan.weeks.indices.contains(shown) {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    ForEach(1...7, id: \.self) { weekday in
                        if weekday > 1 { Divider().overlay(Theme.line) }
                        PlanTag(plan: plan, week: shown, weekday: weekday, completed: completed)
                    }
                }
                .glassCard().id(shown).transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.25), value: shown)
        .onAppear { if opened == nil, plan.status != .active { opened = start } }
        .onChange(of: plan.status) { opened = plan.status == .active ? nil : start }
    }

    /// Ein angehaltener Plan öffnet dort, wo „Fortsetzen“ weitermacht, ein laufender vor dem Beginn vorn und nach dem Ende hinten.
    private var start: Int {
        guard plan.status == .active else { return plan.trainingResumeWeek }
        return model.day < plan.start ? 0 : max(0, plan.weeks.count - 1)
    }

    private func shares(_ completed: Set<UUID>) -> [Double] {
        plan.weeks.map { week in week.isEmpty ? 0 : Double(week.filter { completed.contains($0.id) }.count) / Double(week.count) }
    }

    private func dates(_ index: Int) -> String {
        "\(TrainingText.shortDate(plan.trainingDay(week: index, weekday: 1).start())) bis \(TrainingText.shortDate(plan.trainingDay(week: index, weekday: 7).start()))"
    }
}

/// Ein Wochentag des Plans: links der Tag, daneben seine Einheiten oder der Ruhetag. In sehr großer Schrift steht der Tag darüber.
private struct PlanTag: View {
    @Environment(AppModel.self) private var model
    /// Fehlt, wenn die Seite nicht unter Fitness offen ist, sondern als Blatt über dem Gespräch. Dann gibt es keinen Knopf zum Starten.
    @Environment(TrainingAblauf.self) private var flow: TrainingAblauf?
    @Environment(\.dynamicTypeSize) private var typeSize
    let plan: TrainingPlan, week: Int, weekday: Int, completed: Set<UUID>

    private var units: [PlannedWorkout] { plan.weeks[week].filter { $0.weekday == weekday } }
    private var canTick: Bool { plan.status == .active || plan.status == .paused }
    /// Nur ein laufender Plan hat feste Tage.
    private var day: DayKey? { plan.status == .active ? plan.trainingDay(week: week, weekday: weekday) : nil }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.m))
        layout {
            date
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if units.isEmpty { rest }
                ForEach(units) { unit in row(unit, isCompleted: completed.contains(unit.id)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var date: some View {
        let isToday = day == model.day, name = typeSize.isAccessibilitySize ? TrainingText.weekday(weekday) : TrainingText.weekdaysShort[weekday - 1]
        return VStack(spacing: 1) {
            Text.ganz(name, spoken: isToday ? "Heute, \(TrainingText.weekday(weekday))" : TrainingText.weekday(weekday)).font(.footnote.weight(.semibold)).foregroundStyle(isToday ? Theme.today : Theme.textSoft)
            if let day, !typeSize.isAccessibilitySize {
                Text.ganz("\(day.day)").font(.headline.monospacedDigit()).foregroundStyle(isToday ? Theme.today : Theme.text)
            }
        }
        .frame(minWidth: 28, minHeight: typeSize.isAccessibilitySize ? nil : 44)
    }

    private var rest: some View {
        ZeichenReihe(alignment: .center) { ActivityDot(day.map { $0 < model.day } == true ? .rest : .plannedRest, size: 36) } content: {
            Text.ganz("Ruhetag").font(.subheadline).foregroundStyle(Theme.textFaint)
        }
        .frame(minHeight: 44)
    }

    private func row(_ unit: PlannedWorkout, isCompleted: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center) { ActivityDot(dot(unit.kind, isCompleted: isCompleted), size: 36) } content: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text.ganz(unit.title, spoken: spoken(unit, isCompleted: isCompleted)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Text.ganz(detail(unit)).font(.footnote).foregroundStyle(Theme.textSoft)
                    }
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                if canTick { PlanHaken(unit: unit, planID: plan.id, isCompleted: isCompleted) }
            }
            .frame(minHeight: 44)
            if let flow, let day, day == model.day, !isCompleted {
                let isStrength = unit.kind.isStrength
                Button(ganz: isStrength ? "Starten" : "Eintragen", systemImage: isStrength ? "play.fill" : "plus") { flow.start(unit, plan: plan, day: day, model: model) }
                    .buttonStyle(.trainingNebenBreit).accessibilityLabel("\(unit.title) \(isStrength ? "starten" : "eintragen")")
            }
        }
    }

    /// Ein beendeter Plan hat keinen Haken mehr, der es sagt, und das Zeichen ist für VoiceOver stumm.
    private func spoken(_ unit: PlannedWorkout, isCompleted: Bool) -> String {
        plan.status == .finished ? "\(unit.title), \(isCompleted ? "erledigt" : "nicht erledigt")" : unit.title
    }

    private func dot(_ kind: WorkoutKind, isCompleted: Bool) -> ActivityDot.State {
        if isCompleted { return .done(symbol: kind.trainingSymbol, color: kind.trainingColor) }
        if plan.status == .finished || day.map({ $0 < model.day }) == true { return .missed(symbol: kind.trainingSymbol) }
        return .planned(symbol: kind.trainingSymbol, color: kind.trainingColor)
    }

    /// Dauer und die Routine, wenn sie anders heißt als die Einheit.
    private func detail(_ unit: PlannedWorkout) -> String {
        let routine = unit.routineID.flatMap { id in model.data.routines.first { $0.id == id }?.name }
        return TrainingText.joined([Format.duration(Double(unit.targetMinutes))] + (routine.map { unit.title.hasPrefix($0) ? [] : [$0] } ?? []))
    }
}

struct PlanEinheitEntwurf: Identifiable {
    var id: UUID { unit.id }
    let week: Int, unit: PlannedWorkout, isNew: Bool
}

/// Eine Einheit des Plans: Titel, Tag, Art, Routine, Dauer.
struct PlanEinheitEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let save: (PlannedWorkout) -> Void, remove: (() -> Void)?
    @State private var unit: PlannedWorkout
    @State private var newRoutine: Routine?
    private let isNew: Bool

    init(entwurf: PlanEinheitEntwurf, save: @escaping (PlannedWorkout) -> Void, remove: (() -> Void)?) {
        self.save = save; self.remove = remove; isNew = entwurf.isNew; _unit = State(initialValue: entwurf.unit)
    }

    private var routine: Routine? { model.data.routines.first { $0.id == unit.routineID } }
    private var routines: [(value: UUID?, name: String)] {
        var options: [(value: UUID?, name: String)] = [(nil, "Ohne Routine")]
        for item in model.data.routines { options.append((item.id, item.name)) }
        return options
    }

    var body: some View {
        NavigationStack {
            TrainingSeite { content }
                .scrollDismissesKeyboard(.interactively)
                .trainingScreen()
                .navigationTitle(isNew ? "Neue Einheit" : "Einheit").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Übernehmen", action: apply) }
                }
        }
        .sheet(item: $newRoutine) { routine in
            // Gesichert steht sie in der Liste und gehört gleich zu dieser Einheit.
            RoutineEditor(routine: routine).onDisappear { if model.data.routines.contains(where: { $0.id == routine.id }) { unit.routineID = routine.id } }
        }
    }

    @ViewBuilder private var content: some View {
        HStack(spacing: 14) {
            TrainingSymbol(unit.kind.trainingSymbol, color: unit.kind.trainingColor, size: 44)
            TextField(leise: fallbackTitle, text: $unit.title).font(.title3.weight(.semibold)).foregroundStyle(Theme.text).frame(minHeight: 44).tippKasten().accessibilityLabel("Titel")
        }
        .glassCard()
        weekdays.glassCard()
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            MenueFeld(title: "Art", selection: $unit.kind, options: WorkoutKind.allCases.map { ($0, $0.name) })
            if unit.kind.isStrength {
                Divider().overlay(Theme.line)
                if model.data.routines.isEmpty {
                    Button(ganz: "Routine anlegen", systemImage: "plus") { newRoutine = Routine(name: "") }.buttonStyle(.trainingNebenBreit)
                } else { MenueFeld(title: "Routine", selection: $unit.routineID, options: routines) }
            }
            Divider().overlay(Theme.line)
            Stepper(value: $unit.targetMinutes, in: 10...300, step: 5) { Text.ganz("Dauer: \(Format.duration(Double(unit.targetMinutes)))").foregroundStyle(Theme.text) }
                .frame(minHeight: 44).haptic(.select, trigger: unit.targetMinutes)
        }
        .glassCard()
        if let remove {
            Button(role: .destructive) { remove(); dismiss() } label: { Text.ganz("Einheit löschen").foregroundStyle(Theme.alert) }.buttonStyle(.trainingNebenBreit)
        }
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(1...7, id: \.self) { day in
                let isOn = unit.weekday == day
                Button { unit.weekday = day } label: {
                    Text.ganz(TrainingText.weekdaysShort[day - 1]).font(.subheadline.weight(.semibold)).foregroundStyle(isOn ? Theme.onAccent : Theme.text)
                        .frame(width: 38, height: 38).background(isOn ? Theme.selected : Theme.cardStrong, in: .circle).tapArea(maxWidth: .infinity)
                }
                .buttonStyle(.plain).accessibilityLabel(TrainingText.weekday(day)).accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge).haptic(.select, trigger: unit.weekday)
        .accessibilityElement(children: .contain).accessibilityLabel("Tag")
    }

    private var fallbackTitle: String { unit.kind.isStrength ? routine?.name ?? unit.kind.name : unit.kind.name }

    private func apply() {
        var result = unit
        result.title = unit.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.title.isEmpty { result.title = fallbackTitle }
        if !result.kind.isStrength { result.routineID = nil }
        save(result)
        dismiss()
    }
}
