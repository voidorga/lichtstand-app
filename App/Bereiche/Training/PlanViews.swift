import LichtstandKit
import LichtstandUI
import SwiftUI

extension TrainingPlan {
    /// Häufigste Sportart, gibt dem Plan Symbol und Farbe.
    var trainingMainKind: WorkoutKind {
        let counts = Dictionary(grouping: trainingUnits, by: \.kind).mapValues(\.count)
        return counts.max { ($0.value, $0.key.rawValue) < ($1.value, $1.key.rawValue) }?.key ?? .strength
    }
}

/// Laufender Plan mit kleinem Bogen für die Woche des Tages.
struct PlanKarte: View {
    @Environment(AppModel.self) private var model
    let plan: TrainingPlan, day: DayKey

    var body: some View {
        let completed = model.completedUnits(in: plan), week = plan.weekIndex(for: day).map { plan.weeks[$0] } ?? []
        let done = week.filter { completed.contains($0.id) }.count
        HStack(spacing: 14) {
            PlanMiniBogen(kind: plan.trainingMainKind, share: week.isEmpty ? 0 : Double(done) / Double(week.count))
            VStack(alignment: .leading, spacing: 2) {
                label
                Text.ganz(plan.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(detail(done: done, total: week.count)).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            TrainingPfeil()
        }
        .fitnessKarte(vertical: 13).accessibilityElement(children: .combine)
    }

    @ViewBuilder private var label: some View {
        let font = Font.footnote.weight(.semibold)
        if let index = plan.weekIndex(for: day) {
            Text.ganz(plan.weekNumber(index).map { "Woche \($0)" } ?? "Ruhewoche").font(font).foregroundStyle(Theme.Plan.word)
        } else if day < plan.start {
            Text.ganz("Startet noch").font(font).foregroundStyle(Theme.textSoft)
        } else {
            Text.ganz("Zeitraum vorbei").font(font).foregroundStyle(Theme.attention)
        }
    }

    private func detail(done: Int, total: Int) -> String {
        if plan.weekIndex(for: day) != nil { return total == 0 ? "Kein Training" : "\(done) von \(PlanWorte.trainings(total)) abgeschlossen" }
        return day < plan.start ? "Beginnt am \(TrainingText.fullDate(plan.start.start()))" : "Lief bis \(TrainingText.longDate(plan.lastDay.start())). Tippe, um ihn zu beenden."
    }
}

/// Auswahl des Startmontags: diese und die nächsten Wochen.
struct PlanStartwahl: View {
    @Binding var start: DayKey
    private var mondays: [DayKey] {
        let monday = DayKey.today.trainingMonday
        return Array(Set((0..<8).map { monday.adding($0 * 7) } + [start])).sorted()
    }
    var body: some View {
        MenueFeld(title: "Ab Montag", selection: $start, options: mondays.map { ($0, label($0)) }).font(.subheadline)
    }
    private func label(_ day: DayKey) -> String {
        let monday = DayKey.today.trainingMonday, date = TrainingText.shortDate(day.start())
        return day == monday ? "\(date) (diese Woche)" : day == monday.adding(7) ? "\(date) (nächste Woche)" : date
    }
}

extension TrainingPlan {
    /// Neuer Plan mit denselben Einheiten, alle offen.
    func trainingCopy(start: DayKey, status: Status) -> TrainingPlan {
        var copy = self
        copy.id = UUID(); copy.start = start; copy.status = status
        copy.weeks = weeks.map { week in week.map(\.openCopy) }
        return copy
    }
}

/// Einheit von Hand als erledigt markieren. Hat ein Training sie schon erledigt, steht der Haken fest.
struct PlanHaken: View {
    @Environment(AppModel.self) private var model
    let unit: PlannedWorkout, planID: UUID, isCompleted: Bool

    var body: some View {
        if isCompleted, !unit.isDone {
            mark(true).accessibilityElement().accessibilityLabel("\(unit.title) durch ein Training erledigt")
        } else { button }
    }

    private func mark(_ isOn: Bool) -> some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(isOn ? Theme.good : Theme.textFaint)
            .tapSquare()
    }

    private var button: some View {
        Button { model.setUnit(unit.id, in: planID, done: !unit.isDone) } label: {
            mark(unit.isDone)
        }
        .buttonStyle(.tap(.toggle))
        .accessibilityLabel("\(unit.title) erledigt").accessibilityAddTraits(unit.isDone ? .isSelected : [])
    }
}

/// Einen eigenen Plan bearbeiten. Neue entstehen in `PlanBauen`.
struct PlanEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let original: TrainingPlan
    @State private var draft: TrainingPlan
    @State private var unit: PlanEinheitEntwurf?
    @State private var chosen: Int
    @State private var asksDiscard = false

    init(plan: TrainingPlan) {
        original = plan; _draft = State(initialValue: plan)
        // Beginnt wie die Planseite in der laufenden Woche.
        _chosen = State(initialValue: plan.status == .active ? plan.weekIndex(for: .today) ?? 0 : 0)
    }

