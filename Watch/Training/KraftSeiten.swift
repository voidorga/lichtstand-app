import LichtstandKit
import LichtstandUI
import SwiftUI
import WatchKit

/// Das laufende Krafttraining: waagerecht Steuerung, Satz und Übungen, darüber die Krone für Gewicht und Menge und die Frage beim Beenden.
struct KraftLaufend: View {
    let training: StrengthSession
    @Environment(TrainingRunner.self) private var runner
    @IsDimmed private var isDimmed
    @State private var page = Page.first
    @State private var editing: Werteseite.Goal?
    /// Die Übung, deren erledigte Sätze zu sehen sind.
    @State private var listed: UUID?
    @State private var isEnding = false

    private enum Page: Hashable {
        case controls, main, list
        static var first: Page {
            #if DEBUG
            if Pruefansicht.training == .steuerung || Pruefansicht.training == .pausiert { return .controls }
            if Pruefansicht.training == .uebungen || Pruefansicht.training == .saetze { return .list }
            #endif
            return .main
        }
    }

    var body: some View {
        pages
            .onChange(of: isDimmed) { _, dimmed in if dimmed { page = .main } }
            .onChange(of: runner.isPaused) { _, isPaused in if !isPaused { page = .main } }
            // Was nicht mehr zu sehen ist, ist zu: Sonst ginge es beim nächsten Haken von selbst wieder auf.
            .onChange(of: openGoal) { _, goal in if goal == nil { editing = nil } }
            .onChange(of: openList == nil) { _, isGone in if isGone { listed = nil } }
            #if DEBUG
            .onAppear {
                isEnding = Pruefansicht.training == .beenden
                if Pruefansicht.training == .saetze { listed = training.blocks.first?.id }
                guard let id = training.currentSetID else { return }
                if Pruefansicht.training == .gewicht || Pruefansicht.training == .langername { editing = .init(setID: id, field: .weight) }
                if Pruefansicht.training == .wiederholungen { editing = .init(setID: id, field: .amount) }
            }
            #endif
    }

    /// Nur, solange der Satz noch so erledigt oder offen ist wie beim Öffnen.
    private var openGoal: Werteseite.Goal? { editing.flatMap { goal in training.set(goal.setID)?.done == goal.isDone ? goal : nil } }
    /// Nur, solange die Übung noch etwas Erledigtes hat.
    private var openList: ExerciseBlock? { training.blocks.first { $0.id == listed && $0.sets.contains(where: \.done) } }

    @ViewBuilder private var pages: some View {
        if isEnding {
            Beenden(training: training) { isEnding = false }
        } else if let goal = openGoal, let set = training.set(goal.setID), let block = training.block(of: goal.setID) {
            Werteseite(training: training, block: block, set: set, field: goal.field) { editing = nil }.id(goal)
        } else if let block = openList {
            Satzliste(training: training, block: block, edit: { editing = $0 }) { listed = nil }
        } else {
            UhrSeite(head: head, tone: tone, training: training) {
                TabView(selection: $page) {
                    Steuerung(training: training, showsTraining: { page = .main }, onEnd: { isEnding = true }).belowClock().tag(Page.controls)
                    KraftHauptseite(training: training, isShown: page == .main, edit: { editing = $0 }, onEnd: { isEnding = true }).belowClock().tag(Page.main)
                    if training.allSets > 0 { Uebungsliste(training: training, onSelect: { page = .main }, showsSets: { listed = $0 }).tag(Page.list) }
                }
                .tabViewStyle(.page(indexDisplayMode: isDimmed ? .never : .automatic))
            }
        }
    }

    private var head: UhrKopf.Content { runner.isPaused ? .word("Pausiert", Theme.Fitness.bright) : .whole }
    private var tone: Color {
        if runner.isPaused { return Theme.Uhr.paused }
        guard page == .main else { return Theme.strength }
        return training.runningSet != nil ? Theme.Uhr.work : training.rest != nil ? Theme.Fitness.restSign : Theme.strength
    }
}

/// Der begonnene Satz, die Pause oder der Satz, der als Nächstes dran ist.
private struct KraftHauptseite: View {
    let training: StrengthSession, isShown: Bool, edit: (Werteseite.Goal) -> Void, onEnd: () -> Void
    @IsDimmed private var isDimmed

