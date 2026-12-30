import LichtstandKit
import LichtstandUI
import SwiftUI

/// Laufendes Krafttraining. Vollbild, der eigene NavigationStack trägt nur die Leiste über der Tastatur.
struct KraftView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var control: KraftSteuerung
    @State private var sheet: KraftBlatt?
    @State private var asksDiscard = false
    @State private var blockToRemove: UUID?
    /// Geräte mit Balken für die Home-Geste halten unten schon Platz frei.
    @State private var hasHomeBar = true
    /// Was vor dem Umschalten zwischen Wiederholungen und Dauer dastand.
    @State private var amounts = SetAmounts()
    @FocusState private var focus: SatzFeld?

    init(session: StrengthSession) { _control = State(initialValue: KraftSteuerung(session: session)) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                page
                    .safeAreaInset(edge: .bottom, spacing: Theme.Space.s) { bottom { showCurrent(reader) } }
                    .onAppear { control.attach(model); setVisible(true); Task { showCurrent(reader) } }
                    // Rollt nur, wenn der Satz nicht zu sehen ist, etwa bei der nächsten Übung im Supersatz.
                    .onChange(of: control.current?.id) { if focus == nil { showCurrent(reader) } }
            }
            .background { KraftGrund(isWorking: control.stage == .working) }
            .umbruchwache()
            .toolbar(.hidden, for: .navigationBar)
            .toolbar { keyboard }
        }
        .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom > 0 } action: { hasHomeBar = $0 }
        .interactiveDismissDisabled()
        .accessibilityAction(.escape) { minimize() }
        .haptic(.success, trigger: control.restEndedCount)
        .haptic(.toggle, trigger: control.checkedCount)
        .haptic(.warning, trigger: control.refusedCount)
        .onDisappear { control.saveNow(); setVisible(false) }
        .onChange(of: scenePhase) { _, phase in if phase != .active { control.saveNow() } }
        .onChange(of: control.restSoundCount) { if model.data.settings.strength.playsSound { KraftTon.play() } }
        .onChange(of: control.restEndedCount) { AccessibilityNotification.Announcement("Pause vorbei").post() }
        .onChange(of: control.hint) { _, hint in if let hint { AccessibilityNotification.Announcement(hint).post() } }
        .sheet(item: $sheet) { sheet in sheetContent(sheet) }
        .rueckfrage("Training verwerfen?", isPresented: $asksDiscard) {
            Button("Verwerfen", role: .destructive) { control.discard(); dismiss() }
            Button("Abbrechen", role: .cancel) { asksDiscard = false }
        } message: { Text("Alle Sätze dieser Einheit gehen verloren.") }
        .rueckfrage("Übung entfernen?", isPresented: Binding(get: { blockToRemove != nil }, set: { if !$0 { blockToRemove = nil } }), presenting: blockToRemove) { id in
            Button("Entfernen", role: .destructive) { control.edit { $0.blocks.removeBlock(id) } }
            Button("Abbrechen", role: .cancel) { blockToRemove = nil }
        } message: { _ in Text("Abgehakte Sätze dieser Übung gehen verloren.") }
    }

    /// Während des Trainings bleibt der Bildschirm an, und das Pausenende kommt als Haptik und Ton.
    private func setVisible(_ visible: Bool) {
        UIApplication.shared.isIdleTimerDisabled = visible
        KraftMitteilung.isTrainingVisible = visible
    }
    private func minimize() { control.saveNow(); dismiss() }
    private func finish() { finishTyping(); sheet = .finish }

    private func showCurrent(_ reader: ScrollViewProxy) {
        guard let id = control.current?.id else { return }
        withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.35)) { reader.scrollTo(id) }
    }

    // MARK: Inhalt

    private var page: some View {
        ScrollView { content.padding(.horizontal, Theme.Space.l).padding(.top, 7).padding(.bottom, Theme.Space.xl) }
            .scrollDismissesKeyboard(.interactively)
            .unterLeisteAusblenden(isBelowPills: true)
            .safeAreaBar(edge: .top) { KraftKopf(control: control, finish: finish) { menu } }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            notes.padding(.bottom, 7)
            if control.session.blocks.isEmpty {
                EmptyNote(symbol: "dumbbell", title: "Noch keine Übung", text: "Füg deine erste Übung hinzu. Werte vom letzten Mal stehen dann schon drin.",
                          actionTitle: "Übung hinzufügen") { sheet = .add }
            } else {
                ForEach(Array(control.session.blocks.enumerated()), id: \.element.id) { index, block in card(block, at: index) }
                Button(ganz: "Übung hinzufügen", systemImage: "plus") { sheet = .add }.buttonStyle(.trainingNebenBreit).padding(.top, Theme.Space.l)
            }
        }
    }

    /// Nebeneinander, solange beide in eine Zeile passen. Ein geschriebener Text bekommt die ganze Breite.
    @ViewBuilder private var notes: some View {
        let reflection = KraftNotizKnopf("Rückblick hinzufügen", symbol: "square.and.pencil", note: control.session.reflection ?? "", name: "Rückblick") { present(.note(.reflection)) }
        let note = KraftNotizKnopf("Notiz hinzufügen", note: control.session.note, name: "Notiz zum Training") { present(.note(.session)) }
        if (control.session.reflection ?? "").isEmpty, control.session.note.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.s) { reflection; note }.fixedSize()
                VStack(alignment: .leading, spacing: 0) { reflection; note }
            }
        } else {
            VStack(alignment: .leading, spacing: 0) { reflection; note }
        }
    }

    @ViewBuilder private func card(_ block: ExerciseBlock, at index: Int) -> some View {
        let blocks = control.session.blocks
        KraftUebungKarte(control: control, block: block, position: index, focus: $focus) { perform($0, on: block.id) }
        if index + 1 < blocks.count {
            let isLinked = block.supersetGroup != nil && blocks[index + 1].supersetGroup == block.supersetGroup
            KraftKette(isLinked: isLinked, group: blocks.groupName(of: block)) {
                control.edit { if isLinked { $0.blocks.separate(after: block.id) } else { $0.blocks.linkWithNext(block.id) } }
            }
        }
    }

    // MARK: Leisten

    private var menu: some View {
        Menu {
            Section {
                Button("Übung hinzufügen", systemImage: "plus") { present(.add) }
                if control.session.blocks.count > 1 { Button("Übungen sortieren", systemImage: "arrow.up.arrow.down") { present(.reorder) } }
            }
            Section {
                if control.isPaused { Button("Training fortsetzen", systemImage: "play") { control.resume() } } else { Button("Training pausieren", systemImage: "pause") { control.pause() } }
                Button("Training verkleinern", systemImage: "chevron.down") { minimize() }
                Button("Einstellungen", systemImage: "gearshape") { present(.settings) }
            }
            Button("Training verwerfen", systemImage: "trash", role: .destructive) { finishTyping(); asksDiscard = true }
        } label: { KraftKreis("ellipsis") }
            .buttonStyle(.plain).accessibilityLabel("Mehr zum Training")
    }

    /// Beim Tippen macht die Leiste der Tastatur Platz, ein Hinweis bleibt darüber stehen. Ohne Sätze gibt es nichts zu starten.
    @ViewBuilder private func bottom(show: @escaping () -> Void) -> some View {
        let showsBar = focus == nil && control.doneSets + control.openSets > 0
        if showsBar || control.hint != nil {
            VStack(spacing: Theme.Space.s) {
                if let hint = control.hint { KraftHinweis(text: hint) }
                if showsBar { KraftLeiste(control: control, pulse: nil, press: pressMain, show: show) }
            }
            .padding(.horizontal, 20).padding(.bottom, hasHomeBar ? 0 : Theme.Space.m)
            .accessibilityElement(children: .contain).accessibilityIdentifier("leiste-unten")
        }
    }
    private func pressMain() {
        switch control.stage {
        case .paused: control.resume()
        case .allDone: finish()
        case .working: focus = control.finishSet()
        case .ready, .resting: if let next = control.current { control.start(next.id) }
        }
    }

    private var weightStep: Double {
        guard let focus, let block = control.session.blocks.block(containing: focus.setID) else { return 2.5 }
        return model.exercise(block.exerciseID)?.trainingWeightStep ?? 2.5
    }
    private var keyboard: some ToolbarContent {
        TrainingTastatur(field: focus, stepText: stepText, showsPlates: showsPlates, isLast: nextField == nil, timed: timed,
                         step: { up in step(up) },
                         plates: { openPlates() },
                         next: { focus = nextField },
                         done: { finishTyping() })
    }
    private var nextField: SatzFeld? { focus.flatMap { control.session.blocks.field(after: $0, weightless: model.weightless) } }
    /// Umschalter zwischen Wiederholungen und Dauer. Er gilt für alle offenen Sätze der Übung.
    private var timed: Binding<Bool>? {
        guard let focus, focus.part == .amount, let block = control.session.blocks.block(containing: focus.setID), let set = block.sets.first(where: { $0.id == focus.setID }), !set.done else { return nil }
        return Binding(get: { set.isTimed }, set: { new in
            control.edit { session in if let i = session.blocks.firstIndex(where: { $0.id == block.id }) { amounts.change(&session.blocks[i].sets, toSeconds: new) } }
        })
    }
    private func finishTyping() {
        focus = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    private var stepText: String {
        guard let focus, let block = control.session.blocks.block(containing: focus.setID) else { return "" }
        return TrainingSets.stepText(focus, block: block, weightStep: weightStep)
    }
    private var showsPlates: Bool {
        guard let focus, focus.part == .weight, let block = control.session.blocks.block(containing: focus.setID) else { return false }
        return model.exercise(block.exerciseID)?.equipment == .barbell
    }
    private func step(_ up: Bool) {
        guard let field = focus else { return }
        let amount = weightStep
        control.edit { $0.blocks.step(field, up: up, weightStep: amount) }
    }
    private func openPlates() {
        guard let field = focus, let set = control.session.blocks.flatMap(\.sets).first(where: { $0.id == field.setID }) else { return }
        present(.plates(set.weightKg))
    }

    // MARK: Aktionen

    /// Schließt zuerst die Tastatur, sonst stünde sie noch hinter dem Blatt.
    private func present(_ new: KraftBlatt) { finishTyping(); sheet = new }

    private func perform(_ action: KraftSchritt, on id: UUID) {
        switch action {
        case .press(let set):
            if set.done { control.reopen(set.id) } else if control.session.runningSet?.setID == set.id { focus = control.finishSet() } else { focus = nil; control.start(set.id) }
        case .addSet:
            let timed = control.block(id).map { TrainingSets.startsTimed($0, model.exercise($0.exerciseID)) } ?? false
            control.edit { $0.blocks.addSet(to: id, timed: timed) }
        case .note: present(.note(.exercise(id)))
        case .moveUp: control.edit { $0.blocks.shift(id, by: -1) }
        case .moveDown: control.edit { $0.blocks.shift(id, by: 1) }
        case .reorder: present(.reorder)
        case .skip: control.skip(id)
        case .linkNext: control.edit { $0.blocks.linkWithNext(id) }
        case .unlink: control.edit { $0.blocks.unlink(id) }
        case .replace: present(.replace(id))
        case .remove:
            if control.block(id)?.sets.contains(where: \.done) == true { finishTyping(); blockToRemove = id } else { control.edit { $0.blocks.removeBlock(id) } }
        case .detail: if let block = control.block(id) { present(.detail(block.exerciseID)) }
        case .plates(let weight): present(.plates(weight))
        }
    }

    @ViewBuilder private func sheetContent(_ sheet: KraftBlatt) -> some View {
        switch sheet {
        case .add: UebungsAuswahl(title: "Übungen", allowsMany: true) { control.add($0) }
        case .replace(let id):
            UebungsAuswahl(title: "Übung tauschen", allowsMany: false) { if let exercise = $0.first { control.replaceExercise(in: id, with: exercise) } }
        case .detail(let id): UebungDetailSheet(exerciseID: id)
        case .plates(let weight): ScheibenRechner(weight: weight)
        case .reorder: TrainingReihenfolge(blocks: control.session.blocks, name: control.session.title) { blocks in control.edit { $0.blocks = blocks } }
        case .finish: KraftAbschluss(control: control, close: { self.sheet = nil; dismiss() })
        case .settings: KraftEinstellungen()
        case .note(let topic): KraftNotizBlatt(control: control, topic: topic)
        }
    }
}

