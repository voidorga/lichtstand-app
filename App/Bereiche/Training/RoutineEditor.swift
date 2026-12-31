import LichtstandKit
import LichtstandUI
import SwiftUI

/// Routine anlegen oder bearbeiten. Arbeitet auf einer Kopie, gesichert wird erst mit „Sichern“.
struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let original: Routine
    @State private var draft: Routine
    @State private var sheet: RoutineBlatt?
    @State private var asksDiscard = false
    @State private var asksDelete = false
    /// Was vor dem Umschalten zwischen Wiederholungen und Dauer dastand.
    @State private var amounts = SetAmounts()
    @State private var isRenaming = false
    @FocusState private var focus: SatzFeld?
    @FocusState private var isNaming: Bool
    private let saving: ((Routine) -> Void)?

    /// `adding`: kommt beim Öffnen dazu und zählt schon als Änderung. `saving`: Dann geht sie dorthin statt in die Liste der eigenen, etwa in den Entwurf eines Plans.
    init(routine: Routine, adding blocks: [ExerciseBlock] = [], saving: ((Routine) -> Void)? = nil) {
        original = routine; self.saving = saving
        var draft = routine
        draft.blocks += blocks
        _draft = State(initialValue: draft)
    }

    private var isNew: Bool { original.name.isEmpty && original.blocks.isEmpty }
    private var cleanName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !cleanName.isEmpty && !draft.blocks.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView { content.padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xl) }
                .scrollDismissesKeyboard(.interactively)
                .unterLeisteAusblenden().pageBackground()
                .fitnessUnten { if focus == nil, !isNaming { actions } }
                .untenFest(distance: Theme.Space.s) { input }
                .navigationTitle(isNew ? "Neue Routine" : "Routine").navigationBarTitleDisplayMode(.inline)
                .toolbar { bar }
        }
        .interactiveDismissDisabled(draft != original)
        .onChange(of: isNaming) { if !isNaming { isRenaming = false } }
        .sheet(item: $sheet) { sheet in sheetContent(sheet) }
        .rueckfrage("Routine löschen?", isPresented: $asksDelete) {
            Button("Routine löschen", role: .destructive) { Haptic.tap.play(); model.delete(original); dismiss() }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksDelete = false }
        } message: { Text(model.deleteMessage(for: original)) }
    }

    // MARK: Inhalt

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isNew { nameField } else { head }
            // In einer neuen, leeren Routine steht nur, was als Nächstes zu tun ist.
            if !isNew || !draft.blocks.isEmpty || !draft.note.isEmpty { RoutineNotizKnopf(note: draft.note) { open(.note(nil)) }.padding(.top, 2).padding(.bottom, 6) }
            if draft.blocks.isEmpty { empty } else {
                ForEach(Array(draft.blocks.enumerated()), id: \.element.id) { index, block in card(block, at: index) }
            }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Name").font(.footnote).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
            TextField(leise: "z. B. Oberkörper A", text: $draft.name).submitLabel(.done).focused($isNaming).accessibilityLabel("Name der Routine")
                .fitnessFeld().tippKasten($isNaming)
        }
    }

    /// Name, Umfang und Stift. Beim Umbenennen wird aus dem Namen das Feld.
    @ViewBuilder private var head: some View {
        if isNaming || isRenaming || cleanName.isEmpty { nameField } else {
            HStack(spacing: Theme.Space.s) {
                VStack(alignment: .leading, spacing: 3) {
                    Text.ganz(cleanName).scaledFigure(24, relativeTo: .title2).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Text.ganz(facts).font(.subheadline).foregroundStyle(Theme.textSoft)
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button { rename() } label: { FitnessKreis("pencil", size: 36, fill: Theme.Fitness.line, hasRim: false) }.buttonStyle(.tap).accessibilityLabel("Namen ändern")
            }
            .padding(.leading, Theme.Space.xs)
        }
    }
    /// Das Feld muss schon dastehen, bevor es die Eingabe bekommen kann.
    private func rename() {
        isRenaming = true
        Task { isNaming = true }
    }

    private var facts: String {
        let sets = draft.blocks.reduce(0) { $0 + $1.sets.count }
        let minutes: String? = draft.estimatedMinutes.map { "rund \($0) min" }
        return TrainingText.joined([TrainingText.count(draft.blocks.count, "Übung", "Übungen"), TrainingText.count(sets, "Satz", "Sätze"), minutes].compactMap { $0 })
    }

    private var empty: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return VStack(spacing: 0) {
            RoutineBild(routine: nil, size: 56)
            Text.ganz("Noch keine Übungen").font(.system(.title3, weight: .semibold)).foregroundStyle(Theme.text).padding(.top, 14).accessibilityAddTraits(.isHeader)
            Text.ganz("Such dir Übungen aus. Gewicht, Wiederholungen und Pausen trägst du danach ein.").font(.subheadline).foregroundStyle(Theme.Fitness.mid).padding(.top, 6)
            FitnessKnopf("Übung hinzufügen", symbol: "plus") { open(.add) }.padding(.top, 18)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.Space.xl).padding(.top, 34).padding(.bottom, 26)
        .overlay { shape.strokeBorder(Theme.Fitness.barRim, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])).accessibilityHidden(true) }
        .padding(.top, isNew ? 26 : Theme.Space.m)
    }

    @ViewBuilder private func card(_ block: ExerciseBlock, at index: Int) -> some View {
        let isLast = index + 1 == draft.blocks.count
        let isLinked = !isLast && block.supersetGroup != nil && draft.blocks[index + 1].supersetGroup == block.supersetGroup
        RoutineUebungKarte(block: binding(block), group: draft.blocks.groupName(of: block), count: draft.blocks.count, focus: $focus) { perform($0, on: block) }
        if !isLast {
            KraftKette(isLinked: isLinked) {
                if isLinked { draft.blocks.separate(after: block.id) } else { draft.blocks.linkWithNext(block.id) }
            }
        }
    }

    private func binding(_ block: ExerciseBlock) -> Binding<ExerciseBlock> {
        Binding(get: { draft.blocks.first { $0.id == block.id } ?? block },
                set: { new in if let i = draft.blocks.firstIndex(where: { $0.id == block.id }) { draft.blocks[i] = new } })
    }

    // MARK: Leisten

    @ViewBuilder private var actions: some View {
        if draft.blocks.isEmpty { saveButton } else {
            NebenUndHaupt {
                Button { open(.add) } label: { FitnessKnopfText("Übung", symbol: "plus") }.buttonStyle(.fitness(.second)).accessibilityLabel("Übung hinzufügen")
            } main: { saveButton }
        }
    }
    private var saveButton: some View { FitnessKnopf("Sichern", action: save).disabled(!canSave) }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Abbrechen", systemImage: "xmark") { Haptic.tap.play(); if draft == original { dismiss() } else { finishTyping(); asksDiscard = true } }
                .confirmationDialog("Änderungen verwerfen?", isPresented: $asksDiscard, titleVisibility: .visible) {
                    Button("Verwerfen", role: .destructive) { Haptic.tap.play(); dismiss() }
                }
        }
        // Im Entwurf eines Plans gibt es nur, was dort ankommt. Anheften, Kategorie und Löschen träfen die gesicherte Routine in der Liste.
        if !isNew, saving == nil || draft.blocks.count > 1 {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if saving == nil { Button(draft.isPinned == true ? "Lösen" : "Anheften", systemImage: draft.isPinned == true ? "pin.slash" : "pin") { Haptic.tap.play(); draft.isPinned = draft.isPinned == true ? nil : true } }
                    if draft.blocks.count > 1 { Button("Reihenfolge ändern", systemImage: "arrow.up.arrow.down") { Haptic.tap.play(); open(.reorder) } }
                    if saving == nil {
                        Button("Kategorie ändern", systemImage: "square.grid.2x2") { Haptic.tap.play(); open(.category) }
                        // Nach einem freien Training steht hier schon alles, gesichert ist sie aber noch nicht.
                        if model.data.routines.contains(where: { $0.id == original.id }) {
                            Section { Button("Routine löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); finishTyping(); asksDelete = true } }
                        }
                    }
                } label: { Image(systemName: "ellipsis") }
                    .accessibilityLabel("Routine ändern")
            }
        }
    }

    /// Beim Tippen dieselbe Leiste wie im laufenden Training.
    @ViewBuilder private var input: some View {
        if let focus, let block = draft.blocks.block(containing: focus.setID), let set = block.sets.first(where: { $0.id == focus.setID }) {
            let exercise = model.exercise(block.exerciseID), weightStep: Double = exercise?.trainingWeightStep ?? 2.5
            KraftEingabe(part: focus.part, stepText: TrainingSets.stepText(focus, block: block, weightStep: weightStep), showsPlates: focus.part == .weight && exercise?.equipment == .barbell, isTimed: set.isTimed,
                         step: { up in draft.blocks.step(focus, up: up, weightStep: weightStep) }, plates: openPlates, count: { count(byTime: $0, in: block.id) }, next: next)
                .accessibilityElement(children: .contain).accessibilityIdentifier("leiste-unten")
        }
    }
    /// Vom Gewicht zu den Wiederholungen, danach ist der Satz fertig eingetragen.
    private func next() {
        guard let field = focus, field.part == .weight else { finishTyping(); return }
        focus = SatzFeld(setID: field.setID, part: .amount)
    }
    /// Wiederholungen oder Dauer, für alle Sätze der Übung.
    private func count(byTime: Bool, in id: UUID) {
        guard let i = draft.blocks.firstIndex(where: { $0.id == id }) else { return }
        amounts.change(&draft.blocks[i].sets, toSeconds: byTime)
        draft.blocks[i].countingSetAt = Date()
    }
    private func openPlates() {
        guard let field = focus, let set = draft.blocks.flatMap(\.sets).first(where: { $0.id == field.setID }) else { return }
        open(.plates(set.weightKg))
    }
    /// Schließt die Tastatur auch dann, wenn der Name die Eingabe hat.
    private func finishTyping() { focus = nil; isNaming = false }
    /// Schließt zuerst die Tastatur, sonst stünde sie noch hinter dem Blatt.
    private func open(_ new: RoutineBlatt) { finishTyping(); sheet = new }

    // MARK: Handlungen

    private func perform(_ action: RoutineSchritt, on block: ExerciseBlock) {
        switch action {
        case .addSet: draft.blocks.addSet(to: block.id, timed: TrainingSets.startsTimed(block, model.exercise(block.exerciseID)))
        case .note: open(.note(block.id))
        case .replace: open(.replace(block.id))
        case .link: draft.blocks.linkWithNeighbour(block.id)
        case .unlink: draft.blocks.unlink(block.id)
        case .reorder: open(.reorder)
        case .detail: open(.detail(block.exerciseID))
        case .remove: finishTyping(); draft.blocks.removeBlock(block.id)
        }
    }

    @ViewBuilder private func sheetContent(_ sheet: RoutineBlatt) -> some View {
        switch sheet {
        case .add:
            UebungsAuswahl(title: "Übungen", allowsMany: true, goal: "Zur Routine hinzufügen") { list in draft.blocks.append(contentsOf: list.map { model.newBlock(for: $0) }) }
        case .replace(let id):
            UebungsAuswahl(title: "Übung tauschen", allowsMany: false) { list in
                guard let exercise = list.first, let i = draft.blocks.firstIndex(where: { $0.id == id }) else { return }
                let group = draft.blocks[i].supersetGroup
                draft.blocks[i] = model.newBlock(for: exercise)
                draft.blocks[i].supersetGroup = group
            }
        case .detail(let id): UebungDetailSheet(exerciseID: id)
        case .plates(let weight): ScheibenRechner(weight: weight)
        case .reorder: TrainingReihenfolge(blocks: draft.blocks, name: cleanName) { draft.blocks = draft.blocks.ordered(by: $0) }
        case .category: KategorieBlatt(routine: draft) { draft.routineCategory = $0 }
        case .note(let id):
            if let id, let block = draft.blocks.first(where: { $0.id == id }) {
                RoutineNotizBlatt(title: model.exerciseName(block.exerciseID), prompt: "Zum Beispiel Griff oder Sitzhöhe", text: binding(block).note)
            } else {
                RoutineNotizBlatt(title: "Notiz zur Routine", prompt: "Notiz", text: $draft.note)
            }
        }
    }

    private func save() {
        guard canSave else { return }
        var routine = draft
        routine.name = cleanName
        if let saving { saving(routine) } else { model.update(\.routines) { $0.keep(routine) } }
        dismiss()
    }
}

