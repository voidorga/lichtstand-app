import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was heute anders war als in der Routine. Jeder Unterschied ist einzeln wählbar, geändert wird erst mit „Routine anpassen“.
struct KraftRoutineAnpassen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// `session`: das ganze Training samt offener Sätze.
    let session: StrengthSession, adapted: () -> Void
    /// Die Routine, zu der die Liste gehört. Angepasst wird nur genau diese Fassung.
    @State private var shown: Routine
    /// Vom Vorschlag abweichend gewählt.
    @State private var flipped: Set<String> = []
    @State private var hasChanged = false
    /// Inzwischen gelöscht, etwa von einer verbundenen KI.
    @State private var isGone = false
    @State private var isDone = false

    init(routine: Routine, session: StrengthSession, adapted: @escaping () -> Void) { self.session = session; self.adapted = adapted; _shown = State(initialValue: routine) }

    private var changes: [RoutineChange] { isGone ? [] : RoutineChange.list(from: shown, to: session) }
    private func isOn(_ change: RoutineChange) -> Bool { change.isSuggested != flipped.contains(change.id) }

    var body: some View {
        let changes = self.changes
        CompactSheet("Routine anpassen", look: .fitness, pinsActions: true) {
            VStack(alignment: .leading, spacing: 14) {
                Text.ganz(intro).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Fitness.mid).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
                if !changes.isEmpty {
                    FitnessGruppe(inset: 66) {
                        ForEach(changes) { change in
                            KraftUnterschied(change: change, routine: shown, isOn: Binding(get: { isOn(change) }, set: { if $0 == change.isSuggested { flipped.remove(change.id) } else { flipped.insert(change.id) } }))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            if !changes.isEmpty { Button(ganz: "Routine anpassen", action: apply).buttonStyle(.fitness).disabled(!changes.contains { isOn($0) }) }
            Button(ganz: isGone ? "Schließen" : "So lassen") { dismiss() }.buttonStyle(.fitness(.quiet))
        }
        .haptic(.success, trigger: isDone)
        .haptic(.warning, trigger: hasChanged || isGone) { _, new in new }
    }

    private var intro: String {
        if isGone { return "Die Routine „\(shown.name)“ gibt es nicht mehr." }
        if hasChanged { return changes.isEmpty ? "Die Routine hat sich gerade geändert und passt jetzt." : "Die Routine hat sich gerade geändert. Sieh dir die Liste noch einmal an." }
        return "Das war heute anders als in „\(shown.name)“. Was soll ab jetzt gelten?"
    }

    /// Hat inzwischen jemand die Routine geändert, etwa eine verbundene KI, steht erst die neue Liste da.
    private func apply() {
        guard !isDone else { return }
        guard let current = model.data.routines.first(where: { $0.id == shown.id }) else {
            isGone = true
            AccessibilityNotification.Announcement(intro).post()
            return
        }
        guard current == shown else {
            shown = current; flipped = []; hasChanged = true
            AccessibilityNotification.Announcement(intro).post()
            return
        }
        isDone = true
        let new = current.applying(changes.filter { isOn($0) })
        model.update(\.routines) { list in if let i = list.firstIndex(where: { $0.id == new.id }) { list[i] = new } }
        adapted()
        dismiss()
    }
}

/// Ein Unterschied mit Schalter. In größter Schrift steht der Schalter unter dem Text.
private struct KraftUnterschied: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let change: RoutineChange, routine: Routine
    @Binding var isOn: Bool

    /// `new` steht hinter dem Pfeil.
    private struct Zeile { let title: String, old: String, new: String? }

    private func names(_ ids: [String]) -> String {
        let names = ids.map { model.exerciseName($0) }
        return names.count > 1 ? names.dropLast().joined(separator: ", ") + " und " + names[names.count - 1] : names.first ?? ""
    }
    private var row: Zeile {
        let name = names(Array(change.exerciseIDs.prefix(1))), group = change.exerciseIDs.count > 2 ? "Zirkel" : "Supersatz"
        switch change.kind {
        case .sets(_, let before, let after): return Zeile(title: name, old: TrainingText.plan(before), new: TrainingText.plan(after, after: before))
        case .added(let block, _): return Zeile(title: name, old: "Neu: \(TrainingText.plan(block.sets))", new: nil)
        case .removed: return Zeile(title: name, old: "Heute weggelassen", new: nil)
        case .replaced(_, let old, let block): return Zeile(title: name, old: "Statt \(model.exerciseName(old)): \(TrainingText.plan(block.sets))", new: nil)
        case .linked: return Zeile(title: group, old: names(change.exerciseIDs), new: nil)
        case .unlinked: return Zeile(title: "\(group) lösen", old: names(change.exerciseIDs), new: nil)
        case .order: return Zeile(title: "Reihenfolge", old: change.exerciseIDs.map { model.exerciseName($0) }.joined(separator: ", "), new: nil)
        }
    }
    /// Weggelassen heißt beim Übernehmen: raus aus der Routine.
    private func spoken(_ row: Zeile) -> String { if case .removed = change.kind { "\(row.title) entfernen" } else { "\(row.title) übernehmen" } }

    var body: some View {
        let row = self.row, isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        layout {
            picture
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(row.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                detail(row).font(.footnote.weight(.medium)).foregroundStyle(Theme.Fitness.mid)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Toggle(ganz: spoken(row), isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(Theme.Fitness.doneMark).frame(maxWidth: isLarge ? .infinity : nil, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
    }

    @ViewBuilder private var picture: some View {
        switch change.kind {
        case .linked, .unlinked: sign("link")
        case .order: sign("arrow.up.arrow.down")
        default: UebungsBild(change.exerciseIDs.first.flatMap { model.exercise($0)?.equipment })
        }
    }
    private func sign(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.Fitness.pictureSign).frame(width: 41, height: 41)
            .background(Theme.Fitness.picture, in: .rect(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
    }

    @ViewBuilder private func detail(_ row: Zeile) -> some View {
        if let new = row.new {
            let value = Text(verbatim: new).fontWeight(.semibold).foregroundStyle(Theme.Fitness.tintText)
            Text("\(row.old)  \(Image(systemName: "arrow.right"))  \(value)").typesettingLanguage(Umbruchwache.language).accessibilityLabel("Bisher \(row.old), neu \(new)")
        } else { Text.ganz(row.old) }
    }
}