/// Blätter über dem laufenden Training.
enum KraftBlatt: Identifiable, Hashable {
    case add, replace(UUID), detail(String), plates(Double), reorder, finish, settings, note(KraftNotiz)
    var id: Self { self }
}

extension Exercise {
    /// Übliche Sprünge je Gerät.
    var trainingWeightStep: Double {
        switch equipment { case .barbell, .machine, .cable: 2.5; case .dumbbell, .kettlebell: 2; case .bodyweight, .band, .other: 1 }
    }
}

extension TrainingSets {
    static func stepText(_ field: SatzFeld, block: ExerciseBlock, weightStep: Double) -> String {
        if field.part == .weight { return TrainingText.weight(weightStep) }
        return block.sets.first { $0.id == field.setID }?.seconds == nil ? "1" : "5"
    }
}

/// Zusammenfassung vor dem Sichern.
struct KraftAbschluss: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let control: KraftSteuerung, close: () -> Void
    @State private var effort: Double?
    @State private var note: String
    @State private var end: Date
    private let openedAt = Date()

    init(control: KraftSteuerung, close: @escaping () -> Void) {
        self.control = control; self.close = close
        _note = State(initialValue: control.session.note); _end = State(initialValue: control.suggestedEnd)
    }

    private var result: StrengthSession { control.result(end: end, effort: effort, note: note) }

    var body: some View {
        NavigationStack {
            TrainingSeite {
                if control.doneSets == 0 { nothingDone } else { summary(result) }
            }
            .scrollDismissesKeyboard(.interactively)
            .trainingScreen()
            .navigationTitle(control.doneSets == 0 ? "Training beenden" : "Geschafft").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zurück") { dismiss() } } }
        }
    }

    @ViewBuilder private var nothingDone: some View {
        EmptyNote(symbol: "checkmark.circle", title: "Noch kein Satz abgehakt",
                  text: "Gespeichert werden nur erledigte Sätze. Geh zurück und hak sie ab, oder verwirf die Einheit.",
                  actionTitle: "Zurück zum Training") { dismiss() }
        Button(ganz: "Einheit verwerfen", role: .destructive) { control.discard(); close() }
            .buttonStyle(TextButtonStyle()).foregroundStyle(Theme.alert).frame(maxWidth: .infinity)
    }

    @ViewBuilder private func summary(_ done: StrengthSession) -> some View {
        let sets = done.blocks.flatMap(\.sets).count, minutes = done.activeSeconds(from: done.start, to: done.end ?? end) / 60
        VStack(spacing: Theme.Space.m) {
            TrainingSymbol("checkmark", color: Theme.good, size: 72)
            PageTitle(done.title, subtitle: Format.duration(minutes), alignment: .center)
        }
        TrainingWerte(values: [TrainingWerte.Wert("Sätze", "\(sets)"), TrainingWerte.Wert("Übungen", "\(done.blocks.count)"), TrainingWerte.Wert("Volumen", Format.number(done.volumeKg), unit: "kg")]).glassCard()
        bests(model.newBests(in: done))
        TrainingAbschnitt("Anstrengung") { TrainingAnstrengung(value: $effort).glassCard() }
        TrainingAbschnitt("Ende und Notiz") {
            if openedAt.timeIntervalSince(end) > 60 { InfoButton("Ende", "Das Ende liegt vor jetzt. Ohne eigene Änderung ist es dein letzter abgehakter Satz.") }
        } content: {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                DatePicker("Ende", selection: $end, in: done.start...max(done.start, openedAt), displayedComponents: [.date, .hourAndMinute]).foregroundStyle(Theme.text).tint(Theme.accent)
            }
            .glassCard()
            TextField(leise: "Notiz zum Training", text: $note, axis: .vertical).foregroundStyle(Theme.text).glassCard().tippKasten()
        }
        VStack(spacing: Theme.Space.m) {
            if control.openSets > 0 {
                Text.ganz("\(TrainingText.count(control.openSets, "offener Satz wird", "offene Sätze werden")) nicht gespeichert.").font(.footnote).foregroundStyle(Theme.textSoft)
            }
            TrainingHauptknopf("Training sichern", symbol: "checkmark") { control.finish(result); close() }
        }
    }

    @ViewBuilder private func bests(_ list: [TrainingBest]) -> some View {
        if !list.isEmpty {
            TrainingAbschnitt("Neue Bestwerte") {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    ForEach(list) { best in TrainingZeile(symbol: "trophy.fill", title: best.name, detail: best.text, color: Theme.strength) }
                }
                .glassCard()
            }
        }
    }
}

