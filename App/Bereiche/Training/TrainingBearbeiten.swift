import Foundation
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein beendetes Training ändern. Arbeitet auf einer Kopie, gesichert wird erst mit „Änderungen sichern“.
struct TrainingBearbeiten: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let workout: Workout, original: Entwurf
    @State private var draft: Entwurf
    @State private var sheet: Blatt?
    @State private var asksDiscard = false
    @FocusState private var focus: SatzFeld?

    private struct Entwurf: Equatable {
        var name: String, span: TrainingSpan, effort: Double?
        /// `nil` bei einem Training ohne Sätze.
        var session: StrengthSession?
        var blocks: [ExerciseBlock] { get { session?.blocks ?? [] } set { session?.blocks = newValue } }
    }
    private enum Blatt: Identifiable, Hashable {
        case name, day, time, effort, exercise(RoutineBlatt)
        var id: Self { self }
    }

    init(workout: Workout, session: StrengthSession?) {
        self.workout = workout
        let editable = session?.editable
        let span = TrainingSpan(start: editable?.start ?? workout.start, end: editable?.end ?? workout.end)
        let draft = Entwurf(name: editable?.title ?? workout.title ?? "", span: span, effort: editable?.effort ?? workout.effort, session: editable)
        original = draft; _draft = State(initialValue: draft)
    }

    private var problem: String? {
        if let problem = draft.span.problem(now: Date()) { return TrainingSpan.text(problem, draft.span) }
        return draft.session != nil && !draft.blocks.flatMap(\.sets).contains { $0.reps > 0 || ($0.seconds ?? 0) > 0 } ? "Ein Satz braucht Wiederholungen oder eine Dauer." : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    facts.padding(.bottom, 3)
                    if let problem { TrainingHinweiszeile(problem) }
                    ForEach(draft.blocks) { block in
                        RoutineUebungKarte(block: binding(block), group: draft.blocks.groupName(of: block), count: draft.blocks.count, isTraining: true, focus: $focus) { perform($0, on: block) }
                    }
                }
                .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xl)
            }
            .scrollDismissesKeyboard(.interactively)
            .unterLeisteAusblenden().pageBackground()
            .fitnessUnten { if focus == nil { FitnessKnopf("Änderungen sichern", action: save).disabled(problem != nil || draft == original) } }
            .untenFest(distance: Theme.Space.s) { input }
            .navigationTitle("Bearbeiten").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: "xmark") { Haptic.tap.play(); if draft == original { dismiss() } else { focus = nil; asksDiscard = true } }
                        .confirmationDialog("Änderungen verwerfen?", isPresented: $asksDiscard, titleVisibility: .visible) {
                            Button("Verwerfen", role: .destructive) { Haptic.tap.play(); dismiss() }
                        }
                }
            }
        }
        .interactiveDismissDisabled(draft != original)
        .sheet(item: $sheet) { sheet in content(sheet) }
    }

    private var facts: some View {
        FitnessGruppe {
            TrainingAngabe("Name", value: draft.name.isEmpty ? workout.kind.name : draft.name, symbol: workout.kind.trainingSymbol) { open(.name) }
            TrainingAngabe("Tag", value: AuswertungText.day(draft.span.start), symbol: "calendar") { open(.day) }
            TrainingAngabe("Zeit", value: "\(Format.time(draft.span.start)) bis \(Format.time(draft.span.end))", symbol: "stopwatch") { open(.time) }
            TrainingAngabe("Anstrengung", value: draft.effort.map { "\(TrainingEffort.index($0) + 1), \(TrainingEffort.word($0))" } ?? "Keine Angabe", symbol: "flame.fill") { open(.effort) }
        }
    }

    // MARK: Übungen

    private func binding(_ block: ExerciseBlock) -> Binding<ExerciseBlock> {
        Binding(get: { draft.blocks.first { $0.id == block.id } ?? block },
                set: { new in if let i = draft.blocks.firstIndex(where: { $0.id == block.id }) { draft.blocks[i] = new } })
    }

    private func perform(_ action: RoutineSchritt, on block: ExerciseBlock) {
        switch action {
        case .addSet: draft.blocks.addSet(to: block.id, timed: TrainingSets.startsTimed(block, model.exercise(block.exerciseID)))
        case .note: open(.exercise(.note(block.id)))
        case .replace: open(.exercise(.replace(block.id)))
        case .link: draft.blocks.linkWithNeighbour(block.id)
        case .unlink: draft.blocks.unlink(block.id)
        case .reorder: open(.exercise(.reorder))
        case .detail: open(.exercise(.detail(block.exerciseID)))
        case .remove: focus = nil; draft.blocks.removeBlock(block.id)
        }
    }

    /// Beim Tippen dieselbe Leiste wie im laufenden Training. Ob ein Satz nach Zeit zählt, steht nach dem Training fest.
    @ViewBuilder private var input: some View {
        if let focus, let block = draft.blocks.block(containing: focus.setID) {
            let exercise = model.exercise(block.exerciseID), weightStep: Double = exercise?.trainingWeightStep ?? 2.5
            KraftEingabe(part: focus.part, stepText: TrainingSets.stepText(focus, block: block, weightStep: weightStep), showsPlates: focus.part == .weight && exercise?.equipment == .barbell, isTimed: nil,
                         step: { up in draft.blocks.step(focus, up: up, weightStep: weightStep) }, plates: openPlates, count: { _ in }, next: next)
                .accessibilityElement(children: .contain).accessibilityIdentifier("leiste-unten")
        }
    }
    private func next() {
        guard let field = focus, field.part == .weight else { focus = nil; return }
        focus = SatzFeld(setID: field.setID, part: .amount)
    }
    private func openPlates() {
        guard let field = focus, let set = draft.blocks.flatMap(\.sets).first(where: { $0.id == field.setID }) else { return }
        open(.exercise(.plates(set.weightKg)))
    }
    /// Schließt zuerst die Tastatur, sonst stünde sie noch hinter dem Blatt.
    private func open(_ new: Blatt) { focus = nil; sheet = new }

    // MARK: Blätter

    @ViewBuilder private func content(_ sheet: Blatt) -> some View {
        switch sheet {
        case .name: TrainingNameBlatt(name: draft.name, prompt: workout.kind.name) { draft.name = $0 }
        case .day:
            let day = DayKey(draft.span.start)
            TrainingTagBlatt(day: day, range: TrainingSpan.days(with: day)) { draft.span = draft.span.moved(to: $0) }
        case .time: TrainingZeitBlatt(span: draft.span, hasEnd: true) { draft.span = $0 }
        case .effort: AnstrengungBlatt(value: draft.effort, isStrength: workout.kind.isStrength) { draft.effort = $0 }
        case .exercise(let inner): content(inner)
        }
    }

    @ViewBuilder private func content(_ sheet: RoutineBlatt) -> some View {
        switch sheet {
        case .replace(let id):
            UebungsAuswahl(title: "Übung tauschen", allowsMany: false) { list in
                // Die Sätze bleiben, wie sie gemacht wurden.
                if let exercise = list.first, let i = draft.blocks.firstIndex(where: { $0.id == id }) { draft.blocks[i].exerciseID = exercise.id }
            }
        case .detail(let id): UebungDetailSheet(exerciseID: id)
        case .plates(let weight): ScheibenRechner(weight: weight)
        case .reorder: TrainingReihenfolge(blocks: draft.blocks, name: draft.name) { draft.blocks = draft.blocks.ordered(by: $0) }
        case .note(let id):
            if let id, let block = draft.blocks.first(where: { $0.id == id }) {
                RoutineNotizBlatt(title: model.exerciseName(block.exerciseID), prompt: "Zum Beispiel Griff oder Sitzhöhe", text: binding(block).note)
            }
        // Nur in einer Routine.
        case .add, .category: EmptyView()
        }
    }

    private func save() {
        guard problem == nil else { return }
        if let effort = draft.effort, effort != original.effort { model.setTrainingEffort(effort, for: workout) }
        if var session = draft.session {
            if !draft.name.isEmpty { session.title = draft.name }
            session.effort = draft.effort
            if draft.span != original.span { session.retime(start: draft.span.start, end: draft.span.end) }
            session.finishEditing()
            model.changeSession(session)
        } else {
            var changed = workout
            changed.title = draft.name.isEmpty ? nil : draft.name; changed.start = draft.span.start; changed.end = draft.span.end; changed.effort = draft.effort
            model.changeManualWorkout(changed)
        }
        dismiss()
    }
}

/// Kurzer Hinweis unter den Angaben, etwa warum sich etwas nicht sichern lässt.
struct TrainingHinweiszeile: View {
    let text: String, color: Color
    init(_ text: String, color: Color = Theme.Fitness.mid) { self.text = text; self.color = color }
    var body: some View {
        Label(ganz: text, systemImage: "info.circle").labelStyle(ZeichenUeberText()).font(.footnote).foregroundStyle(color).multilineTextAlignment(.leading).padding(.horizontal, 6)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}
