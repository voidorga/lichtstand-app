import LichtstandKit
import LichtstandUI
import SwiftUI

// Kleine Blätter über dem laufenden Training: Pause, Satzart und Reihenfolge.

/// Eine Pause einstellen. Erst „Übernehmen“ oder „Ohne Pause“ gilt, das X ändert nichts.
struct KraftPausenblatt: View {
    @Environment(\.dismiss) private var dismiss
    /// `exercise`: Name der Übung, wenn die Pause nur nach einem Satz gilt und auch für alle gelten könnte.
    let title: String, subtitle: String, exercise: String?
    /// Sekunden, 0 für keine Pause, und ob sie für alle Sätze der Übung gilt.
    let save: (Int, Bool) -> Void
    @State private var seconds: Int
    @State private var isForAll = false
    private static let choices = [60, 90, 120, 180]

    init(_ title: String, subtitle: String, exercise: String? = nil, seconds: Int, save: @escaping (Int, Bool) -> Void) {
        self.title = title; self.subtitle = subtitle; self.exercise = exercise; self.save = save
        // Ohne Pause beginnt die Auswahl bei zwei Minuten statt bei null.
        _seconds = State(initialValue: seconds == 0 ? 120 : seconds)
    }

    var body: some View {
        CompactSheet(title, subtitle: subtitle, look: .fitness, discards: true) {
            VStack(spacing: 0) {
                HStack(spacing: Theme.Space.l) {
                    step("minus", "15 Sekunden kürzer", by: -15).disabled(seconds <= 15)
                    Text(TrainingText.running(seconds)).lineLimit(1).minimumScaleFactor(0.5).scaledFigure(52, relativeTo: .largeTitle).foregroundStyle(Theme.text)
                        .frame(minWidth: 138).accessibilityLabel(TrainingText.spokenTime(seconds)).accessibilityIdentifier("pausenzeit")
                    step("plus", "15 Sekunden länger", by: 15).disabled(seconds >= 600)
                }
                .padding(.top, Theme.Space.l).padding(.bottom, 18)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.s) { ForEach(Self.choices, id: \.self) { choice($0) } }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 0) { ForEach(Self.choices, id: \.self) { choice($0) } }
                }
                if let exercise {
                    FitnessGruppe { FitnessSchalter("Für alle Sätze übernehmen", detail: "Alle Pausen bei \(exercise)", symbol: "stopwatch", isOn: $isForAll) }.padding(.top, 14)
                }
            }
        } actions: {
            Button(ganz: "Übernehmen") { save(seconds, isForAll); dismiss() }.buttonStyle(.fitness)
            Button(ganz: "Ohne Pause") { save(0, isForAll); dismiss() }.buttonStyle(.fitness(.quiet))
        }
    }

    private func step(_ symbol: String, _ name: String, by amount: Int) -> some View {
        Button { seconds = min(max(seconds + amount, 15), 600) } label: { FitnessKreis(symbol, size: 56) }.buttonStyle(.tap(.select)).accessibilityLabel(name)
    }

    private func choice(_ value: Int) -> some View {
        let isOn = seconds == value
        return Button { seconds = value } label: {
            Text(TrainingText.running(value)).lineLimit(1).fixedSize().font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(isOn ? Theme.page : Theme.Fitness.bright)
                .padding(.horizontal, 15).frame(minHeight: 36).background(isOn ? Theme.selected : Theme.Fitness.chip, in: .capsule).tapArea(isWide: true)
        }
        .buttonStyle(.tap(.select)).accessibilityLabel(TrainingText.spokenTime(value)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Was ein Satz ist: Arbeit, Aufwärmen, Abkühlen, bis zum Versagen oder ein Dropsatz. Ein Tipp wählt und schließt.
struct KraftSatzart: View {
    @Environment(\.dismiss) private var dismiss
    let title: String, subtitle: String, kind: SetKind
    let choose: (SetKind) -> Void, remove: () -> Void

    var body: some View {
        CompactSheet(title, subtitle: subtitle, look: .fitness) {
            FitnessGruppe {
                ForEach([SetKind.work, .warmup, .cooldown, .failure, .drop], id: \.self) { option in
                    let text = Self.text(option), isOn = option == kind
                    Button { choose(option); dismiss() } label: {
                        FitnessZeile(text.name, detail: text.detail, symbol: text.symbol) {
                            if isOn { Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text) }
                        }
                    }
                    .buttonStyle(.tap(.select)).accessibilityLabel(text.name).accessibilityValue(text.detail).accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        } actions: {
            Button(ganz: "Satz löschen", systemImage: "trash") { remove(); dismiss() }.buttonStyle(.fitness(.remove))
        }
    }

    private static func text(_ kind: SetKind) -> (name: String, detail: String, symbol: String) {
        switch kind {
        case .work: ("Arbeitssatz", "Zählt für Gewicht und Rekorde", "dumbbell.fill")
        case .warmup: ("Aufwärmen", "Zählt nicht mit", "flame.fill")
        case .cooldown: ("Abkühlen", "Zählt nicht mit", "snowflake")
        case .failure: ("Bis zum Versagen", "Bis keine Wiederholung mehr geht", "bolt.fill")
        case .drop: ("Dropsatz", "Ohne Pause mit weniger Gewicht weiter", "line.3.horizontal.decrease")
        }
    }
}

/// Übungen des laufenden Trainings mit dem Griff rechts sortieren. Die Routine bleibt, wie sie ist.
struct KraftReihenfolge: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let control: KraftSteuerung
    @State private var blocks: [ExerciseBlock]
    @State private var heights: [UUID: CGFloat] = [:]

    init(control: KraftSteuerung) { self.control = control; _blocks = State(initialValue: control.session.blocks) }

    var body: some View {
        CompactSheet("Reihenfolge", subtitle: control.session.title, look: .fitness, pinsActions: true, discards: true) {
            VStack(alignment: .leading, spacing: 10) {
                Text.ganz(control.session.routineID == nil ? "Gilt nur für heute." : "Gilt nur für heute. Am Ende kannst du die Routine anpassen.").font(.subheadline).foregroundStyle(Theme.Fitness.mid).padding(.horizontal, 6)
                // Die Liste von iOS bringt Griff, Bewegung und den Weg für VoiceOver mit. Sie rollt nicht selbst, das macht das Blatt.
                List {
                    ForEach(blocks) { block in row(block) }.onMove { from, to in blocks.move(fromOffsets: from, toOffset: to); blocks.normalizeSupersets() }
                }
                .listStyle(.plain).environment(\.editMode, .constant(.active)).environment(\.defaultMinListRowHeight, 0)
                .scrollContentBackground(.hidden).scrollDisabled(true)
                .frame(height: blocks.reduce(0) { $0 + (heights[$1.id] ?? 72) + 8 })
            }
        } actions: {
            Button(ganz: "Fertig") { save(); dismiss() }.buttonStyle(.fitness)
        }
    }

    private func row(_ block: ExerciseBlock) -> some View {
        HStack(spacing: Theme.Space.m) {
            UebungsBild(model.exercise(block.exerciseID)?.equipment, size: 40)
            FitnessText(title: model.exerciseName(block.exerciseID), detail: detail(block))
        }
        .padding(.leading, 14).padding(.vertical, 6).frame(minHeight: 72)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[block.id] = $0 }
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)).listRowSeparator(.hidden)
        .listRowBackground(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card).padding(.vertical, 4))
    }

    private func detail(_ block: ExerciseBlock) -> String {
        let count = block.sets.count, isCurrent = control.current.map { set in block.sets.contains { $0.id == set.id } } ?? false
        if isCurrent, control.doneSets > 0 || control.stage == .working { return "Läuft gerade · \(block.sets.filter(\.done).count) von \(TrainingText.count(count, "Satz", "Sätzen"))" }
        return TrainingText.joined([model.exercise(block.exerciseID)?.equipment.fitnessName, TrainingText.count(count, "Satz", "Sätze")].compactMap { $0 })
    }

    /// Nur Reihenfolge und Verbindungen: Endet dahinter gerade eine Pause, bleibt das erhalten.
    private func save() {
        control.edit { session in
            let now = Dictionary(session.blocks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            session.blocks = blocks.compactMap { block in now[block.id].map { var new = $0; new.supersetGroup = block.supersetGroup; return new } }
        }
    }
}
