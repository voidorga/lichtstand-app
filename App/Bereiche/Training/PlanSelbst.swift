import LichtstandKit
import LichtstandUI
import SwiftUI

/// „Plan bauen“: Name, Länge und was an welchem Tag dran ist. `isDraft`: Bearbeitet wird, was die Vorschau zeigt, sonst der eigene Bau.
struct PlanSelbst: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let isDraft: Bool, show: () -> Void, back: () -> Void
    @State private var name = ""
    /// Getippt, aber noch nicht gesichert.
    @State private var isTyped = false
    /// Woche, die gerade zu sehen ist. Sehen alle gleich aus, gilt jede Änderung für alle, bis jemand eine einzelne wählt.
    @State private var chosen: Int?
    @State private var day: PlanTagesziel?
    @State private var next: PlanBearbeitungAmTag?
    /// Tag, der nach dem Blatt für ein weiteres Training noch einmal aufgeht.
    @State private var adding: Int?
    @State private var editing: PlanBearbeitungAmTag?

    private var build: PlanBuild { (isDraft ? model.data.planDraft.result : model.data.planDraft.own) ?? .empty(start: model.day) }
    /// `nil`: alle Wochen zusammen.
    private var week: Int? {
        let build = self.build
        if let chosen { return min(chosen, max(0, build.plan.weeks.count - 1)) }
        return build.isUniform ? nil : 0
    }

    private func change(_ edit: @escaping (inout PlanBuild) -> Void) {
        model.changePlanDraft { draft in
            if isDraft { draft.change(edit) } else { draft.changeOwn(start: model.day, edit) }
        }
    }

    var body: some View {
        let build = self.build
        ScrollView {
            content(build)
        }
        .scrollDismissesKeyboard(.interactively)
        .unterLeisteAusblenden()
        .untenFest { Button(ganz: "Vorschau ansehen", action: preview).buttonStyle(.fitness).disabled(!build.hasUnits).planLeiste() }
        .planGrund()
        .navigationTitle("Plan bauen")
        .planAbbruch("Zurück") { keepName(); back() }
        .onAppear { if !isTyped { name = build.plan.name } }
        .onDisappear(perform: keepName)
        .task(id: name) { if isTyped, (try? await Task.sleep(for: .milliseconds(400))) != nil { keepName() } }
        .sheet(item: $day, onDismiss: { editing = next; next = nil; day = adding.map { PlanTagesziel(weekday: $0, unit: nil, isAlone: false) }; adding = nil }) { goal in
            PlanTagRoutine(goal: goal, build: self.build, take: { set($0, at: goal) }, next: $next, adding: $adding)
        }
        .sheet(item: $editing) { item in editor(item) }
    }

    private func content(_ build: PlanBuild) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text.ganz("Name").font(.footnote).foregroundStyle(Theme.Fitness.soft)
            TextField(leise: "Mein Plan", text: Binding(get: { name }, set: { name = $0; isTyped = true })).font(.headline).foregroundStyle(Theme.text).submitLabel(.done).onSubmit(keepName).accessibilityLabel("Name des Plans")
                .padding(.horizontal, Theme.Space.l).frame(minHeight: 52).background(Theme.Fitness.field, in: .rect(cornerRadius: 22, style: .continuous)).tippKasten()
            length(build)
            HStack {
                Text.ganz("Deine Woche").font(.headline).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Space.s)
                if build.plan.weeks.count > 1, build.hasUnits { weeks(build) }
            }
            .padding(.horizontal, 4).frame(minHeight: 44)
            ForEach(1...7, id: \.self) { weekday in
                let planned = units(weekday, build)
                if planned.isEmpty { rest(weekday) }
                ForEach(planned) { unit in row(unit, build, isAlone: planned.count == 1) }
            }
        }
        .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
    }

    private func preview() { keepName(); show() }
    private func keepName() {
        guard isTyped else { return }
        isTyped = false
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        change { $0.plan.name = clean }
    }

    // MARK: Länge

    private func length(_ build: PlanBuild) -> some View {
        let count = build.plan.weeks.count, layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            Text.ganz("Länge").font(.callout.weight(.semibold)).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Theme.Space.s) {
                Button { change { $0.setLength(count - 1) } } label: { FitnessKreis("minus", size: 36, fill: Theme.Fitness.knob) }.buttonStyle(.tap(.select)).disabled(count <= 1).accessibilityLabel("Eine Woche weniger")
                Text.ganz(PlanWorte.weeks(count)).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text).multilineTextAlignment(.center).frame(minWidth: 84)
                Button { change { $0.setLength(count + 1) } } label: { FitnessKreis("plus", size: 36, fill: Theme.Fitness.knob) }.buttonStyle(.tap(.select)).disabled(count >= TrainingPlan.mostWeeks).accessibilityLabel("Eine Woche mehr")
            }
        }
        .padding(.leading, 6).padding(.top, 6)
    }

    // MARK: Woche

    private func weeks(_ build: PlanBuild) -> some View {
        Menu {
            if build.isUniform { Button("Alle Wochen") { Haptic.select.play(); chosen = nil } }
            // Unterscheiden sie sich, sagt der Knopf, welche gilt: Was in den anderen steht, wird ersetzt.
            else if let week, build.plan.weeks.indices.contains(week), !build.plan.weeks[week].isEmpty { Button("Alle wie \(PlanText.week(week, of: build.plan))") { Haptic.select.play(); change { $0.repeatWeek(week) }; chosen = nil } }
            ForEach(build.plan.weeks.indices, id: \.self) { index in Button("\(PlanText.week(index, of: build.plan))\(build.twin(of: index) == nil ? "" : ", gleich")") { Haptic.select.play(); chosen = index } }
        } label: {
            HStack(spacing: 5) {
                Text.ganz(week.map { PlanText.week($0, of: build.plan) } ?? "Alle Wochen").font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Theme.Fitness.restSign).tapArea(alignment: .trailing)
        }
        .accessibilityLabel("Woche wählen").accessibilityValue(week.map { PlanText.week($0, of: build.plan) } ?? "Alle Wochen")
    }

    private func units(_ weekday: Int, _ build: PlanBuild) -> [PlannedWorkout] {
        let index = week ?? 0
        return build.plan.weeks.indices.contains(index) ? build.plan.weeks[index].filter { $0.weekday == weekday } : []
    }

    private func row(_ unit: PlannedWorkout, _ build: PlanBuild, isAlone: Bool) -> some View {
        Button { day = PlanTagesziel(weekday: unit.weekday, unit: unit, isAlone: isAlone) } label: {
            line(unit.weekday, color: Theme.text) {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(unit.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Text.ganz(build.detail(unit, saved: model.data.routines)).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                }
            } sign: { "list.bullet" }
            .background(Theme.card, in: .rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.card)
    }

    private func rest(_ weekday: Int) -> some View {
        Button { day = PlanTagesziel(weekday: weekday, unit: nil, isAlone: true) } label: {
            line(weekday, color: Theme.Fitness.soft) { Text.ganz("Ruhetag").font(.subheadline).foregroundStyle(Theme.Fitness.soft) } sign: { "plus" }
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.Fitness.rim, lineWidth: 1) }
        }
        .buttonStyle(.card).accessibilityHint("Training hinzufügen")
    }

    private func line(_ weekday: Int, color: Color, @ViewBuilder text: () -> some View, sign: () -> String) -> some View {
        HStack(spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center, spacing: Theme.Space.m) {
                Text.ganz(TrainingText.weekdaysShort[weekday - 1], spoken: TrainingText.weekday(weekday)).font(.subheadline.weight(.semibold)).foregroundStyle(color).frame(minWidth: 26, alignment: .leading)
            } content: { text().multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            Image(systemName: sign()).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.Fitness.soft).frame(width: 20).accessibilityHidden(true)
        }
        .padding(.horizontal, 14).padding(.vertical, Theme.Space.s).tapArea(maxWidth: .infinity).frame(minHeight: 58).contentShape(.rect(cornerRadius: 22, style: .continuous))
    }

    // MARK: Ändern

    /// Ersetzt an diesem Tag eine Einheit oder fügt eine hinzu. `nil`: Ruhetag. Weitere am selben Tag bleiben.
    private func set(_ unit: PlannedWorkout?, at goal: PlanTagesziel, with routine: Routine? = nil) {
        let week = self.week, shown = week ?? 0
        change { build in
            guard build.plan.weeks.indices.contains(shown) else { return }
            if let routine { build.routines.append(routine) }
            func others(_ weekday: Int) -> [PlannedWorkout] { build.plan.weeks[shown].filter { $0.weekday == weekday && $0.id != goal.unit?.id } }
            // Der neue Tag zuerst: So wird eine Routine, die nur umzieht, nicht als unbenutzt weggeräumt.
            let target = unit?.weekday ?? goal.weekday, new = others(target) + [unit].compactMap { $0 }, left = others(goal.weekday)
            build.set(new, weekday: target, week: week)
            if target != goal.weekday { build.set(left, weekday: goal.weekday, week: week) }
        }
    }

    @ViewBuilder private func editor(_ item: PlanBearbeitungAmTag) -> some View {
        switch item.kind {
        case .new(let routine):
            RoutineEditor(routine: routine) { new in set(PlannedWorkout(for: new, weekday: item.goal.weekday), at: item.goal, with: new) }
        case .change(let routine, let isSaved):
            PlanBearbeiter(item: .routine(routine, isSaved: isSaved), change: change)
        case .other(let unit):
            PlanEinheitEditor(entwurf: PlanEinheitEntwurf(week: week ?? 0, unit: unit, isNew: item.goal.unit == nil), save: { set($0, at: item.goal) }, remove: item.goal.unit == nil ? nil : { set(nil, at: item.goal) })
        }
    }
}