    var body: some View {
        Group {
            if let id = training.currentSetID, let block = training.block(of: id), let set = training.set(id) {
                if training.runningSet != nil {
                    if isDimmed { SatzGedimmt(training: training, block: block, set: set) } else { SatzLaeuft(training: training, block: block, set: set, edit: edit) }
                } else if training.rest != nil {
                    if isDimmed { PauseGedimmt(training: training, block: block, set: set) } else { Satzpause(training: training, block: block, set: set, edit: edit) }
                } else { SatzBereit(training: training, block: block, set: set, isShown: isShown).id(id) }
            } else { OhneOffenenSatz(training: training, onEnd: onEnd) }
        }
        .padding(.horizontal, 6)
    }
}

/// Angehalten steht auf jeder Seite nur „Weiter“. Der Knopf steht unten und bekommt den Platz, den die Seite übrig lässt.
private struct SchrittKnopf: View {
    let title: String, symbol: String, action: () -> Void
    @Environment(TrainingRunner.self) private var runner
    @IsDimmed private var isDimmed
    var body: some View {
        if !isDimmed {
            Group {
                if runner.isPaused { UhrKnopf("Weiter", symbol: "play.fill") { runner.togglePause() } } else { UhrKnopf(title, symbol: symbol, action: action) }
            }.handGestureShortcut(.primaryAction).frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// Name der Übung, darunter Satz und Puls. In einem Supersatz zählt die Runde.
struct SatzKopf: View {
    let training: StrengthSession, block: ExerciseBlock, set: StrengthSet
    var showsPulse = true
    @Environment(TrainingRunner.self) private var runner

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let round = training.round(of: block) {
                line { UhrRunde(text: round) }
                UhrName(name).accessibilityAddTraits(.isHeader)
            } else {
                UhrName(name).accessibilityAddTraits(.isHeader)
                line { Text.ganz(WatchText.place(of: set, in: block).whole).font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7) }
            }
        }
        // Schrift schrumpft nie, weil die Höhe knapp ist: Dafür geben Zeit, Ring und Knopf nach.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 6)
    }

    private var name: String { runner.exercise(block.exerciseID)?.name ?? "Unbekannte Übung" }
    private func line(@ViewBuilder _ text: () -> some View) -> some View {
        HStack(spacing: 6) {
            text()
            Spacer(minLength: 4)
            if showsPulse { UhrPuls() }
        }
    }
}

/// „Runde 1 von 3“ mit der Kette eines Supersatzes.
private struct UhrRunde: View {
    let text: String
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "link").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            Text.ganz(text).font(.system(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }.foregroundStyle(Theme.Fitness.tintText)
    }
}

extension StrengthSession {
    func round(of block: ExerciseBlock) -> String? { block.supersetGroup.flatMap { currentRound(ofGroup: $0) }.map { "Runde \($0.now) von \($0.total)" } }
}

// MARK: Vor dem Satz

private struct SatzBereit: View {
    let training: StrengthSession, block: ExerciseBlock, set: StrengthSet, isShown: Bool
    @Environment(TrainingRunner.self) private var runner
    @IsDimmed private var isDimmed
    @State private var draft: StrengthSet
    @State private var field: Wertfelder.Field

    init(training: StrengthSession, block: ExerciseBlock, set: StrengthSet, isShown: Bool) {
        self.training = training; self.block = block; self.set = set; self.isShown = isShown
        _draft = State(initialValue: set)
        // Ohne Gewicht, etwa bei Liegestützen, dreht man eher an den Wiederholungen.
        _field = State(initialValue: set.weightKg > 0 ? .weight : .amount)
    }

    var body: some View {
        VStack(spacing: 6) {
            SatzKopf(training: training, block: block, set: set)
            Wertfelder(set: $draft, field: $field, exercise: runner.exercise(block.exerciseID), isShown: isShown && !isDimmed)
            SchrittKnopf(title: "Satz starten", symbol: "play.fill") { runner.change(draft); runner.startSet(set.id) }
        }
        // Wer dreht, ist noch nicht fertig: Erst was steht, geht weiter.
        .task(id: draft) {
            guard draft != set else { return }
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { runner.change(draft) }
        }
        .onChange(of: set) { _, new in draft = new }
    }
}

// MARK: Im Satz

private struct SatzLaeuft: View {
    let training: StrengthSession, block: ExerciseBlock, set: StrengthSet, edit: (Werteseite.Goal) -> Void
    @Environment(TrainingRunner.self) private var runner