/// Was man an einer Übung der Routine tun kann.
enum RoutineSchritt { case addSet, note, replace, link, unlink, reorder, detail, remove }

/// Blätter über dem Editor. `note(nil)`: die Notiz der Routine selbst.
enum RoutineBlatt: Identifiable, Hashable {
    case add, replace(UUID), detail(String), plates(Double), reorder, category, note(UUID?)
    var id: Self { self }
}

/// Nebenknopf links, Hauptknopf rechts und breiter. In sehr großer Schrift übereinander, der Hauptknopf unten.
private struct NebenUndHaupt<Side: View, Main: View>: View {
    @ViewBuilder let side: () -> Side
    @ViewBuilder let main: () -> Main
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        if typeSize.isAccessibilitySize { VStack(spacing: Theme.Space.s) { side(); main() } } else {
            HStack(spacing: 9) { side().containerRelativeFrame(.horizontal) { width, _ in (width - 49) * 0.417 }; main() }
        }
    }
}

/// „Notiz hinzufügen“ oder die Notiz selbst, ohne Fläche.
private struct RoutineNotizKnopf: View {
    let note: String, action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(ganz: note.isEmpty ? "Notiz hinzufügen" : note, systemImage: "doc.text").labelStyle(ZeichenUeberText()).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.Fitness.bright)
                .multilineTextAlignment(.leading).lineLimit(6).padding(.horizontal, Theme.Space.xs)
                // Eine Zeile ergibt genau die Tippfläche, mehrere behalten denselben Abstand nach oben und unten.
                .padding(.vertical, Theme.Space.m).tapArea()
        }
        .buttonStyle(.tap).accessibilityLabel(note.isEmpty ? "Notiz hinzufügen" : "Notiz zur Routine").accessibilityValue(note).accessibilityHint(note.isEmpty ? "" : "Zum Ändern tippen")
    }
}

