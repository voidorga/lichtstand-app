import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was man an einer Übung im laufenden Training tun kann.
enum KraftSchritt {
    case press(StrengthSet), choose(StrengthSet), rest(StrengthSet), restForAll, addSet, note, detail, replace, reorder, skip, link, unlink, remove
}

/// Karte einer Übung: Kopf mit Uhr und Menü, letztes Mal, Notiz, Sätze mit den Pausen dazwischen, darunter „Fortschritt“ und „Satz hinzufügen“.
struct KraftUebungKarte: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let control: KraftSteuerung, block: ExerciseBlock
    let focus: FocusState<SatzFeld?>.Binding
    let perform: (KraftSchritt) -> Void

    private static let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
    private var exercise: Exercise? { model.exercise(block.exerciseID) }
    private var name: String { model.exerciseName(block.exerciseID) }
    private var isLinked: Bool { block.supersetGroup != nil }

    var body: some View {
        let records = control.recordSets(of: block.exerciseID)
        // Unter einer Pause fehlt sonst der Abstand, den eine Zeile mitbringt.
        let below = block.sets.last.map { showsRest(after: $0) } == true ? Theme.Space.l : Theme.Space.s
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                head
                if let last = TrainingText.lastTime(control.lastSets[block.exerciseID] ?? []) { lastTime(last).padding(.top, 10) }
                // Im Supersatz zählt die Höhe: Dort steht nur eine Notiz, die es schon gibt. Neu geht es über „…“.
                if isLinked, note.isEmpty { Color.clear.frame(height: 10) } else {
                    KraftNotizKnopf("Notiz hinzufügen", note: note, name: "Notiz zu \(name)") { perform(.note) }.padding(.top, Theme.Space.xs).padding(.bottom, 3)
                }
                if block.sets.isEmpty {
                    Text.ganz("Noch keine Sätze.").font(.subheadline).foregroundStyle(Theme.Fitness.mid).padding(.vertical, Theme.Space.s)
                }
                ForEach(block.sets) { set in row(set, isRecord: records.contains(set.id)) }
            }
            .padding(.horizontal, 15).padding(.top, 15).padding(.bottom, below)
            .background(Theme.Fitness.card, in: Self.shape).overlay { Self.shape.strokeBorder(Theme.Fitness.rimSoft, lineWidth: 1) }
            foot
        }
        .background(Theme.Fitness.inner, in: Self.shape).overlay { Self.shape.strokeBorder(Theme.Fitness.glass, lineWidth: 1) }
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    /// Was hier und was in jedem Training gilt, zusammen.
    private var note: String { [block.note, model.data.exerciseNotes[block.exerciseID] ?? ""].filter { !$0.isEmpty }.joined(separator: "\n") }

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
            Text.ganz(TrainingText.joined([exercise?.equipment.fitnessName, TrainingText.count(block.sets.count, "Satz", "Sätze")].compactMap { $0 }))
                .font(.footnote).foregroundStyle(Theme.Fitness.soft)
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    private func lastTime(_ text: String) -> some View {
        Label(ganz: "Letztes Mal \(text)", systemImage: "arrow.uturn.backward").labelStyle(ZeichenUeberText()).font(.footnote).foregroundStyle(Theme.Fitness.mid)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    private var buttons: some View { HStack(spacing: -1) { rest; menu }.padding(.trailing, -5.5).padding(.vertical, -5.5) }

    /// Uhr: Pause für alle Sätze dieser Übung, hell gefüllt, solange sie an ist.
    private var rest: some View {
        let isOn = block.restSeconds > 0
        return Button { perform(.restForAll) } label: { FitnessKreis("stopwatch", size: 33, fill: isOn ? Theme.Fitness.active : Theme.Fitness.knob, hasRim: false) }
            .buttonStyle(.tap).accessibilityLabel("Pause bei \(name)").accessibilityValue(isOn ? TrainingText.spokenTime(block.restSeconds) : "Aus")
    }

    private var menu: some View {
        Menu {
            Section {
                Button("Notiz zur Übung", systemImage: "doc.text") { Haptic.tap.play(); perform(.note) }
                Button("Übung tauschen", systemImage: "arrow.left.arrow.right") { Haptic.tap.play(); perform(.replace) }
                if isLinked { Button("Supersatz lösen", systemImage: "link") { Haptic.tap.play(); perform(.unlink) } } else if control.session.blocks.count > 1 {
                    Button("Zu Supersatz verbinden", systemImage: "link") { Haptic.tap.play(); perform(.link) }
                }
                if control.session.blocks.count > 1 { Button("Reihenfolge ändern", systemImage: "list.bullet") { Haptic.tap.play(); perform(.reorder) } }
                Button("Pausen ändern", systemImage: "stopwatch") { Haptic.tap.play(); perform(.restForAll) }
            }
            Section {
                if control.canSkip(block.id), block.sets.contains(where: { !$0.done }) { Button("Übung überspringen", systemImage: "forward.end") { Haptic.tap.play(); perform(.skip) } }
                Button("Übung entfernen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); perform(.remove) }
            }
        } label: { FitnessKreis("ellipsis", size: 33, fill: Theme.Fitness.knob, hasRim: false) }
            .buttonStyle(.plain).accessibilityLabel("Optionen für \(name)")
    }

    // MARK: Sätze

    private func row(_ set: StrengthSet, isRecord: Bool) -> some View {
        let title = block.sets.title(of: set), isTimed = set.isTimed, stand = stand(of: set)
        let showsRest = showsRest(after: set), rest = restStand(after: set)
        // Neben der Pause steht der Rekord erst, wenn sie vorbei ist, sonst fehlte dort der Platz für −15 und +15.
        let isBesideRest = showsRest && rest != .running && rest != .planned
        return VStack(spacing: 0) {
            KraftZeile(control: control, set: binding(set), title: title, mark: set.kind.trainingMark ?? "\(block.sets.number(of: set))", isTimed: isTimed,
                       hasNoWeight: exercise?.equipment == .bodyweight, showsWeight: exercise?.countsRepsOnly != true, stand: stand, focus: focus, press: { perform(.press(set)) }, choose: { perform(.choose(set)) })
            if stand == .running, isTimed, let goal = set.seconds, goal > 0 { KraftHalten(control: control, goal: goal) }
            if isRecord, !isBesideRest { KraftRekord(control: control, setID: set.id).padding(.vertical, Theme.Space.xs) }
            if showsRest {
                KraftPause(control: control, set: set, planned: block.rest(after: set), title: title, stand: rest, isRecord: isRecord && isBesideRest) { perform(.rest(set)) }
            } else if set.id != block.sets.last?.id { Color.clear.frame(height: Theme.Space.xs) }
        }
        .id(set.id)
    }

    private func stand(of set: StrengthSet) -> KraftZeile.Stand {
        if set.done { return .done }
        guard control.current?.id == set.id else { return .open }
        if control.session.runningSet != nil { return .running }
        // Angehalten ist kein Satz dran, erst wieder nach „Weiter trainieren“.
        return control.isPaused ? .open : .ready
    }

    /// Eine laufende steht immer da, sonst nur, wo eine kommt. Bei ausgeschalteter Uhr bleiben eigene Pausen einzelner Sätze.
    private func showsRest(after set: StrengthSet) -> Bool {
        if control.rest?.setID == set.id { return true }
        return control.session.expectsRest(after: set.id) && (block.restSeconds > 0 || set.restSeconds ?? 0 > 0)
    }
    private func restStand(after set: StrengthSet) -> KraftPause.Stand {
        if control.rest?.setID == set.id { return .running }
        guard set.done else { return .planned }
        return control.session.restTaken(after: set.id).map { .taken($0) } ?? .over
    }

    private func binding(_ set: StrengthSet) -> Binding<StrengthSet> {
        Binding(get: { control.block(block.id)?.sets.first { $0.id == set.id } ?? set }, set: { control.change($0) })
    }

    // MARK: Fuß

    private var foot: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            if exercise != nil {
                footButton("Fortschritt", "chart.xyaxis.line", spoken: "Fortschritt bei \(name)") { perform(.detail) }
                if !typeSize.isAccessibilitySize { Theme.Fitness.buttonRim.frame(width: 1, height: 18).accessibilityHidden(true) }
            }
            footButton("Satz hinzufügen", "plus", spoken: "Satz hinzufügen bei \(name)") { perform(.addSet) }
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
    }
    private func footButton(_ title: String, _ symbol: String, spoken: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(ganz: title, systemImage: symbol).labelStyle(ZeichenUeberText()).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center).tapArea(maxWidth: .infinity)
        }
        .buttonStyle(.tap).accessibilityLabel(spoken)
    }
}