    /// Teil eines Supersatzes: Dort steht mehr, die Zeit wird kleiner.
    private var isLinked: Bool { block.supersetGroup != nil }
    private var showsWeight: Bool { runner.exercise(block.exerciseID)?.countsRepsOnly != true }
    private var amount: String { WatchText.amount(set, showsWeight: showsWeight) ?? "Wiederholungen" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SatzKopf(training: training, block: block, set: set, showsPulse: !isLinked)
            if let goal = set.seconds, goal > 0 {
                HalteRing(training: training, goal: goal).frame(maxWidth: .infinity).padding(.vertical, 3).layoutPriority(1)
            } else {
                HStack(spacing: 6) {
                    UhrZeit(training: training, size: isLinked ? 40 : 52, color: Theme.Fitness.workSign, name: "Satz") { now in
                        training.runningSet.map { training.wholeSeconds(since: $0.start, at: now) } ?? 0
                    }
                    Spacer(minLength: 0)
                    if isLinked { UhrPuls() }
                }.padding(.horizontal, 6).layoutPriority(1)
                Button { WKInterfaceDevice.current().play(.click); edit(.init(setID: set.id, field: .amount)) } label: {
                    Text.ganz(amount).font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }.buttonStyle(.plain).accessibilityHint("Gewicht und Menge ändern")
                if let next = afterwards { Text.ganz(next).font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6) }
                Color.clear.frame(height: 4)
            }
            SchrittKnopf(title: "Fertig", symbol: "checkmark") {
                if !runner.finishSet() { edit(.init(setID: set.id, field: .amount)) }
            }
        }
    }

    /// Im Supersatz: ob gleich die nächste Übung kommt oder die Pause.
    private var afterwards: String? {
        guard let group = block.supersetGroup else { return nil }
        if training.expectsRest(after: set.id) {
            let seconds = block.rest(after: set)
            return seconds > 0 ? "Danach \(WatchText.running(seconds)) Pause" : nil
        }
        guard let here = training.blocks.firstIndex(where: { $0.id == block.id }) else { return nil }
        let partner = training.blocks[(here + 1)...].first { other in other.supersetGroup == group && other.sets.contains { !$0.done } }
        return partner.flatMap { runner.exercise($0.exerciseID) }.map { "Danach \($0.name)" }
    }
}

/// Halteübung: Die Sekunden zählen hoch, der Ring füllt sich bis zur Vorgabe.
private struct HalteRing: View {
    let training: StrengthSession, goal: Int
    var body: some View {
        TimelineView(.periodic(from: training.start, by: 1)) { context in
            let seconds = training.runningSet.map { training.wholeSeconds(since: $0.start, at: context.date) } ?? 0
            UhrRing(fraction: Double(seconds) / Double(goal), color: seconds >= goal ? Theme.good : Theme.Fitness.workSign) { diameter in
                VStack(spacing: -2) {
                    Text(verbatim: "\(seconds)").font(.figure(diameter * 0.33)).foregroundStyle(seconds >= goal ? Theme.good : Theme.Fitness.workSign).lineLimit(1).fixedSize()
                    Text(verbatim: "von \(goal) s").font(.system(size: max(diameter * 0.14, 11), weight: .medium)).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7).frame(width: diameter * 0.7)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Gehalten").accessibilityValue("\(seconds) von \(goal) Sekunden")
        }
    }
}

// MARK: Pause

private struct Satzpause: View {
    let training: StrengthSession, block: ExerciseBlock, set: StrengthSet, edit: (Werteseite.Goal) -> Void
    @Environment(TrainingRunner.self) private var runner

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                shift(-15, "−15", "Pause 15 Sekunden kürzer")
                Spacer(minLength: 0)
                TimelineView(.periodic(from: training.start, by: 1)) { context in
                    let left = training.restLeft(at: context.date), total = training.rest?.total ?? 0
                    let text = WatchText.running(Int(left.rounded(.up)))
                    UhrRing(fraction: total > 0 ? left / total : 0, color: Theme.Fitness.restSign) { diameter in
                        // Fünf Zeichen füllen drei Viertel des Rings, ab einer Stunde sind es mehr. Gekürzt wird nie.
                        Text(verbatim: text).font(.figure(diameter * 0.3 * min(1, 5 / CGFloat(text.count)))).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel("Pause").accessibilityValue(text)
                }
                Spacer(minLength: 0)
                shift(15, "+15", "Pause 15 Sekunden länger")
            }.padding(.horizontal, -5).layoutPriority(1)
            Button { WKInterfaceDevice.current().play(.click); edit(.init(setID: set.id, field: .weight)) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text.ganz(next).font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 4)
                        UhrPuls()
                    }
                    Text.ganz(amount).font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                }.fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6).contentShape(.rect)
            }.buttonStyle(.plain).accessibilityHint("Gewicht und Menge ändern")
            SchrittKnopf(title: "Satz starten", symbol: "play.fill") { runner.startSet(set.id) }
        }
    }

    private var isNewExercise: Bool { training.rest?.setID.flatMap { training.block(of: $0)?.id } != block.id }
    private var next: String { isNewExercise ? "Danach \(runner.exercise(block.exerciseID)?.name ?? "nächste Übung")" : "Danach \(WatchText.place(of: set, in: block).short)" }
    private var amount: String {
        WatchText.amount(set, showsWeight: runner.exercise(block.exerciseID)?.countsRepsOnly != true) ?? WatchText.place(of: set, in: block).whole
    }
    private func shift(_ seconds: Double, _ title: String, _ name: String) -> some View {
        Button { runner.extendRest(by: seconds) } label: {
            Text(verbatim: title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 42, height: 42).background(Theme.Uhr.field, in: .circle)
                .frame(width: 44, height: 56).contentShape(.rect)
        }.buttonStyle(.plain).disabled(runner.isPaused).accessibilityLabel(name)
    }
}

