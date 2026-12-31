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
        let isMoved = changesAll && draft.span != original.span
        if isMoved, let problem = draft.span.problem(now: Date()) { return TrainingSpan.text(problem, draft.span) }
        // Sonst stimmte die Zeit in den Sätzen nicht mehr.
        if isMoved, let session = draft.session, session.shift(start: draft.span.start, end: draft.span.end) == nil, let times = session.setTimes {
            return "Die Sätze gingen von \(Format.time(times.lowerBound)) bis \(Format.clock(times.upperBound))."
        }
        // Ohne Sätze steht ein Training da, wenn nur seine Fotos übrig sind.
        return !original.blocks.isEmpty && !draft.blocks.flatMap(\.sets).contains { $0.reps > 0 || ($0.seconds ?? 0) > 0 } ? "Ein Satz braucht Wiederholungen oder eine Dauer." : nil
    }

    /// Name, Tag und Zeit stehen in Apple Health. Gehört der Eintrag dort der Uhr, ändert sie hier niemand.
    private var changesAll: Bool { model.rights(for: workout) == .full }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    facts.padding(.bottom, 3)
                    if let problem { TrainingHinweiszeile(problem) }
                    if changesAll, draft.span != original.span, let other = model.overlap(draft.span, except: workout) { TrainingUeberschneidung(other: other) }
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
            if changesAll { place }
            TrainingAngabe("Anstrengung", value: draft.effort.map { "\(TrainingEffort.index($0) + 1), \(TrainingEffort.word($0))" } ?? "Keine Angabe", symbol: "flame.fill") { open(.effort) }
        }
    }
    @ViewBuilder private var place: some View {
        TrainingAngabe("Name", value: draft.name.isEmpty ? workout.kind.name : draft.name, symbol: workout.kind.trainingSymbol) { open(.name) }
        TrainingAngabe("Tag", value: AuswertungText.day(draft.span.start), symbol: "calendar") { open(.day) }
        TrainingAngabe("Zeit", value: "\(Format.time(draft.span.start)) bis \(Format.time(draft.span.end))", symbol: "stopwatch") { open(.time) }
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

    /// Nur was hier geändert wurde, geht auf den aktuellen Stand: Was inzwischen anderswo dazukam, bleibt.
    private func save() {
        guard problem == nil else { return }
        let effort = draft.effort != original.effort ? draft.effort : nil, blocks = draft.blocks != original.blocks ? draft.blocks : nil
        // Ob Name und Zeit noch gehen, entscheidet `changeSession` und sagt es, wenn nicht.
        let name = draft.name != original.name ? draft.name : nil, span = draft.span != original.span ? draft.span : nil
        if let session = draft.session {
            if let effort { model.setTrainingEffort(effort, for: workout) }
            // Nur die Anstrengung geändert: Der Eintrag in Apple Health bleibt.
            guard blocks != nil || name != nil || span != nil else { dismiss(); return }
            let moving: @MainActor (inout StrengthSession) -> Void = { current in
                if let name, !name.isEmpty { current.title = name }
                if let span { current.retime(start: span.start, end: span.end) }
            }
            model.changeSession(session.id, { current in
                if let blocks { current.blocks = blocks; current.finishEditing() }
            }, moving: name == nil && span == nil ? nil : moving)
        } else {
            model.changeManualWorkout(workout.id) { current in
                if let effort { current.effort = effort }
                if let name { current.title = name.isEmpty ? nil : name }
                if let span { current.start = span.start; current.end = span.end }
            }
        }
        dismiss()
    }
}

/// Zwei Trainings zur selben Zeit, beim Bearbeiten und beim Nachtragen gleich.
struct TrainingUeberschneidung: View {
    let other: Workout
    var body: some View {
        TrainingHinweiszeile("In dieser Zeit gibt es schon ein Training: \(other.title ?? other.kind.name), \(Format.time(other.start)). Überschneiden sie sich zum großen Teil, zählt nur eines davon.", color: Theme.attention)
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
