import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Eine Übung als Blatt, z. B. aus dem laufenden Training.
struct UebungDetailSheet: View {
    let exerciseID: String
    var body: some View { RisingPage { UebungDetailView(exerciseID: exerciseID, plus: .none) } }
}

/// Fortschritt, Verlauf und Anleitung einer Übung.
struct UebungDetailView: View {
    private enum Tab: Hashable { case progress, history, guide }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let exerciseID: String
    var plus = UebungsPlus.routines
    @State private var tab = Tab.progress
    @State private var asksDelete = false
    @State private var isEditing = false
    @State private var routine: Routine?
    @State private var roll = PageRoll()

    private var exercise: Exercise? { model.exercise(exerciseID) }
    private var canAdd: Bool { if case .none = plus { false } else { true } }
    private var isCustom: Bool { model.data.customExercises.contains { $0.id == exerciseID } }

    var body: some View {
        let history = ExerciseHistory(exerciseID, in: model.finishedSessions)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.padding(.bottom, Theme.Space.l)
                if exercise != nil {
                    FitnessSegment(name: "Ansicht", options: [(.progress, "Fortschritt"), (.history, "Verlauf"), (.guide, "Anleitung")], selection: $tab).padding(.bottom, Theme.Space.l)
                }
                content(history)
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden().reportsRolling(roll).pageBackground()
        // Der Name steht groß auf der Seite. Der Titel bleibt für das Menü am Zurück-Knopf.
        .navigationTitle("Übung").navigationBarTitleDisplayMode(.inline).toolbar(removing: .title)
        .toolbar { bar }
        .sheet(item: $routine) { routine in RoutineEditor(routine: routine, adding: exercise.map { [model.newBlock(for: $0)] } ?? []) }
        .sheet(isPresented: $isEditing) { if let exercise { EigeneUebungView(editing: exercise) } }
        .rueckfrage("Übung löschen?", isPresented: $asksDelete) {
            Button("Löschen", role: .destructive) { Haptic.tap.play(); model.update(\.customExercises) { $0.removeAll { $0.id == exerciseID } }; dismiss() }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksDelete = false }
        } message: { Text(deleteMessage) }
    }

    /// Nennt die Routinen, in denen die Übung ohne Namen stehen bleibt.
    private var deleteMessage: String {
        let names: [String] = model.data.routines.filter { $0.blocks.contains { $0.exerciseID == exerciseID } }.map(\.name)
        let sets = "Deine Sätze bleiben und heißen dann „\(TrainingText.unknownExercise)“."
        switch names.count {
        case 0: return sets
        case 1: return "\(sets) In der Routine „\(names[0])“ steht sie dann auch so."
        default: return "\(sets) In \(names.count) Routinen steht sie dann auch so."
        }
    }

    @ViewBuilder private func content(_ history: ExerciseHistory) -> some View {
        if tab == .guide, let exercise { UebungAnleitung(exercise: exercise) }
        else if history.entries.isEmpty { empty }
        else if tab == .history { UebungVerlauf(entries: history.entries) }
        else { UebungFortschritt(history: history) }
    }

    private var head: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.m)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            UebungsBild(exercise?.equipment, size: 62, radius: 17)
            VStack(alignment: .leading, spacing: 3) {
                Text.ganz(model.exerciseName(exerciseID)).scaledFigure(25, relativeTo: .title2).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                if let exercise { Text.ganz(exercise.facts(Exercise.groupNames(exercise.primary + exercise.secondary))).font(.subheadline).foregroundStyle(Theme.textSoft) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 2)
    }

    // MARK: Hinzufügen

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        if isCustom {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Bearbeiten", systemImage: "pencil") { Haptic.tap.play(); isEditing = true }
                    Section { Button("Übung löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); asksDelete = true } }
                } label: { Image(systemName: "ellipsis") }
                    .accessibilityLabel("Übung ändern")
            }
        }
        // Ein leerer Platz bekäme in der Kopfleiste trotzdem eine Glasfläche.
        if let exercise, canAdd {
            ToolbarItem(placement: .primaryAction) {
                switch plus {
                case .none: EmptyView()
                case .pick(let chosen, let goal):
                    let isOn = chosen.wrappedValue.contains(exerciseID)
                    Button { Haptic.select.play(); chosen.wrappedValue.toggle(exerciseID) } label: { Image(systemName: isOn ? "checkmark" : "plus") }.accessibilityLabel(goal).accessibilityAddTraits(isOn ? .isSelected : [])
                case .choose(let action): Button { Haptic.tap.play(); action(exercise) } label: { Image(systemName: "arrow.left.arrow.right") }.accessibilityLabel("Diese Übung nehmen")
                case .routines: routineMenu { Image(systemName: "plus") }.accessibilityLabel("Zur Routine hinzufügen")
                }
            }
        }
    }

    private func routineMenu(@ViewBuilder _ label: () -> some View) -> some View {
        Menu {
            ForEach(model.data.routines) { item in Button(item.name) { Haptic.tap.play(); routine = item } }
            Section { Button("Neue Routine", systemImage: "plus") { Haptic.tap.play(); routine = Routine(name: "") } }
        } label: { label() }
    }

    // MARK: Leer

    private var empty: some View {
        FitnessLeer("Noch nicht trainiert", "Nach deinem ersten Satz stehen hier Gewicht, Wiederholungen und dein Fortschritt.") {
            Image(systemName: "stopwatch").font(.system(size: 28, weight: .medium))
        } actions: {
            if let exercise {
                Group {
                    switch plus {
                    case .none: EmptyView()
                    case .pick(let chosen, let goal):
                        FitnessKnopf(chosen.wrappedValue.contains(exerciseID) ? "Auswahl aufheben" : goal) { chosen.wrappedValue.toggle(exerciseID); dismiss() }
                    case .choose(let action): FitnessKnopf("Diese Übung nehmen") { action(exercise) }
                    case .routines: routineMenu { FitnessKnopfText("Zur Routine hinzufügen") }.menuStyle(.button).buttonStyle(.fitness)
                    }
                }
                .frame(maxWidth: 280)
                FitnessLink("Anleitung ansehen") { tab = .guide }
            }
        }
    }
}