/// Eine Notiz schreiben. Sie bleibt auf dem iPhone.
struct RoutineNotizBlatt: View {
    let title: String, prompt: String
    @Binding var text: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    var body: some View {
        CompactSheet(title, look: .fitness) {
            TextField(leise: prompt, text: $text, axis: .vertical).lineLimit(3...8).focused($isFocused).accessibilityLabel("Notiz").foregroundStyle(Theme.text)
                .padding(Theme.Space.m).background(Theme.Fitness.field, in: .rect(cornerRadius: 18, style: .continuous)).tippKasten($isFocused)
        } actions: {
            Button(ganz: "Fertig") { dismiss() }.buttonStyle(.fitness)
        }
        .onAppear { isFocused = true }
    }
}

// MARK: Karte einer Übung

/// Karte einer Übung: Kopf mit Uhr und Menü, Sätze mit Gewicht, Wiederholungen und Pause, darunter „Fortschritt“ und „Satz hinzufügen“.
struct RoutineUebungKarte: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var block: ExerciseBlock
    let group: String?, count: Int
    /// Ein beendetes Training statt einer Routine: Dort gibt es keine Pause für alle Sätze, und „Satz hinzufügen“ steht in der Karte.
    var isTraining = false
    let focus: FocusState<SatzFeld?>.Binding
    let perform: (RoutineSchritt) -> Void

    private static let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
    private var exercise: Exercise? { model.exercise(block.exerciseID) }
    private var name: String { model.exerciseName(block.exerciseID) }
    private var showsWeight: Bool { exercise?.countsRepsOnly != true }
    /// Neben Nummer und Pause bliebe sonst für „112,5“ kein Platz.
    private var isStacked: Bool { typeSize >= .xxxLarge }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                head
                if !block.note.isEmpty {
                    Button { perform(.note) } label: {
                        Text.ganz(block.note).font(.footnote).foregroundStyle(Theme.Fitness.mid).multilineTextAlignment(.leading).lineLimit(6).padding(.vertical, Theme.Space.s).tapArea(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.tap).accessibilityLabel("Notiz zu \(name)").accessibilityValue(block.note)
                }
                if block.sets.isEmpty {
                    Text.ganz("Noch keine Sätze.").font(.subheadline).foregroundStyle(Theme.textSoft).padding(.top, Theme.Space.m)
                } else {
                    if !isStacked { columns.padding(.top, Theme.Space.m) }
                    ForEach(block.sets) { set in
                        RoutineSatz(set: binding(set), title: block.sets.title(of: set), mark: set.kind.trainingMark ?? "\(block.sets.number(of: set))", blockRest: block.restSeconds,
                                    showsWeight: showsWeight, isStacked: isStacked, focus: focus) { block.sets.removeAll { $0.id == set.id } }
                    }
                }
                if isTraining { footButton("Satz hinzufügen", "plus", spoken: "Satz hinzufügen bei \(name)") { perform(.addSet) }.padding(.top, 2).padding(.bottom, -Theme.Space.s) }
            }
            .padding(Theme.Space.l)
            .background(Theme.card, in: Self.shape).overlay { Self.shape.strokeBorder(Theme.Fitness.rimSoft, lineWidth: 1) }
            if !isTraining { foot }
        }
        .background(Theme.Fitness.inner, in: Self.shape).overlay { Self.shape.strokeBorder(Theme.Fitness.glass, lineWidth: 1) }
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    // MARK: Kopf

    @ViewBuilder private var head: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: 0) { UebungsBild(exercise?.equipment); Spacer(minLength: 0); buttons }
                names
            }
        } else {
            HStack(spacing: 10) { UebungsBild(exercise?.equipment); names.frame(maxWidth: .infinity, alignment: .leading); buttons }
        }
    }
    private var names: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text.ganz(name).font(.callout.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Text.ganz(TrainingText.joined([exercise?.equipment.fitnessName, TrainingText.count(block.sets.count, "Satz", "Sätze"), group].compactMap { $0 })).font(.footnote).foregroundStyle(Theme.textSoft)
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    private var buttons: some View { HStack(spacing: -1) { if !isTraining { restMenu }; menu }.padding(.trailing, -5.5) }

    /// Pause für alle Sätze der Übung. Eigene Pausen einzelner Sätze gelten danach nicht mehr.
    private var restMenu: some View {
        let isOn = block.restSeconds > 0
        return Menu {
            Picker("Pause nach jedem Satz", selection: Binding(get: { block.restSeconds }, set: { new in
                var changed = block
                changed.restSeconds = new
                for i in changed.sets.indices { changed.sets[i].restSeconds = nil }
                block = changed
            }).haptic(.select)) {
                ForEach(TrainingText.restChoices(with: block.restSeconds), id: \.self) { seconds in Text(TrainingText.rest(seconds)).tag(seconds) }
            }
        } label: { FitnessKreis("stopwatch", size: 33, fill: isOn ? Theme.Fitness.button : Theme.Fitness.line, hasRim: false) }
            .buttonStyle(.plain).accessibilityLabel("Pause bei \(name)").accessibilityValue(isOn ? TrainingText.spokenTime(block.restSeconds) : "Aus")
    }

    private var menu: some View {
        Menu {
            Button("Notiz zur Übung", systemImage: "doc.text") { Haptic.tap.play(); perform(.note) }
            Button("Übung tauschen", systemImage: "arrow.left.arrow.right") { Haptic.tap.play(); perform(.replace) }
            if block.supersetGroup != nil { Button("Verbindung lösen", systemImage: "link") { Haptic.tap.play(); perform(.unlink) } } else if count > 1 {
                Button("Zu Supersatz verbinden", systemImage: "link") { Haptic.tap.play(); perform(.link) }
            }
            if count > 1 { Button("Reihenfolge ändern", systemImage: "arrow.up.arrow.down") { Haptic.tap.play(); perform(.reorder) } }
            if exercise != nil { Button("Fortschritt ansehen", systemImage: "chart.line.uptrend.xyaxis") { Haptic.tap.play(); perform(.detail) } }
            Section { Button("Übung entfernen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); perform(.remove) } }
        } label: { FitnessKreis("ellipsis", size: 33, fill: Theme.Fitness.line, hasRim: false) }
            .buttonStyle(.plain).accessibilityLabel("Optionen für \(name)")
    }

    // MARK: Sätze

    private var columns: some View {
        HStack(spacing: Theme.Space.s) {
            Text("SATZ").fixedSize().frame(width: RoutineSatz.markWidth)
            if showsWeight { column("KG") }
            column(block.sets.allSatisfy(\.isTimed) ? "SEK." : "WDH.")
            column("PAUSE")
        }
        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
    }
    private func column(_ title: String) -> some View { Text(title).lineLimit(1).frame(maxWidth: .infinity) }

    private func binding(_ set: StrengthSet) -> Binding<StrengthSet> {
        Binding(get: { block.sets.first { $0.id == set.id } ?? set },
                set: { new in if let i = block.sets.firstIndex(where: { $0.id == set.id }) { block.sets[i] = new } })
    }

    // MARK: Fuß

    private var foot: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            if exercise != nil {
                footButton("Fortschritt", "chart.line.uptrend.xyaxis", spoken: "Fortschritt bei \(name)") { perform(.detail) }
                if !typeSize.isAccessibilitySize { Theme.Fitness.open.frame(width: 1, height: 18).accessibilityHidden(true) }
            }
            footButton("Satz hinzufügen", "plus", spoken: "Satz hinzufügen bei \(name)") { perform(.addSet) }
        }
        .padding(.vertical, Theme.Space.xs)
    }
    private func footButton(_ title: String, _ symbol: String, spoken: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(ganz: title, systemImage: symbol).labelStyle(ZeichenUeberText()).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center).padding(.horizontal, Theme.Space.s).tapArea(maxWidth: .infinity)
        }
        .buttonStyle(.tap).accessibilityLabel(spoken)
    }
}