/// Übungen eines Supersatzes oder Zirkels: links ein Balken, darüber die Runde.
struct KraftGruppe<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(ganz: title, systemImage: "link").labelStyle(ZeichenUeberText()).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Fitness.tintText)
                .multilineTextAlignment(.leading).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: content)
        }
        .padding(.leading, Theme.Space.m)
        .overlay(alignment: .leading) { Capsule().fill(Theme.Fitness.workSign).frame(width: 4).padding(.vertical, 26).accessibilityHidden(true) }
    }
}

/// Zwischen zwei Übungen: verbindet sie zum Supersatz oder Zirkel und trennt sie wieder.
struct KraftKette: View {
    let isLinked: Bool, press: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            line
            Button(action: press) {
                FitnessKreis("link", size: 36, fill: isLinked ? Theme.Fitness.chain : Theme.Fitness.chip, sign: isLinked ? Theme.Fitness.tintText : Theme.Fitness.mid)
            }
            .buttonStyle(.tap(.toggle))
            .accessibilityLabel(isLinked ? "Supersatz lösen" : "Zu Supersatz verbinden").accessibilityHint(isLinked ? "Trennt die Übung darüber von der darunter" : "Verbindet die Übung darüber mit der darunter")
            line
        }
        .padding(.horizontal, 14).padding(.vertical, 5)
    }
    private var line: some View { Theme.Fitness.line.frame(height: 1).frame(maxWidth: .infinity).accessibilityHidden(true) }
}