// MARK: Fortschritt

/// Kurve mit Zeitraum und Messgröße, Bestwerte und das letzte Training.
private struct UebungFortschritt: View {
    let history: ExerciseHistory
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chosenMeasure: ExerciseHistory.Measure?
    @State private var chosenPeriod: ExerciseHistory.Period?

    private var now: Date { Date() }
    private var measure: ExerciseHistory.Measure { chosenMeasure ?? history.usualMeasure(in: period, now: now) }
    private var period: ExerciseHistory.Period { chosenPeriod ?? history.usualPeriod(for: chosenMeasure, now: now) }

    var body: some View {
        let curve = history.curve(measure, period, now: now)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 0) { top(curve); if !curve.isEmpty { UebungKurve(samples: curve, measure: measure) } }.fitnessKarte()
            if history.measures.count > 1 {
                FitnessReihe { ForEach(history.measures) { item in FitnessWahl(item.name, isOn: item == measure) { chosenMeasure = item } } }.padding(.horizontal, -Theme.Space.l).padding(.vertical, -Theme.Space.xs)
            }
            tiles
            last
        }
    }

    private func top(_ curve: [Sample]) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.s))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz(measure.title).font(.footnote).foregroundStyle(Theme.textSoft)
                if let summary = ExerciseHistory.summary(curve) {
                    Text.ganz(measure.shown(summary.highest)).scaledFigure(25, relativeTo: .title2).foregroundStyle(Theme.text)
                    if let change = summary.change { note(change) }
                } else {
                    Text.ganz(history.isTrained(in: period, now: now) ? "Dafür gibt es in diesem Zeitraum keine Werte." : "In diesem Zeitraum hast du diese Übung nicht trainiert.").font(.subheadline).foregroundStyle(Theme.Fitness.mid)
                }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            periodMenu
        }
    }

    private func note(_ change: ExerciseHistory.Summary.Change) -> some View {
        let text: String, color: Color
        switch change {
        case .up(let value, let since): text = "\(measure.shown(value)) mehr als \(ExerciseHistory.roughDate(since, now: now))"; color = Theme.good
        case .same(let since): text = "So viel wie \(ExerciseHistory.roughDate(since, now: now))"; color = Theme.Fitness.mid
        case .down(let value): text = "Zuletzt \(measure.shown(value)) weniger"; color = Theme.Fitness.mid
        }
        return Text.ganz(text).font(.footnote).foregroundStyle(color)
    }

    private var periodMenu: some View {
        Menu {
            Picker("Zeitraum", selection: Binding(get: { period }, set: { chosenPeriod = $0 }).haptic(.select)) { ForEach(ExerciseHistory.Period.allCases) { item in Text(item.name).tag(item) } }
        } label: {
            HStack(spacing: 6) { Text(period.name).lineLimit(1); Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).accessibilityHidden(true) }
                .font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.text).padding(.horizontal, 13).frame(minHeight: 30).background(Theme.Fitness.chip, in: .capsule).tapArea(alignment: .top)
        }
        .buttonStyle(.plain).accessibilityLabel("Zeitraum").accessibilityValue(period.name)
    }

    // MARK: Bestwerte

    private var tiles: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 11)) : AnyLayout(HStackLayout(spacing: 11))
        return layout {
            if let best = history.bestSet { tile("trophy", "Bester Satz", TrainingText.result(best.set), TrainingText.mediumDate(best.date)) }
            if let top = history.oneRepMax { tile("chart.line.uptrend.xyaxis", "1RM, geschätzt", ExerciseHistory.Measure.oneRepMax.shown(top.kg.rounded()), "aus \(TrainingText.result(top.set))") }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    private func tile(_ symbol: String, _ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.Fitness.tint).frame(height: 20).padding(.bottom, 6).accessibilityHidden(true)
            Text.ganz(title).font(.footnote).foregroundStyle(Theme.textSoft)
            Text.ganz(value).scaledFigure(20, relativeTo: .title3).foregroundStyle(Theme.text)
            Text.ganz(detail).font(.footnote).foregroundStyle(Theme.textSoft)
        }
        .frame(maxHeight: .infinity, alignment: .top).fitnessKarte(vertical: 14).accessibilityElement(children: .combine)
    }

    @ViewBuilder private var last: some View {
        if let entry = history.entries.first {
            ZeichenReihe(alignment: .center) { FitnessKreis("stopwatch", size: 41, fill: Theme.Fitness.line, hasRim: false) } content: {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz("Letztes Mal, \(TrainingText.shortDate(entry.date))").font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text)
                    Text.ganz(TrainingText.parts([TrainingText.lastTime(entry.sets), entry.volumeText])).font(.footnote).foregroundStyle(Theme.textSoft)
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            .fitnessKarte(vertical: Theme.Space.m).accessibilityElement(children: .combine)
        }
    }
}

