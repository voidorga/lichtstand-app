import LichtstandKit
import LichtstandUI
import SwiftUI

/// Laufendes Krafttraining. Liegt als Blatt über der App. Weggezogen bleibt davon die kleine Leiste `KraftKlein`.
struct KraftView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var sheet: KraftBlatt?
    @State private var asksFinish = false
    @State private var asksDiscard = false
    @State private var blockToRemove: UUID?
    @State private var photos = Trainingsfotos.shared
    @State private var showsCamera = false
    /// Das Foto, das gerade dazukam. Der Hinweis verschwindet von selbst.
    @State private var savedPhoto: StoredPhoto?
    /// Wartet, bis die Kamera zu ist. Vorher sähe und hörte es niemand.
    @State private var keptPhoto: StoredPhoto?
    /// Geräte mit Balken für die Home-Geste halten unten schon Platz frei.
    @State private var hasHomeBar = true
    @FocusState private var focus: SatzFeld?

    let control: KraftSteuerung

    var body: some View {
        ScrollViewReader { reader in
            page { showCurrent(reader) }
                .onAppear { appear(reader) }
                // Rollt nur, wenn der Satz nicht zu sehen ist, etwa bei der nächsten Übung im Supersatz.
                .onChange(of: control.current?.id) { Task { await control.rowSettled(); if focus == nil { showCurrent(reader) } } }
        }
        // Von „Wiederholungen eintragen“ auf dem Sperrbildschirm. War die Seite noch offen, erscheint sie nicht neu.
        .onChange(of: control.fieldRequests) { openMissingField() }
        .background { KraftGrund(stage: control.stage) }
        .umbruchwache()
        // Hinter dem Abschluss steht schon wieder die App. Dafür verschwinden Seite und Blattgrund.
        .opacity(control.finished == nil ? 1 : 0)
        .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom > 0 } action: { hasHomeBar = $0 }
        // Der Griff steht im Kopf und ist dort auch ein Knopf.
        .presentationDragIndicator(.hidden).presentationCornerRadius(34).presentationBackground(control.finished == nil ? AnyShapeStyle(Theme.page) : AnyShapeStyle(.clear))
        // Zum Knopf der Leiste. Hier außen, weil sie verschwindet, sobald ein Feld offen ist.
        .haptic(at: .bar, of: control)
        .modifier(KraftSignale(control: control))
        // Unter Kamera und großem Foto läuft die Seite weiter, sonst käme dort eine Mitteilung zum Pausenende und der Bildschirm ginge aus.
        // Schließt alles auf einmal, meldet es die Wurzel (`OffenesTraining`).
        .onDisappear { control.saveNow(); if !isCovered || control.isClosed { Self.setVisible(false) } }
        .fullScreenCover(isPresented: $showsCamera, onDismiss: cameraClosed) { TrainingKamera(training: control.id, kept: { keptPhoto = $0 }) }
        .task(id: savedPhoto?.id) {
            guard let id = savedPhoto?.id else { return }
            AccessibilityNotification.Announcement("Foto gesichert").post()
            await Kurzmeldung.wait(.seconds(2.5))
            // Auch, wenn inzwischen eine andere Seite darüberliegt: Danach soll derselbe Hinweis nicht noch einmal kommen.
            if savedPhoto?.id == id { savedPhoto = nil }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { control.saveNow() } }
        // Nach dem Sichern schließt mit dem Abschluss auch diese Seite, egal ob über einen Knopf oder durch Wischen.
        .sheet(item: $sheet, onDismiss: { if control.finished != nil { dismiss() } else { openMissingField() } }) { sheet in sheetContent(sheet) }
        .onChange(of: control.finished == nil) { Self.setVisible(false) }
        .rueckfrage("Training beenden?", isPresented: $asksFinish) {
            if control.doneSets > 0 { Button("Beenden und sichern") { Haptic.tap.play(); afterQuestion { sheet = .finish } } }
            Button("Training verwerfen", role: .destructive) { Haptic.tap.play(); afterQuestion { asksDiscard = true } }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksFinish = false }
        } message: { Text(finishText) }
        .rueckfrage("Training verwerfen?", isPresented: $asksDiscard) {
            Button("Verwerfen", role: .destructive) { Haptic.tap.play(); control.discard(); dismiss() }
            if control.doneSets > 0 { Button("Lieber sichern") { Haptic.tap.play(); afterQuestion { sheet = .finish } } }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksDiscard = false }
        } message: { Text(discardText) }
        .rueckfrage("Übung entfernen?", isPresented: Binding(get: { blockToRemove != nil }, set: { if !$0 { blockToRemove = nil } }), presenting: blockToRemove) { id in
            Button("Entfernen", role: .destructive) { Haptic.tap.play(); control.edit { $0.blocks.removeBlock(id) } }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); blockToRemove = nil }
        } message: { _ in Text("Abgehakte Sätze dieser Übung gehen verloren.") }
    }

    /// Während des Trainings bleibt der Bildschirm an, und das Pausenende kommt als Haptik und Ton.
    static func setVisible(_ visible: Bool) {
        UIApplication.shared.isIdleTimerDisabled = visible
        KraftMitteilung.isTrainingVisible = visible
    }

    private func appear(_ reader: ScrollViewProxy) {
        // Unter dem Abschluss kommt die Seite noch einmal hervor, etwa hinter einem großen Foto. Dann ist das Training schon zu Ende.
        guard !control.isClosed else { return }
        Self.setVisible(true)
        photos.load(control.id, model)
        control.showActivity()
        Task { showCurrent(reader) }
        openMissingField()
    }

    /// Ein Blatt, die Kamera oder ein Foto liegt über der Seite.
    private var isCovered: Bool { showsCamera || sheet != nil }

    private func cameraClosed() {
        guard !control.isClosed else { return }
        savedPhoto = keptPhoto; keptPhoto = nil
        openMissingField()
    }

    /// Öffnet das Feld, dem beim Haken außerhalb der Seite die Menge fehlte. Liegt etwas darüber, wartet es, bis das zu ist.
    private func openMissingField() {
        guard !isCovered, let field = control.missingField else { return }
        control.missingField = nil
        Task {
            // Vorher ist das Blatt noch unterwegs, und iOS öffnete keine Tastatur.
            try? await Task.sleep(for: .milliseconds(600))
            guard !isCovered else { control.missingField = field; return }
            guard control.set(field.setID)?.done == false else { return }
            focus = field
            // Der Haken war in der kleinen Leiste, dort hat es niemand gehört. Mit Vorrang, sonst ginge es unter, wenn VoiceOver zum Feld springt.
            guard let hint = control.hint else { return }
            var spoken = AttributedString(hint)
            spoken.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(spoken).post()
        }
    }

    /// Öffnet das Nächste erst, wenn die Rückfrage davor ganz weg ist. Mitten im Schließen nähme iOS es nicht an.
    private func afterQuestion(_ open: @escaping () -> Void) { Task { await Rueckfragen.closed(); open() } }

    private func showCurrent(_ reader: ScrollViewProxy) {
        guard let id = control.current?.id else { return }
        withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.35)) { reader.scrollTo(id) }
    }

    // MARK: Verkleinern und beenden

    private func minimize() { control.saveNow(); dismiss() }

    /// Ist alles erledigt, geht es ohne Rückfrage zum Abschluss.
    private func finish() {
        finishTyping()
        if control.openSets == 0, control.doneSets > 0 { sheet = .finish } else { asksFinish = true }
    }
    private var finishText: String {
        let open = control.openSets, done = control.doneSets
        guard done > 0 else { return "Noch kein Satz ist erledigt, es gibt nichts zu sichern." }
        return "\(open) von \(open + done) Sätzen \(open == 1 ? "ist" : "sind") noch offen. Nur erledigte Sätze werden gesichert."
    }
    private var discardText: String {
        let done = control.doneSets, count = photos.photos(of: control.id).count, end = "Das lässt sich nicht zurücknehmen."
        let shots = count == 1 ? "das Foto" : "alle Fotos"
        switch done {
        case 0: return count == 0 ? "Noch kein Satz ist erledigt. \(end)" : "Noch kein Satz ist erledigt. \(count == 1 ? "Das Foto" : "Alle Fotos") von heute \(count == 1 ? "wird" : "werden") gelöscht. \(end)"
        case 1: return count == 0 ? "Dein erledigter Satz wird gelöscht. \(end)" : "Dein erledigter Satz und \(shots) von heute werden gelöscht. \(end)"
        default: return "Deine \(TrainingText.word(done)) erledigten Sätze \(count == 0 ? "" : "und \(shots) von heute ")werden gelöscht. \(end)"
        }
    }

    /// Sind schon zehn da, geht es statt zur Kamera zu den Fotos, dort lässt sich eins löschen.
    private func shoot() {
        finishTyping()
        photos.load(control.id, model)
        if photos.photos(of: control.id).count < Trainingsfotos.most { showsCamera = true } else { sheet = .photos }
    }

    // MARK: Inhalt

    private var hasSets: Bool { control.doneSets + control.openSets > 0 }

    private func page(show: @escaping () -> Void) -> some View {
        ScrollView { content.padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xl) }
            .scrollDismissesKeyboard(.interactively)
            .unterLeisteAusblenden(isBelowPills: true)
            .safeAreaBar(edge: .top) { KraftKopf(control: control, photos: photos.photos(of: control.id).count, minimize: minimize, shoot: shoot, finish: finish) { menu } }
            .overlay { if focus == nil, hasSets || control.isPaused { KraftVerlauf(stage: control.stage) } }
            // Der Abstand hält den Satz, zu dem gerollt wird, über dem Verlauf.
            .safeAreaInset(edge: .bottom, spacing: focus == nil ? 36 : Theme.Space.s) { bottom(show: show) }
    }

    @ViewBuilder private var content: some View {
        if control.session.blocks.isEmpty {
            KraftLeer(recent: model.recentExercises(3), search: { present(.add) }, add: { control.add([$0]) }).disabled(control.isPaused)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                notes.padding(.top, Theme.Space.s).padding(.bottom, 7)
                VStack(alignment: .leading, spacing: 0) { ForEach(runs) { run in exercises(run) } }
                    .opacity(control.isPaused ? 0.5 : 1).disabled(control.isPaused)
            }
        }
    }

    /// Nebeneinander, solange beide in eine Zeile passen. Ein geschriebener Text bekommt die ganze Breite.
    @ViewBuilder private var notes: some View {
        let reflection = KraftNotizKnopf("Rückblick hinzufügen", symbol: "star", note: control.session.reflection ?? "", name: "Rückblick") { present(.note(.reflection)) }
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

    /// Aufeinanderfolgende Übungen, die zusammengehören.
    private struct Lauf: Identifiable { let id: UUID, group: Int?; var blocks: [ExerciseBlock] }
    private var runs: [Lauf] {
        var result: [Lauf] = []
        for block in control.session.blocks {
            if let group = block.supersetGroup, result.last?.group == group { result[result.count - 1].blocks.append(block) } else { result.append(Lauf(id: block.id, group: block.supersetGroup, blocks: [block])) }
        }
        return result
    }

    @ViewBuilder private func exercises(_ run: Lauf) -> some View {
        if let before = previous(of: run.id) { KraftKette(isLinked: false) { control.edit { $0.blocks.linkWithNext(before) } } }
        if run.group != nil { KraftGruppe(title: title(of: run)) { cards(run) } } else { cards(run) }
    }
    private func cards(_ run: Lauf) -> some View {
        ForEach(run.blocks) { block in
            if block.id != run.id, let before = previous(of: block.id) { KraftKette(isLinked: true) { control.edit { $0.blocks.separate(after: before) } } }
            KraftUebungKarte(control: control, block: block, focus: $focus) { perform($0, on: block.id) }
        }
    }
    private func previous(of id: UUID) -> UUID? {
        let blocks = control.session.blocks
        guard let i = blocks.firstIndex(where: { $0.id == id }), i > 0 else { return nil }
        return blocks[i - 1].id
    }
    private func title(of run: Lauf) -> String {
        let name = control.session.blocks.groupName(of: run.blocks[0]) ?? "Supersatz"
        return run.group.flatMap { control.session.currentRound(ofGroup: $0) }.map { "\(name) · Runde \($0.now) von \($0.total)" } ?? name
    }

    // MARK: Leisten

    private var menu: some View {
        Menu {
            Section {
                if control.isPaused { Button("Weiter trainieren", systemImage: "play") { Haptic.tap.play(); control.resume() } } else { Button("Training pausieren", systemImage: "pause") { Haptic.tap.play(); finishTyping(); control.pause() } }
                Button("Übung hinzufügen", systemImage: "plus") { Haptic.tap.play(); present(.add) }
                if control.session.blocks.count > 1 { Button("Reihenfolge ändern", systemImage: "list.bullet") { Haptic.tap.play(); present(.reorder) } }
                Button("Fotos ansehen", systemImage: "photo") { Haptic.tap.play(); present(.photos) }
                Button("Notiz zum Training", systemImage: "doc.text") { Haptic.tap.play(); present(.note(.session)) }
            }
            Section { Button("Einstellungen", systemImage: "gearshape") { Haptic.tap.play(); present(.settings) } }
            Section { Button("Training verwerfen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); finishTyping(); asksDiscard = true } }
        } label: { FitnessKreis("ellipsis") }
            .buttonStyle(.plain).accessibilityLabel("Training ändern")
    }

    /// Beim Tippen steht hier die Leiste der Tastatur, angehalten die beiden Knöpfe, ein Hinweis bleibt darüber. Ohne Sätze gibt es nichts zu starten.
    @ViewBuilder private func bottom(show: @escaping () -> Void) -> some View {
        if focus != nil || control.isPaused || hasSets || control.hint != nil || savedPhoto != nil {
            VStack(spacing: Theme.Space.s) {
                if let savedPhoto {
                    FotoMeldung(text: "Foto gesichert") { FotoBild(photo: savedPhoto, side: 200).frame(width: 32, height: 32).clipShape(.rect(cornerRadius: 10, style: .continuous)) }
                }
                if let hint = control.hint { KraftHinweis(text: hint).padding(.horizontal, 18) }
                if let focus, let block = control.session.blocks.block(containing: focus.setID), let set = control.set(focus.setID) {
                    KraftEingabe(part: focus.part, stepText: TrainingSets.stepText(focus, block: block, weightStep: weightStep(focus)), showsPlates: showsPlates(focus), isTimed: set.done ? nil : set.isTimed, step: step, plates: openPlates,
                                 count: { control.count(byTime: $0, from: set.id) }, next: next)
                } else if control.isPaused {
                    VStack(spacing: 9) {
                        Button(ganz: "Weiter trainieren", systemImage: "play.fill", action: resume).buttonStyle(.fitness)
                        Button(ganz: "Training beenden", action: finish).buttonStyle(.fitness(.second))
                    }
                    .padding(.horizontal, 20)
                } else if hasSets {
                    KraftLeiste(control: control, pulse: control.pulse?.bpm, press: pressMain, show: show).padding(.horizontal, 18)
                }
            }
            .padding(.bottom, hasHomeBar ? 0 : Theme.Space.m)
            .accessibilityElement(children: .contain).accessibilityIdentifier("leiste-unten")
        }
    }
    /// Danach steht an dieser Stelle wieder die Leiste. Ein zweiter Tipp soll dort nicht schon den Satz beginnen.
    private func resume() { if control.accepts(.bar) { control.resume() } }
    private func pressMain() {
        guard control.accepts(.bar) else { return }
        switch control.stage {
        case .paused: control.resume(at: .bar)
        case .allDone: control.feel(.tap, at: .bar); finish()
        case .working: focus = control.finishSet(at: .bar)
        case .ready, .resting: if let next = control.current { control.start(next.id, at: .bar) }
        }
    }

    // MARK: Tippen

    private func exercise(_ field: SatzFeld) -> Exercise? { control.session.blocks.block(containing: field.setID).flatMap { model.exercise($0.exerciseID) } }
    private func weightStep(_ field: SatzFeld) -> Double { exercise(field)?.trainingWeightStep ?? 2.5 }
    private func showsPlates(_ field: SatzFeld) -> Bool { field.part == .weight && exercise(field)?.equipment == .barbell }

    private func step(_ up: Bool) {
        guard let field = focus else { return }
        let amount = weightStep(field)
        control.edit { $0.blocks.step(field, up: up, weightStep: amount) }
    }
    private func openPlates() { if let set = focus.flatMap({ control.set($0.setID) }) { present(.plates(set.weightKg)) } }
    /// Vom Gewicht zu den Wiederholungen, danach ist der Satz fertig eingetragen.
    private func next() {
        guard let field = focus, field.part == .weight else { finishTyping(); return }
        focus = SatzFeld(setID: field.setID, part: .amount)
    }
    private func finishTyping() {
        focus = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: Aktionen

    /// Schließt zuerst die Tastatur, sonst stünde sie noch hinter dem Blatt.
    private func present(_ new: KraftBlatt) { finishTyping(); sheet = new }

    private func perform(_ action: KraftSchritt, on id: UUID) {
        switch action {
        case .press(let set):
            guard control.accepts(.set(set.id)) else { return }
            let place = KraftOrt.set(set.id)
            if set.done { control.reopen(set.id, at: place) } else if control.session.runningSet?.setID == set.id { focus = control.finishSet(at: place) } else { finishTyping(); control.start(set.id, at: place) }
        case .choose(let set): present(.kind(set.id))
        case .rest(let set): present(.rest(set.id))
        case .restForAll: present(.restForAll(id))
        case .addSet:
            guard let block = control.block(id) else { return }
            let isTimed = block.sets.last?.isTimed ?? model.exercise(block.exerciseID)?.isTimed ?? false
            control.edit { $0.blocks.addSet(to: id, timed: isTimed) }
        case .note: present(.note(.exercise(id)))
        case .detail: if let block = control.block(id) { present(.detail(block.exerciseID)) }
        case .replace: present(.replace(id))
        case .reorder: present(.reorder)
        case .skip: control.skip(id)
        case .link:
            // Mit der nächsten Übung, bei der letzten mit der davor.
            let first = control.session.blocks.last?.id == id ? previous(of: id) : id
            if let first { control.edit { $0.blocks.linkWithNext(first) } }
        case .unlink: control.edit { $0.blocks.unlink(id) }
        case .remove:
            if control.block(id)?.sets.contains(where: \.done) == true { finishTyping(); blockToRemove = id } else { control.edit { $0.blocks.removeBlock(id) } }
        }
    }

    @ViewBuilder private func sheetContent(_ sheet: KraftBlatt) -> some View {
        switch sheet {
        case .add: UebungsAuswahl(title: "Übungen", allowsMany: true) { control.add($0) }
        case .replace(let id):
            UebungsAuswahl(title: "Übung tauschen", allowsMany: false) { if let exercise = $0.first { control.replaceExercise(in: id, with: exercise) } }
        case .detail(let id): UebungDetailSheet(exerciseID: id)
        case .plates(let weight): ScheibenRechner(weight: weight)
        case .reorder: KraftReihenfolge(control: control)
        case .finish: KraftAbschluss(control: control) { self.sheet = nil }
        case .settings: KraftEinstellungen()
        case .photos: TrainingsfotosSeite(training: control.id)
        case .note(let topic): KraftNotizBlatt(control: control, topic: topic)
        case .kind(let id):
            if let block = control.session.blocks.block(containing: id), let set = control.set(id) {
                KraftSatzart(title: block.sets.title(of: set), subtitle: model.exerciseName(block.exerciseID), kind: set.kind,
                             choose: { kind in control.edit { $0.blocks.setKind(kind, of: id) } }, remove: { control.removeSet(id) })
            }
        case .rest(let id):
            if let block = control.session.blocks.block(containing: id), let set = control.set(id) {
                let name = model.exerciseName(block.exerciseID)
                KraftPausenblatt("Pause nach \(block.sets.title(of: set))", subtitle: name, exercise: name, seconds: block.rest(after: set)) { seconds, isForAll in
                    if isForAll { control.changeRest(ofBlock: block.id, to: seconds) } else { control.changeRest(after: id, to: seconds) }
                }
            }
        case .restForAll(let id):
            if let block = control.block(id) {
                KraftPausenblatt("Pause nach jedem Satz", subtitle: model.exerciseName(block.exerciseID), seconds: block.restSeconds) { seconds, _ in control.changeRest(ofBlock: id, to: seconds) }
            }
        }
    }
}

/// Haptik, Ton und Ansagen der Trainingsseite.
private struct KraftSignale: ViewModifier {
    @Environment(AppModel.self) private var model
    let control: KraftSteuerung
    func body(content: Content) -> some View {
        content
            .onChange(of: control.restSoundCount) { if model.data.settings.strength.playsSound { KraftTon.play() } }
            .onChange(of: model.data.settings.strength.playsSound) { control.soundChanged() }
            // Die Uhr läuft ab, das gehört zu keiner Berührung.
            .onChange(of: control.restEndedCount) { Haptic.success.playOnItsOwn(); AccessibilityNotification.Announcement("Pause vorbei").post() }
            .onChange(of: control.recordCount) { AccessibilityNotification.Announcement("Neuer Rekord").post() }
            .onChange(of: control.hint) { _, hint in if let hint { AccessibilityNotification.Announcement(hint).post() } }
    }
}

/// Training ohne Übung: der Weg zur Suche und die zuletzt benutzten Übungen.
private struct KraftLeer: View {
    let recent: [Exercise], search: () -> Void, add: (Exercise) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                GeraetZeichen(.barbell, size: 43).foregroundStyle(Theme.Fitness.tint).frame(width: 72, height: 72)
                    .overlay { Circle().strokeBorder(Theme.Fitness.tint.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [6, 4])) }
                Text.ganz("Womit fängst du an?").font(.title3.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader).padding(.top, 18)
                Text.ganz("Such dir eine Übung aus. Am Ende kannst du daraus eine Routine machen.").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Fitness.mid).padding(.top, 5).padding(.bottom, 20)
                Button(ganz: "Übung hinzufügen", systemImage: "plus", action: search).buttonStyle(.fitness)
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 60)
            if !recent.isEmpty {
                Text.ganz("Zuletzt benutzt").font(.sectionTitle).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader).padding(.top, 34).padding(.bottom, 10).padding(.horizontal, Theme.Space.xs)
                VStack(spacing: Theme.Space.s) {
                    ForEach(recent) { exercise in
                        FitnessUebung(exercise.name, detail: exercise.equipment.fitnessName, equipment: exercise.equipment) {
                            Button { add(exercise) } label: { FitnessKreis("plus", size: 36, fill: Theme.Fitness.knob, hasRim: false) }
                                .buttonStyle(.tap(.select)).accessibilityLabel("\(exercise.name) hinzufügen").padding(-4)
                        }
                    }
                }
            }
        }
    }
}

/// Blätter über dem laufenden Training.
enum KraftBlatt: Identifiable, Hashable {
    case add, replace(UUID), detail(String), plates(Double), reorder, finish, settings, photos, note(KraftNotiz), kind(UUID), rest(UUID), restForAll(UUID)
    var id: Self { self }
}

extension Exercise {
    /// Übliche Sprünge je Gerät.
    var trainingWeightStep: Double {
        switch equipment { case .barbell, .machine, .cable: 2.5; case .dumbbell, .kettlebell: 2; case .bodyweight, .band, .other: 1 }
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
                ToolbarItem(placement: .confirmationAction) { Button("Schließen") { Haptic.tap.play(); dismiss() } }
                TrainingTastatur(field: focus, stepText: "2,5", showsPlates: false, step: { up in weight = min(max(weight + (up ? 2.5 : -2.5), 0), 999) },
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
            Picker("Stange", selection: $bar.haptic(.select)) { ForEach(Self.bars, id: \.self) { size in Text.ganz("\(TrainingText.weight(size)) kg").tag(size) } }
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