// MARK: Always-On

/// Handgelenk unten: ohne Knopf, dunklere Farben, nur was man im Satz wissen will.
private struct Gedimmt: View {
    let title: String, line: String, amount: String?, clock: UhrZeit
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text.ganz(title).font(.system(.headline)).foregroundStyle(Theme.Uhr.dimText).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
            Text.ganz(line).font(.footnote).foregroundStyle(Theme.Uhr.dimSoft).lineLimit(1).minimumScaleFactor(0.7)
            clock.padding(.vertical, 4)
            if let amount { Text.ganz(amount).font(.system(.headline)).foregroundStyle(Theme.Uhr.dimText).lineLimit(1).minimumScaleFactor(0.7) }
        }
        .padding(.horizontal, 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct SatzGedimmt: View {
    let training: StrengthSession, block: ExerciseBlock, set: StrengthSet
    @Environment(TrainingRunner.self) private var runner
    var body: some View {
        let exercise = runner.exercise(block.exerciseID)
        Gedimmt(title: exercise?.name ?? "Unbekannte Übung", line: training.round(of: block) ?? WatchText.place(of: set, in: block).whole,
                amount: WatchText.amount(set, showsWeight: exercise?.countsRepsOnly != true),
                clock: UhrZeit(training: training, size: 54, color: Theme.Uhr.dimWork, name: "Satz", weight: .medium) { now in
                    training.runningSet.map { training.wholeSeconds(since: $0.start, at: now) } ?? 0
                })
    }
}

private struct PauseGedimmt: View {
    let training: StrengthSession, block: ExerciseBlock, set: StrengthSet
    @Environment(TrainingRunner.self) private var runner
    var body: some View {
        let exercise = runner.exercise(block.exerciseID)
        Gedimmt(title: exercise?.name ?? "Unbekannte Übung", line: "Pause, danach \(WatchText.place(of: set, in: block).short)",
                amount: WatchText.amount(set, showsWeight: exercise?.countsRepsOnly != true),
                clock: UhrZeit(training: training, size: 54, color: Theme.Uhr.dimRest, name: "Pause", weight: .medium) { Int(training.restLeft(at: $0).rounded(.up)) })
    }
}

// MARK: Nichts offen

/// Alles erledigt, oder ein freies Training, in dem noch keine Übung steht.
private struct OhneOffenenSatz: View {
    let training: StrengthSession, onEnd: () -> Void
    @IsDimmed private var isDimmed
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text.ganz(training.allSets > 0 ? "Alle Sätze erledigt" : training.title).font(.system(.headline)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                UhrPuls()
            }
            UhrZeit(training: training, size: 52, color: training.allSets > 0 ? Theme.good : Theme.text, name: "Dauer") { training.wholeSeconds(since: training.start, at: $0) }.layoutPriority(1)
            if training.allSets > 0 { Text.ganz("\(training.doneSets) von \(training.allSets) Sätzen").font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true) }
            if isDimmed { Spacer(minLength: 0) } else { SchrittKnopf(title: "Training beenden", symbol: "checkmark", action: onEnd) }
        }.padding(.horizontal, isDimmed ? 6 : 0)
    }
}