extension ExerciseHistory.Measure {
    /// Wert mit Einheit: „62,5 kg“, „1.860 kg“, „12 Wdh.“. Ein Gewicht steht so da, wie es eingetragen ist.
    func shown(_ value: Double) -> String {
        let number: String = self == .weight ? TrainingText.weight(value) : Format.number(value, digits: value == value.rounded() || value >= 1000 ? 0 : 1)
        return "\(number) \(unit)"
    }
}

extension ExerciseHistory.Entry {
    /// „1.860 kg“, ohne Gewicht nichts.
    var volumeText: String? { volumeKg > 0 ? ExerciseHistory.Measure.volume.shown(volumeKg.rounded()) : nil }
}

extension TrainingText {
    /// „23. Dez. 2026“.
    static func mediumDate(_ date: Date) -> String { date.formatted(Date.FormatStyle(locale: german).day().month(.abbreviated).year()) }
    /// „Mi. 23. Dezember“, in einem anderen Jahr mit Jahreszahl.
    static func namedDate(_ date: Date) -> String {
        let calendar = Calendar.current, weekday = weekdaysShort[(calendar.component(.weekday, from: date) + 5) % 7]
        let style = Date.FormatStyle(locale: german).day().month(.wide)
        return "\(weekday). \(date.formatted(calendar.isDate(date, equalTo: Date(), toGranularity: .year) ? style : style.year()))"
    }
    static func parts(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// Linie mit einem Punkt je Training, der letzte hell. Darunter nur das erste und das letzte Datum.
private struct UebungKurve: View {
    let samples: [Sample], measure: ExerciseHistory.Measure
    @State private var selection: Date?

    private var point: ScrubPoint? {
        samples.nearest(to: selection).map { near in ScrubPoint(x: near.date, y: near.value, value: measure.shown(near.value), caption: TrainingText.shortDate(near.date), color: Theme.Fitness.curve) }
    }
    /// Ein einzelnes Training steht in der Mitte.
    private var range: ClosedRange<Date> {
        let first: Date = samples.first?.date ?? Date(), last: Date = samples.last?.date ?? first
        return last > first ? first...last : first.addingTimeInterval(-86_400)...first.addingTimeInterval(86_400)
    }
    private var ends: [Date] { samples.count > 1 ? [range.lowerBound, range.upperBound] : samples.map(\.date) }

    var body: some View {
        Chart {
            ForEach(samples, id: \.date) { sample in
                LineMark(x: .value("Datum", sample.date), y: .value(measure.name, sample.value)).foregroundStyle(Theme.Fitness.curve).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            // Bei sehr vielen Trainings lägen die Punkte übereinander, dann reicht die Linie.
            ForEach(samples.count > 30 ? Array(samples.suffix(1)) : samples, id: \.date) { sample in
                PointMark(x: .value("Datum", sample.date), y: .value(measure.name, sample.value)).symbol { dot(isLast: sample.date == samples.last?.date) }
            }
        }
        .chartXScale(domain: range, range: .plotDimension(startPadding: 14, endPadding: 8))
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: ends) { value in
                AxisValueLabel(anchor: ends.count == 1 ? .top : value.index == 0 ? .topLeading : .topTrailing, collisionResolution: .disabled) {
                    if let date = value.as(Date.self) { Text(TrainingText.shortDate(date)).lineLimit(1).font(.caption).foregroundStyle(Theme.textSoft) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { (_: AxisValue) in
                AxisGridLine().foregroundStyle(Theme.Fitness.chip)
                AxisValueLabel().font(.caption).foregroundStyle(Theme.textSoft)
            }
        }
        .frame(height: 164)
        .scrub($selection, at: point, asPicture: true)
        .padding(.top, ScrubPoint.labelRoom - Theme.Space.l)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(measure.name) im Verlauf").accessibilityValue(spoken)
    }

    private func dot(isLast: Bool) -> some View {
        Circle().fill(isLast ? Theme.text : Theme.Fitness.curve).frame(width: isLast ? 10 : 7, height: isLast ? 10 : 7).padding(2).background(Theme.card, in: .circle)
    }
    private var spoken: String {
        guard let first = samples.first, let last = samples.last else { return "Keine Werte" }
        guard samples.count > 1 else { return "Ein Training mit \(measure.shown(first.value))" }
        return "Von \(measure.shown(first.value)) auf \(measure.shown(last.value)), \(samples.count) Trainings"
    }
}

// MARK: Verlauf

/// Jedes Training mit dieser Übung: Tag, Name und die Sätze als Kacheln. Ein neuer Bestwert trägt einen Pokal.
private struct UebungVerlauf: View {
    let entries: [ExerciseHistory.Entry]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(entries) { entry in
                if entry.id != entries.first?.id { Theme.Fitness.group.frame(height: 1).accessibilityHidden(true) }
                row(entry)
            }
        }
        .fitnessKarte(vertical: Theme.Space.xs)
    }

    private func row(_ entry: ExerciseHistory.Entry) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 2) { date(entry); detail(entry) } } else {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) { date(entry).layoutPriority(1); detail(entry).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing) }
            }
            KapselFluss(spacing: 6, rowSpacing: 6) { ForEach(entry.sets) { set in tile(set, isRecord: set.id == entry.recordID) } }
        }
        .fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.Space.m).accessibilityElement(children: .combine)
    }
    private func date(_ entry: ExerciseHistory.Entry) -> some View { Text.ganz(TrainingText.namedDate(entry.date)).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text) }
    private func detail(_ entry: ExerciseHistory.Entry) -> some View { Text.ganz(TrainingText.parts([entry.title, entry.volumeText])).font(.footnote).foregroundStyle(Theme.Fitness.mid) }

    private func tile(_ set: StrengthSet, isRecord: Bool) -> some View {
        let text = TrainingText.result(set)
        return HStack(spacing: 5) {
            if isRecord { Image(systemName: "trophy").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true) }
            Text.ganz(text, spoken: isRecord ? "\(text), Bestwert" : text)
        }
        .font(.system(.footnote, weight: .semibold).monospacedDigit()).foregroundStyle(isRecord ? Theme.Fitness.tintText : Theme.text)
        .padding(.horizontal, 9).padding(.vertical, Theme.Space.xs)
        .background(isRecord ? Theme.Fitness.tintFill : Theme.Fitness.tile, in: .rect(cornerRadius: 10, style: .continuous))
    }
}

