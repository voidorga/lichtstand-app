import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alle Routinen nach Kategorie, angeheftete oben: starten, anlegen, bearbeiten, ordnen, löschen.
struct RoutinenView: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    @State private var sheet: RoutinenBlatt?
    /// Vor dem Start steht erst da, was dran ist.
    @State private var starting: UUID?
    @State private var toDelete: Routine?
    @State private var category: String?

    private var routines: [Routine] { model.data.routines }
    private var categories: [String] { RoutineShelf.names(in: routines) }
    /// Mit der letzten Routine verschwindet auch die Kategorie, dann steht wieder alles da.
    private var chosen: String? { categories.first { RoutineShelf.isSame($0, category) && category != nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if routines.isEmpty { empty } else {
                    if !categories.isEmpty { filter }
                    ForEach(RoutineShelf.sections(routines, only: chosen)) { section in block(section) }
                }
            }
            .padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden().pageBackground()
        .navigationTitle("Routinen").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !routines.isEmpty {
                ToolbarItem(placement: .primaryAction) { Button { Haptic.tap.play(); sheet = .edit(Routine(name: "")) } label: { Image(systemName: "plus") }.accessibilityLabel("Neue Routine") }
            }
        }
        .navigationDestination(item: $starting) { RoutineVorDemStart(routineID: $0) }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .edit(let routine): RoutineEditor(routine: routine)
            case .reorder(let routine): TrainingReihenfolge(blocks: routine.blocks, name: routine.name) { ids in model.change(routine) { $0.blocks = $0.blocks.ordered(by: ids) } }
            case .category(let routine): KategorieBlatt(routine: routine) { name in model.change(routine) { $0.routineCategory = name } }
            }
        }
        .rueckfrage("Routine löschen?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), presenting: toDelete) { routine in
            Button("Routine löschen", role: .destructive) { Haptic.tap.play(); model.delete(routine) }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); toDelete = nil }
        } message: { routine in Text(model.deleteMessage(for: routine)) }
    }

    private var empty: some View {
        FitnessLeer("Noch keine Routine", "Leg deine Übungen einmal fest und starte sie danach mit einem Tipp.", isDashed: true) {
            GeraetZeichen(.barbell, size: 43)
        } actions: {
            FitnessKnopf("Routine anlegen") { sheet = .edit(Routine(name: "")) }.frame(maxWidth: 260)
            FitnessLink("Ohne Routine starten") { flow.start(TrainingStart(title: "Freies Training"), model: model) }
        }
        .padding(.horizontal, Theme.Space.l)
    }

    private var filter: some View {
        FitnessReihe {
            FitnessWahl("Alle", isOn: chosen == nil) { category = nil }
            ForEach(categories, id: \.self) { name in FitnessWahl(name, isOn: RoutineShelf.isSame(name, chosen)) { category = name } }
        }
    }

    private func block(_ section: RoutineSection) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let title = section.title {
                Text.ganz(title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSoft).padding(.horizontal, Theme.Space.xs).padding(.top, 18).accessibilityAddTraits(.isHeader)
            }
            ForEach(section.routines) { routine in card(routine) }
        }
        .padding(.horizontal, Theme.Space.l)
    }

    private func card(_ routine: Routine) -> some View {
        RoutineKarte(routine: routine, detail: detail(routine), open: { sheet = .edit(routine) },
                     start: { starting = routine.id }, menu: menu(routine))
    }

    private func menu(_ routine: Routine) -> some View {
        let isPinned = routine.isPinned == true
        return Menu {
            Button(isPinned ? "Lösen" : "Anheften", systemImage: isPinned ? "pin.slash" : "pin") { Haptic.tap.play(); model.change(routine) { $0.isPinned = isPinned ? nil : true } }
            Button("Bearbeiten", systemImage: "pencil") { Haptic.tap.play(); sheet = .edit(routine) }
            if routine.blocks.count > 1 { Button("Reihenfolge ändern", systemImage: "arrow.up.arrow.down") { Haptic.tap.play(); sheet = .reorder(routine) } }
            Button("Kategorie ändern", systemImage: "square.grid.2x2") { Haptic.tap.play(); sheet = .category(routine) }
            Button("Duplizieren", systemImage: "plus.square.on.square") { Haptic.tap.play(); duplicate(routine) }
            Section { Button("Routine löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); toDelete = routine } }
        } label: { FitnessKreis("ellipsis", size: 38, fill: Theme.Fitness.group, hasRim: false) }
            .buttonStyle(.plain).accessibilityLabel("Optionen für \(routine.name)")
    }

    private func detail(_ routine: Routine) -> String {
        let last: Date? = model.finishedSessions.filter { $0.routineID == routine.id }.map(\.start).max()
        return TrainingText.joined([TrainingText.count(routine.blocks.count, "Übung", "Übungen"), last.map { "zuletzt \(TrainingText.shortDate($0))" }].compactMap { $0 })
    }

    private func duplicate(_ routine: Routine) {
        model.update(\.routines) { list in
            guard let i = list.firstIndex(where: { $0.id == routine.id }) else { return }
            list.insert(list[i].duplicate(named: RoutineShelf.copyName(of: list[i].name, among: list.map(\.name))), at: i + 1)
        }
    }
}

private enum RoutinenBlatt: Identifiable {
    case edit(Routine), reorder(Routine), category(Routine)
    var id: String {
        switch self {
        case .edit(let routine): "edit-\(routine.id)"
        case .reorder(let routine): "reorder-\(routine.id)"
        case .category(let routine): "category-\(routine.id)"
        }
    }
}

/// Eine Routine in der Liste: Tipp öffnet sie, rechts starten und das Menü.
private struct RoutineKarte<Options: View>: View {
    let routine: Routine, detail: String, open: () -> Void, start: () -> Void
    let menu: Options
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            Button(action: open) {
                HStack(spacing: 13) {
                    if !typeSize.isAccessibilitySize { RoutineBild(routine: routine, size: 42) }
                    VStack(alignment: .leading, spacing: 1) {
                        // Das Zeichen hängt am Text, sonst stünde es bei zwei Zeilen neben beiden.
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text.ganz(routine.name).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                            if routine.isPinned == true { Image(systemName: "pin").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.Fitness.tint) }
                        }
                        Text.ganz(detail).font(.footnote).foregroundStyle(Theme.textSoft)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.card)
            .accessibilityLabel(routine.name).accessibilityValue(routine.isPinned == true ? "Angeheftet, \(detail)" : detail).accessibilityHint("Öffnet die Routine zum Bearbeiten")
            HStack(spacing: 6) {
                Button(action: start) { FitnessKreis("play.fill", size: 38, fill: Theme.Fitness.knob, hasRim: false) }.buttonStyle(.tap).accessibilityLabel("\(routine.name) starten")
                menu
            }
        }
        .padding(.vertical, Theme.Space.xs).padding(.leading, 14).padding(.trailing, 5)
        .background(Theme.card, in: .rect(cornerRadius: 25, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(Theme.Fitness.rimSoft, lineWidth: 1) }
    }
}

