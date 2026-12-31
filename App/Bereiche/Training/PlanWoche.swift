import LichtstandKit
import LichtstandUI
import SwiftUI

/// Eine Zahl je Woche in einer wischbaren Reihe, Ruhewochen als „zZ“, die gewählte hell. Auf dem Vorschlag und im Editor dieselbe.
struct Wochenwahl: View {
    let plan: TrainingPlan
    @Binding var selection: Int
    /// Hängt eine Woche an. Ohne: kein Plus am Ende.
    var add: (() -> Void)?

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(plan.weeks.indices, id: \.self) { index in week(index).id(index) }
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
            Text.ganz(PlanText.weekMark(index, of: plan)).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(isOn ? Theme.onAccent : Theme.text)
                .tapSquare().background(isOn ? Theme.selected : Theme.cardStrong, in: .circle)
        }
        .buttonStyle(.plain).accessibilityLabel(PlanText.week(index, of: plan)).accessibilityAddTraits(isOn ? .isSelected : [])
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
                    ToolbarItem(placement: .confirmationAction) { Button("Fertig", action: apply) }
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
