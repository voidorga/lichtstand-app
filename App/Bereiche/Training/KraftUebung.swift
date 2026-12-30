import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was man an einer Übung im laufenden Training tun kann.
enum KraftSchritt {
    case press(StrengthSet), addSet, note, detail, replace, moveUp, moveDown, reorder, skip, linkNext, unlink, remove, plates(Double)
}

/// Karte einer Übung: Kopf mit Uhr und Menü, Notiz, Sätze mit den Pausen dazwischen, darunter „Fortschritt“ und „Satz hinzufügen“.
struct KraftUebungKarte: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let control: KraftSteuerung, block: ExerciseBlock, position: Int
    let focus: FocusState<SatzFeld?>.Binding
    let perform: (KraftSchritt) -> Void

    private static let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
    private var exercise: Exercise? { model.exercise(block.exerciseID) }
    private var name: String { model.exerciseName(block.exerciseID) }
    private var isTimed: Bool { TrainingSets.isTimed(block, exercise) }
    private var count: Int { control.session.blocks.count }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                head
                KraftNotizKnopf("Notiz hinzufügen", note: note, name: "Notiz zu \(name)") { perform(.note) }.padding(.top, Theme.Space.xs).padding(.bottom, 6)
                if block.sets.isEmpty {
                    Text.ganz("Noch keine Sätze.").font(.subheadline).foregroundStyle(Theme.textSoft).padding(.vertical, Theme.Space.s)
                }
                ForEach(block.sets) { set in row(set) }
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.l).padding(.bottom, 19)
            .background(Theme.Fitness.inner, in: Self.shape).overlay { Self.shape.strokeBorder(Theme.Fitness.card, lineWidth: 1) }
            foot
        }
        .background(Theme.Fitness.card, in: Self.shape).overlay { Self.shape.strokeBorder(Theme.Fitness.knob, lineWidth: 1) }
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    /// Was hier und was in jedem Training gilt, zusammen.
    private var note: String { [block.note, model.data.exerciseNotes[block.exerciseID] ?? ""].filter { !$0.isEmpty }.joined(separator: "\n") }

    // MARK: Kopf

    @ViewBuilder private var head: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: 0) { picture; Spacer(minLength: 0); buttons }
                names
            }
        } else {
            HStack(spacing: 10) { picture; names.frame(maxWidth: .infinity, alignment: .leading); buttons }
        }
    }

    private var picture: some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.Fitness.pictureSign)
            .frame(width: 41, height: 41).background(Theme.Fitness.picture, in: .rect(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
    }
    private var symbol: String {
        if exercise?.isTimed == true { return "figure.core.training" }
        return exercise?.equipment == .bodyweight ? "figure.strengthtraining.functional" : "dumbbell.fill"
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text.ganz(name).font(.callout.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Text.ganz(facts).font(.footnote).foregroundStyle(Theme.textSoft)
            if let last { Text.ganz("Letztes Mal \(TrainingText.result(last))").font(.footnote).foregroundStyle(Theme.textSoft) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
    private var facts: String {
        let parts: [String?] = [exercise?.equipment.name, TrainingText.count(block.sets.count, "Satz", "Sätze"), control.session.blocks.groupName(of: block)]
        return TrainingText.joined(parts.compactMap { $0 })
    }
    /// Der passende Satz vom letzten Mal, für den nächsten offenen Satz dieser Übung, sonst für den letzten.
    private var last: StrengthSet? {
        guard let set = block.sets.first(where: { !$0.done }) ?? block.sets.last else { return nil }
        return StrengthMath.previous(for: set, in: block.sets, last: control.lastSets[block.exerciseID] ?? [])
    }

    private var buttons: some View { HStack(spacing: -3) { restMenu; menu }.padding(.trailing, -5.5) }

    /// Uhr: Pause für alle Sätze dieser Übung, hell gefüllt, solange sie an ist.
    private var restMenu: some View {
        let isOn = block.restSeconds > 0
        return Menu {
            Picker("Pause nach jedem Satz", selection: Binding(get: { block.restSeconds }, set: { control.changeRest(ofBlock: block.id, to: $0) })) {
                ForEach(TrainingText.restChoices(with: block.restSeconds), id: \.self) { seconds in Text(TrainingText.rest(seconds)).tag(seconds) }
            }
        } label: { FitnessKreis("stopwatch", size: 33, fill: isOn ? Theme.Fitness.active : Theme.Fitness.knob, hasRim: false) }
            .buttonStyle(.plain).accessibilityLabel("Pause bei \(name)").accessibilityValue(isOn ? TrainingText.spokenTime(block.restSeconds) : "Aus")
    }

    private var menu: some View {
        Menu {
            if exercise != nil { Button("Ausführung und Verlauf", systemImage: "info.circle") { perform(.detail) } }
            if exercise?.equipment == .barbell { Button("Scheiben berechnen", systemImage: "circle.circle") { perform(.plates(plateTarget)) } }
            Section {
                if control.canSkip(block.id), block.sets.contains(where: { !$0.done }) { Button("Übung überspringen", systemImage: "forward.end") { perform(.skip) } }
                Button("Übung tauschen", systemImage: "arrow.triangle.2.circlepath") { perform(.replace) }
            }
            Section {
                if position + 1 < count { Button("Mit nächster verbinden", systemImage: "link") { perform(.linkNext) } }
                if block.supersetGroup != nil { Button("Verbindung lösen", systemImage: "link.badge.plus") { perform(.unlink) } }
            }
            Section {
                if position > 0 { Button("Nach oben", systemImage: "arrow.up") { perform(.moveUp) } }
                if position + 1 < count { Button("Nach unten", systemImage: "arrow.down") { perform(.moveDown) } }
                if count > 1 { Button("Alle umsortieren", systemImage: "arrow.up.arrow.down") { perform(.reorder) } }
            }
            Button("Übung entfernen", systemImage: "trash", role: .destructive) { perform(.remove) }
        } label: { FitnessKreis("ellipsis", size: 33, fill: Theme.Fitness.knob, hasRim: false) }
            .buttonStyle(.plain).accessibilityLabel("Optionen für \(name)")
    }
    private var plateTarget: Double { (block.sets.first { !$0.done && $0.weightKg > 0 } ?? block.sets.last { $0.weightKg > 0 })?.weightKg ?? 20 }

    // MARK: Sätze

    private func row(_ set: StrengthSet) -> some View {
        let title = block.sets.title(of: set)
        return VStack(spacing: 0) {
            KraftZeile(set: binding(set), title: title, mark: set.kind.trainingMark ?? "\(block.sets.number(of: set))", isTimed: isTimed, stand: stand(of: set), focus: focus,
                       press: { perform(.press(set)) }, remove: { change { $0.sets.removeAll { $0.id == set.id } } })
            if showsRest(after: set) { KraftPause(control: control, set: set, planned: block.rest(after: set), title: title, stand: restStand(after: set)) }
        }
        .id(set.id)
    }

    private func stand(of set: StrengthSet) -> KraftZeile.Stand {
        if set.done { return .done }
        guard control.current?.id == set.id else { return .open }
        return control.session.runningSet == nil ? .ready : .running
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

    private func change(_ change: (inout ExerciseBlock) -> Void) {
        guard var new = control.block(block.id) else { return }
        change(&new)
        control.replace(new)
    }
    private func binding(_ set: StrengthSet) -> Binding<StrengthSet> {
        Binding(get: { control.block(block.id)?.sets.first { $0.id == set.id } ?? set },
                set: { new in change { block in if let i = block.sets.firstIndex(where: { $0.id == new.id }) { block.sets[i] = new } } })
    }

    // MARK: Fuß

    private var foot: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            if exercise != nil {
                footButton("Fortschritt", "chart.xyaxis.line", spoken: "Fortschritt bei \(name)") { perform(.detail) }
                if !typeSize.isAccessibilitySize { Theme.Fitness.glass.frame(width: 1, height: 18).accessibilityHidden(true) }
            }
            footButton("Satz hinzufügen", "plus", spoken: "Satz hinzufügen bei \(name)") { perform(.addSet) }
        }
        .padding(.vertical, 4.5)
    }
    private func footButton(_ title: String, _ symbol: String, spoken: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(ganz: title, systemImage: symbol).labelStyle(ZeichenUeberText()).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center).padding(.horizontal, Theme.Space.s).tapArea(maxWidth: .infinity)
        }
        .buttonStyle(.tap).accessibilityLabel(spoken)
    }
}

/// Zwischen zwei Übungen: verbindet sie zum Supersatz oder Zirkel und trennt sie wieder.
struct KraftKette: View {
    let isLinked: Bool, group: String?, press: () -> Void

    var body: some View {
        HStack(spacing: 11.5) {
            line
            Button(action: press) {
                FitnessKreis("link", fill: isLinked ? Theme.Fitness.active : Theme.Fitness.glass, sign: isLinked ? Theme.text : Theme.Fitness.mid)
            }
            .buttonStyle(.tap(.toggle))
            .accessibilityLabel(isLinked ? "Verbindung mit der nächsten Übung lösen" : "Mit der nächsten Übung verbinden").accessibilityValue(isLinked ? group ?? "" : "")
            line
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, 11.5)
    }
    private var line: some View { Theme.Fitness.line.frame(height: 1).frame(maxWidth: .infinity).accessibilityHidden(true) }
}