extension AppModel {
    func change(_ routine: Routine, _ change: (inout Routine) -> Void) {
        update(\.routines) { list in if let i = list.firstIndex(where: { $0.id == routine.id }) { change(&list[i]) } }
    }
    func delete(_ routine: Routine) { update(\.routines) { $0.removeAll { $0.id == routine.id } } }

    /// Nennt die Pläne, die ihre Übungen verlieren.
    func deleteMessage(for routine: Routine) -> String {
        let plans: [String] = data.plans.filter { plan in plan.status != .finished && plan.trainingUnits.contains { $0.routineID == routine.id } }.map(\.name)
        switch plans.count {
        case 0: return "„\(routine.name)“ verschwindet aus deiner Liste. Deine erledigten Trainings bleiben."
        case 1: return "„\(routine.name)“ verschwindet auch aus dem Plan „\(plans[0])“. Deine erledigten Trainings bleiben."
        default: return "„\(routine.name)“ verschwindet auch aus \(plans.count) Plänen. Deine erledigten Trainings bleiben."
        }
    }
}

/// Kategorie einer Routine wählen oder eine neue anlegen. Gesichert wird erst mit „Übernehmen“.
struct KategorieBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let name: String, save: (String?) -> Void
    @State private var chosen: String?
    @State private var isWriting = false
    @State private var text = ""
    @FocusState private var isFocused: Bool

    init(routine: Routine, save: @escaping (String?) -> Void) {
        name = routine.name; self.save = save
        _chosen = State(initialValue: RoutineShelf.cleaned(routine.routineCategory))
    }

    private var names: [String] {
        let known = RoutineShelf.names(in: model.data.routines)
        // Eine eben erst vergebene steht noch an keiner gesicherten Routine.
        guard let chosen, !known.contains(where: { RoutineShelf.isSame($0, chosen) }) else { return known }
        return known + [chosen]
    }

    var body: some View {
        CompactSheet("Kategorie", subtitle: name.isEmpty ? nil : name, look: .fitness, pinsActions: true, discards: true) {
            VStack(spacing: Theme.Space.s) {
                ForEach(names, id: \.self) { item in
                    let count = RoutineShelf.count(item, in: model.data.routines)
                    row(item, detail: count == 0 ? nil : TrainingText.count(count, "Routine", "Routinen"), isOn: !isWriting && RoutineShelf.isSame(chosen, item)) { choose(item) }
                }
                row("Ohne Kategorie", detail: nil, isOn: !isWriting && chosen == nil) { choose(nil) }
                if isWriting { field } else { newButton }
            }
        } actions: {
            FitnessKnopf("Übernehmen") { save(result); dismiss() }.disabled(isWriting && result == nil)
        }
    }

    /// Ein getippter Name, den es schon gibt, meint die vorhandene Kategorie.
    private var result: String? { isWriting ? RoutineShelf.known(text, among: names) : chosen }
    private func choose(_ name: String?) { isWriting = false; isFocused = false; chosen = name }

    private func row(_ title: String, detail: String?, isOn: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(title).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                    if let detail { Text.ganz(detail).font(.footnote).foregroundStyle(Theme.Fitness.mid) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if isOn { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.onAccent).frame(width: 26, height: 26).background(Theme.selected, in: .circle) }
            }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(minHeight: 58)
            .background(isOn ? Theme.cardStrong : Theme.Fitness.group, in: shape)
            .overlay { shape.strokeBorder(isOn ? Theme.selected : Theme.Fitness.rimSoft, lineWidth: isOn ? 2 : 1) }.contentShape(shape)
        }
        .buttonStyle(.card(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private static let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    private var newButton: some View {
        Button { text = ""; isWriting = true; Task { isFocused = true } } label: {
            Label(ganz: "Neue Kategorie", systemImage: "plus").labelStyle(ZeichenUeberText()).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                .overlay { Self.shape.strokeBorder(Theme.Fitness.barRim, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }.contentShape(Self.shape)
        }
        .buttonStyle(.card)
    }
    private var field: some View {
        TextField(leise: "Neue Kategorie", text: $text).submitLabel(.done).focused($isFocused).accessibilityLabel("Name der Kategorie")
            .font(.callout.weight(.semibold)).foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(minHeight: 58)
            .background(Theme.cardStrong, in: Self.shape).overlay { Self.shape.strokeBorder(Theme.selected, lineWidth: 2) }.tippKasten($isFocused)
            .onChange(of: text) { if text.count > RoutineShelf.longestName { text = String(text.prefix(RoutineShelf.longestName)) } }
    }
}

extension [Routine] {
    /// Ersetzt eine Routine an ihrem Platz oder hängt eine neue an.
    mutating func keep(_ routine: Routine) { if let i = firstIndex(where: { $0.id == routine.id }) { self[i] = routine } else { append(routine) } }
}