// MARK: Anleitung

/// Welche Muskeln arbeiten, vorn und hinten, und die Ausführung Schritt für Schritt.
private struct UebungAnleitung: View {
    let exercise: Exercise
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(spacing: 14))
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            layout {
                HStack(spacing: 6) { figure(isBack: false); figure(isBack: true) }
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(exercise.primary) { muscle in line(muscle, isPrimary: true) }
                    ForEach(exercise.secondary.filter { !exercise.primary.contains($0) }) { muscle in line(muscle, isPrimary: false) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fitnessKarte(horizontal: Theme.Space.m, vertical: 14)
            let steps = exercise.steps
            ForEach(steps.indices, id: \.self) { index in step(steps[index], number: index + 1) }
        }
    }

    private func figure(isBack: Bool) -> some View { MuskelKoerper(isBack: isBack, primary: exercise.primary, secondary: exercise.secondary).frame(width: 90) }

    private func line(_ muscle: Muscle, isPrimary: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Circle().fill(isPrimary ? Theme.Fitness.mainMuscle : Theme.Fitness.helper).frame(width: 11, height: 11).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text.ganz(muscle.shortName).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text)
                Text.ganz(isPrimary ? "Hauptmuskel" : "hilft mit").font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func step(_ text: String, number: Int) -> some View {
        ZeichenReihe(alignment: .top) {
            Text(verbatim: "\(number)").font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text).frame(minWidth: 30, minHeight: 30).background(Theme.Fitness.line, in: .circle).accessibilityHidden(true)
        } content: {
            Text.ganz(text, spoken: "Schritt \(number): \(text)").font(.callout).foregroundStyle(Theme.text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
        }
        .padding(.horizontal, Theme.Space.xs)
    }
}