/// Ein Tag und was dort gerade steht.
struct PlanTagesziel: Identifiable {
    let weekday: Int, unit: PlannedWorkout?
    /// Daneben steht an diesem Tag kein weiteres Training.
    let isAlone: Bool
    var id: Int { weekday }
}

/// Was nach dem Blatt eines Tages aufgeht.
struct PlanBearbeitungAmTag: Identifiable {
    enum Kind { case new(Routine), change(Routine, isSaved: Bool), other(PlannedWorkout) }
    let id = UUID()
    let goal: PlanTagesziel, kind: Kind
}

/// Was an einem Tag dran ist: eine Routine, etwas anderes oder nichts.
private struct PlanTagRoutine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let goal: PlanTagesziel, build: PlanBuild, take: (PlannedWorkout?) -> Void
    @Binding var next: PlanBearbeitungAmTag?
    @Binding var adding: Int?

    /// Erst die aus diesem Entwurf, dann die eigenen.
    private var routines: [Routine] { build.routines + model.data.routines.filter { saved in !build.routines.contains { $0.id == saved.id } } }

    var body: some View {
        let current = build.routine(goal.unit?.routineID, saved: model.data.routines)
        CompactSheet(TrainingText.weekday(goal.weekday), look: .fitness) {
            VStack(spacing: 9) {
                ForEach(routines) { routine in
                    PlanWahl(routine.name, detail: TrainingText.joined(PlanWorte.amount(routine)), isOn: routine.id == current?.id) { take(PlannedWorkout(for: routine, weekday: goal.weekday)); dismiss() }
                }
            }
        } actions: {
            if let current { Button(ganz: "Übungen ändern") { open(.change(current, isSaved: !build.routines.contains { $0.id == current.id })) }.buttonStyle(.fitness(.quiet)) }
            Button(ganz: "Neue Routine") { open(.new(Routine(name: ""))) }.buttonStyle(.fitness(.quiet))
            Button(ganz: "Andere Sportart") { open(.other(other)) }.buttonStyle(.fitness(.quiet))
            if goal.unit != nil {
                Button(ganz: "Weiteres Training") { adding = goal.weekday; dismiss() }.buttonStyle(.fitness(.quiet))
                Button(ganz: goal.isAlone ? "Ruhetag" : "Training entfernen") { take(nil); dismiss() }.buttonStyle(.fitness(.quiet))
            }
        }
    }

    private var other: PlannedWorkout {
        if let unit = goal.unit, !unit.kind.isStrength { return unit }
        return PlannedWorkout(weekday: goal.weekday, title: "", kind: .running, targetMinutes: 45)
    }
    private func open(_ kind: PlanBearbeitungAmTag.Kind) { next = PlanBearbeitungAmTag(goal: goal, kind: kind); dismiss() }
}