/// Welche Scheiben auf jede Seite der Stange kommen.
struct ScheibenRechner: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("training.stange") private var bar = 20.0
    @AppStorage("training.scheiben") private var stored = "25;20;15;10;5;2.5;1.25"
    @State private var weight: Double
    @FocusState private var focus: SatzFeld?
    @State private var field = SatzFeld(setID: UUID(), part: .weight)
    private static let sizes: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25, 0.5]
    private static let bars: [Double] = [20, 15, 10, 7.5]

    init(weight: Double) { _weight = State(initialValue: weight) }

    private var available: [Double] { stored.split(separator: ";").compactMap { Double($0) }.sorted(by: >) }
    private var plates: [Double] { weight > bar ? StrengthMath.plates(for: weight, bar: bar, available: available).sorted(by: >) : [] }
    private var reached: Double { bar + 2 * plates.reduce(0, +) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    target
                    result
                    choices
                }
                .padding(Theme.Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .unterLeisteAusblenden().trainingScreen(Theme.strength)
            .navigationTitle("Scheiben").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Schließen") { dismiss() } }
                TrainingTastatur(field: focus, stepText: "2,5", showsPlates: false, isLast: true, step: { up in weight = min(max(weight + (up ? 2.5 : -2.5), 0), 999) },
                                 plates: { focus = nil }, next: { focus = nil }, done: { focus = nil })
            }
        }
        .blattHoehe([.medium, .large])
    }

    private var target: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack {
                Text.ganz("Zielgewicht").foregroundStyle(Theme.text)
                Spacer()
                TrainingZahlenfeld(value: $weight, decimals: true, maximum: 999, label: "Zielgewicht in Kilogramm", focus: $focus, field: field).frame(width: 110)
                Text("kg").foregroundStyle(Theme.textSoft)
            }
            Picker("Stange", selection: $bar) { ForEach(Self.bars, id: \.self) { size in Text.ganz("\(TrainingText.weight(size)) kg").tag(size) } }
                .pickerStyle(.segmented).accessibilityLabel("Gewicht der Stange")
        }
        .glassCard()
    }

    @ViewBuilder private var result: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if weight < bar {
                Text.ganz("Das Ziel ist leichter als die Stange.").foregroundStyle(Theme.text)
            } else if plates.isEmpty {
                Text.ganz(weight == bar ? "Nur die Stange, keine Scheiben." : "Mit den gewählten Scheiben geht nur die leere Stange.").foregroundStyle(Theme.text)
            } else {
                Text("Je Seite").font(.footnote).foregroundStyle(Theme.textSoft)
                sleeve
                Text.ganz(plates.map { TrainingText.weight($0) }.joined(separator: " + ") + " kg").scaledFigure(24).foregroundStyle(Theme.text)
            }
            if weight > bar, abs(reached - weight) > 0.001 {
                Text.ganz("Genau geht es nicht. Damit kommst du auf \(TrainingText.weight(reached)) kg.").font(.subheadline).foregroundStyle(Theme.attention)
            }
        }
        .glassCard()
    }

    private var sleeve: some View {
        HStack(spacing: 3) {
            Capsule().fill(Theme.textFaint).frame(width: 34, height: 8)
            ForEach(Array(plates.enumerated()), id: \.offset) { _, plate in
                RoundedRectangle(cornerRadius: 4).fill(Theme.strength.opacity(0.45 + min(plate, 25) / 50)).frame(width: plate >= 10 ? 16 : 10, height: 28 + min(plate, 25) * 2)
            }
            Capsule().fill(Theme.textFaint).frame(width: 22, height: 8)
        }
        .frame(height: 82).accessibilityHidden(true)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text.ganz("Vorhandene Scheiben").font(.headline).foregroundStyle(Theme.text)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: Theme.Space.s)], spacing: Theme.Space.s) {
                ForEach(Self.sizes, id: \.self) { size in plateToggle(size) }
            }
        }
        .glassCard()
    }

    private func plateToggle(_ size: Double) -> some View {
        let isOn = available.contains(size)
        return TrainingWahl(TrainingText.weight(size), isOn: isOn) {
            let next = isOn ? available.filter { $0 != size } : available + [size]
            stored = next.sorted(by: >).map { String($0) }.joined(separator: ";")
        }
        .accessibilityLabel("Scheibe \(TrainingText.weight(size)) Kilogramm")
    }
}