/// Ein Satz der Routine: Nummer, Gewicht, Wiederholungen oder Sekunden und die Pause danach.
private struct RoutineSatz: View {
    @Binding var set: StrengthSet
    /// `title`: zum Vorlesen, „Satz 2“ oder „Aufwärmsatz 1“.
    let title: String, mark: String, blockRest: Int, showsWeight: Bool, isStacked: Bool
    let focus: FocusState<SatzFeld?>.Binding
    let remove: () -> Void

    static let markWidth: CGFloat = 37
    private var isTimed: Bool { self.set.isTimed }
    private var rest: Int { self.set.restSeconds ?? blockRest }

    var body: some View {
        if isStacked {
            VStack(alignment: .leading, spacing: 0) { kindMenu; if showsWeight { weight }; amount; restMenu }.padding(.top, Theme.Space.m)
        } else {
            HStack(spacing: Theme.Space.s) { kindMenu.frame(width: Self.markWidth); if showsWeight { weight }; amount; restMenu }
        }
    }

    // MARK: Felder

    private func box(isFocused: Bool, @ViewBuilder _ content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: Theme.Space.xs, content: content)
            .font(.system(.subheadline, weight: .semibold).monospacedDigit()).foregroundStyle(Theme.text)
            .padding(.horizontal, Theme.Space.xs).frame(maxWidth: .infinity, minHeight: 36)
            .background(Theme.Fitness.picture, in: shape).overlay { if isFocused { shape.strokeBorder(Theme.text, lineWidth: 1.5) } }
            .tapArea(maxWidth: .infinity)
    }
    private func unit(_ name: String) -> some View { Text(name).lineLimit(1).fixedSize().foregroundStyle(Theme.Fitness.unit).accessibilityHidden(true) }

    private func number(_ part: SatzFeld.Part, value: Binding<Double>, decimals: Bool, maximum: Double, name: String, unit text: String?) -> some View {
        let field = SatzFeld(setID: set.id, part: part)
        return box(isFocused: focus.wrappedValue == field) {
            TrainingZahl(value: value, decimals: decimals, maximum: maximum, label: "\(title), \(name)", empty: part == .weight ? "—" : "0", focus: focus, field: field).fixedSize()
            if let text { unit(text) }
        }
        .onTapGesture { Haptic.tap.play(); focus.wrappedValue = field }
    }

    /// In der Spalte steht „KG“ darüber, untereinander gehört die Einheit ins Feld.
    private var weight: some View { number(.weight, value: $set.weightKg, decimals: true, maximum: 999, name: "Gewicht in Kilogramm", unit: isStacked ? "kg" : nil) }
    private var amount: some View {
        number(.amount, value: amountValue, decimals: false, maximum: isTimed ? 3600 : 999, name: isTimed ? "Sekunden" : "Wiederholungen", unit: isTimed ? "Sek." : "Wdh.")
    }
    private var amountValue: Binding<Double> {
        Binding(get: { isTimed ? Double(self.set.seconds ?? 0) : Double(self.set.reps) },
                set: { new in if isTimed { self.set.seconds = Int(new) } else { self.set.reps = Int(new) } })
    }

    // MARK: Menüs

    private var restMenu: some View {
        Menu {
            Picker("Pause nach diesem Satz", selection: Binding(get: { rest }, set: { new in self.set.restSeconds = new == blockRest ? nil : new }).haptic(.select)) {
                ForEach(TrainingText.restChoices(with: rest), id: \.self) { seconds in Text(TrainingText.rest(seconds)).tag(seconds) }
            }
        } label: {
            box(isFocused: false) {
                if isStacked { unit("Pause") }
                Text(rest == 0 ? "Aus" : TrainingText.running(rest)).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.plain).accessibilityLabel("Pause nach \(title)").accessibilityValue(rest == 0 ? "Aus" : TrainingText.spokenTime(rest))
    }

    private var kindMenu: some View {
        Menu {
            Picker("Satzart", selection: $set.kind.haptic(.select)) { ForEach(SetKind.offered, id: \.self) { kind in Text(kind.trainingName).tag(kind) } }
            Button("Satz löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); remove() }
        } label: {
            Text(mark).lineLimit(1).minimumScaleFactor(0.5).font(.system(.subheadline, weight: .semibold).monospacedDigit()).foregroundStyle(self.set.kind == .work ? Theme.text : Theme.Fitness.tintText)
                .frame(width: 34, height: 34).background(Theme.Fitness.picture, in: .circle).tapSquare()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(self.set.kind.countsAsWork ? "\(title), \(self.set.kind.trainingName)" : title).accessibilityHint("Satzart ändern oder Satz löschen")
    }
}