    private var cleanName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            TrainingSeite { content }
                .scrollDismissesKeyboard(.interactively)
                .trainingScreen()
                .navigationTitle("Plan").navigationBarTitleDisplayMode(.inline)
                .toolbar { bar }
        }
        .interactiveDismissDisabled(draft != original)
        .sheet(item: $unit) { item in
            PlanEinheitEditor(entwurf: item, save: { store($0, week: item.week) }, remove: item.isNew ? nil : { draft.weeks[item.week].removeAll { $0.id == item.unit.id } })
        }
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            TextField(leise: "Name des Plans", text: $draft.name).font(.title3.weight(.semibold)).frame(minHeight: 44).tippKasten()
            Divider().overlay(Theme.line)
            TextField(leise: "Ziel, z. B. drei Mal Kraft pro Woche", text: $draft.goal, axis: .vertical).font(.subheadline).frame(minHeight: 44).tippKasten()
            // Ein laufender Plan verschiebt sich nur über „Startdatum ändern“, dort behält Erledigtes seinen Tag.
            if original.status == .draft {
                Divider().overlay(Theme.line)
                PlanStartwahl(start: $draft.start)
            }
        }
        .foregroundStyle(Theme.text).glassCard()
        week(shown)
    }

    /// Nach dem Löschen der letzten Woche zeigt die Auswahl sonst ins Leere.
    private var shown: Int { min(chosen, max(0, draft.weeks.count - 1)) }
    private func addWeek() { draft.weeks.append([]); chosen = draft.weeks.count - 1 }

    private func week(_ index: Int) -> some View {
        let canAdd = draft.weeks.count < TrainingPlan.mostWeeks, canDuplicate = draft.canDuplicate(week: index, on: model.day)
        let canRemove = draft.canRemove(week: index, on: model.day, completed: model.completedUnits(in: draft))
        return TrainingAbschnitt(PlanText.week(index, of: draft)) {
            if canAdd || canDuplicate || canRemove {
                Menu {
                    if canDuplicate { Button("Woche duplizieren", systemImage: "plus.square.on.square") { Haptic.tap.play(); duplicateWeek(index) } }
                    if canAdd { Button("Woche hinzufügen", systemImage: "plus") { Haptic.tap.play(); addWeek() } }
                    if canRemove { Button("Woche löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); draft.weeks.remove(at: index) } }
                } label: { Image(systemName: "ellipsis").tapSquare() }
                .accessibilityLabel("Optionen für \(PlanText.week(index, of: draft))")
            }
        } content: {
            Wochenwahl(plan: draft, selection: Binding(get: { shown }, set: { chosen = $0 }), add: canAdd ? { addWeek() } : nil)
                .padding(.bottom, Theme.Space.xs)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ForEach(1...7, id: \.self) { weekday in day(weekday, week: index) }
            }
            .glassCard()
        }
    }

    private func day(_ weekday: Int, week: Int) -> some View {
        let units = draft.weeks.indices.contains(week) ? draft.weeks[week].filter { $0.weekday == weekday } : []
        return HStack(alignment: .top, spacing: Theme.Space.m) {
            Text.ganz(TrainingText.weekdaysShort[weekday - 1], spoken: TrainingText.weekday(weekday)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft).frame(width: 28, height: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                if units.isEmpty { Text("Ruhetag").font(.subheadline).foregroundStyle(Theme.textFaint).frame(minHeight: 44) }
                ForEach(units) { item in
                    Button { unit = PlanEinheitEntwurf(week: week, unit: item, isNew: false) } label: {
                        HStack(spacing: 10) {
                            TrainingSymbol(item.kind.trainingSymbol, color: item.kind.trainingColor, size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text.ganz(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                                Text.ganz(Format.duration(Double(item.targetMinutes))).font(.footnote).foregroundStyle(Theme.textSoft)
                            }
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        .tapArea(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.tap).accessibilityHint("Einheit bearbeiten")
                }
            }
            Spacer(minLength: 0)
            Button { unit = PlanEinheitEntwurf(week: week, unit: PlannedWorkout(weekday: weekday, title: "", kind: .strength), isNew: true) } label: {
                Image(systemName: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).frame(width: 33, height: 33).background(Theme.cardStrong, in: .circle)
                    .tapSquare()
            }
            .buttonStyle(.tap).accessibilityLabel("Einheit am \(TrainingText.weekday(weekday)) hinzufügen")
        }
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Abbrechen") { Haptic.tap.play(); if draft == original { dismiss() } else { asksDiscard = true } }
                .confirmationDialog("Änderungen verwerfen?", isPresented: $asksDiscard, titleVisibility: .visible) { Button("Verwerfen", role: .destructive) { Haptic.tap.play(); dismiss() } }
        }
        ToolbarItem(placement: .confirmationAction) { Button("Sichern", action: { Haptic.tap.play(); save() }).disabled(cleanName.isEmpty || draft.trainingUnits.isEmpty) }
    }

    private func duplicateWeek(_ index: Int) {
        let copy = draft.weeks[index].map(\.openCopy)
        draft.weeks.insert(copy, at: index + 1)
        chosen = index + 1
    }

    private func store(_ item: PlannedWorkout, week: Int) {
        if let i = draft.weeks[week].firstIndex(where: { $0.id == item.id }) { draft.weeks[week][i] = item } else { draft.weeks[week].append(item) }
        draft.weeks[week].sort { $0.weekday < $1.weekday }
    }

    private func save() {
        var plan = draft
        plan.name = cleanName
        model.savePlan(plan, since: original)
        dismiss()
    }
}
