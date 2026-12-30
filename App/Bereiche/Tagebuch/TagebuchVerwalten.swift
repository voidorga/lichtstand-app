import LichtstandKit
import LichtstandUI
import SwiftUI

/// Einträge je Gruppe ein- und ausschalten, anheften, verschieben, sortieren, anlegen und eigene löschen.
struct TagebuchVerwaltenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showNew = false
    @State private var pendingDelete: JournalTag?
    @State private var showsPeriods = false

    private var own: [JournalTag] { model.data.tags.filter(\.isCustom) }

    var body: some View {
        NavigationStack {
            List {
                ForEach(JournalTag.Category.allCases, id: \.self) { category in
                    Section(ganz: category.title) {
                        rows(active: category)
                        rows(inactive: category)
                    }
                    .listRowBackground(Theme.card)
                }
                Section {
                    Button(ganz: "Eigenen Eintrag anlegen", systemImage: "plus") { showNew = true }
                }
                .listRowBackground(Theme.card)
                if !own.isEmpty {
                    Section {
                        FreigabeSchalter()
                    } header: { Text.ganz("Für KI freigeben") } footer: { Text.ganz(FreigabeSchalter.note) }
                    .listRowBackground(Theme.card)
                }
                Section {
                    Button(ganz: "Zykluskalender", systemImage: "calendar") { showsPeriods = true }
                }
                .listRowBackground(Theme.card)
            }
            .lichtForm()
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Einträge verwalten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .sheet(isPresented: $showNew) { TagebuchNeuView() }
            .sheet(isPresented: $showsPeriods) { ZyklusBlatt() }
            .confirmationDialog("Eintrag löschen?", isPresented: deleteShown, titleVisibility: .visible, presenting: pendingDelete) { tag in
                Button("„\(tag.name)“ löschen", role: .destructive) { delete(tag) }
            } message: { _ in
                Text("Auch alle Antworten dazu werden gelöscht.")
            }
        }
    }

    private var deleteShown: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    /// Eingeschaltete stehen vorn, in derselben Reihenfolge wie im Journal. Nur sie lassen sich sortieren.
    private func rows(active category: JournalTag.Category) -> some View {
        let tags = model.data.tags.shown(in: category)
        return ForEach(tags) { tag in row(tag).deleteDisabled(!tag.isCustom) }
            .onMove { source, target in
                model.update(\.tags, recompute: false) { $0.move(in: category, from: source, to: target) }
            }
            .onDelete { askToDelete(tags, $0) }
    }

    private func rows(inactive category: JournalTag.Category) -> some View {
        let tags = model.data.tags.filter { !$0.isActive && $0.category == category }
        return ForEach(tags) { tag in row(tag).deleteDisabled(!tag.isCustom) }.onDelete { askToDelete(tags, $0) }
    }

    private func askToDelete(_ tags: [JournalTag], _ offsets: IndexSet) {
        if let index = offsets.first, tags.indices.contains(index) { pendingDelete = tags[index] }
    }

    private func row(_ tag: JournalTag) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .trailing, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        let other: JournalTag.Category = tag.category == .night ? .everyday : .night
        return layout {
            AktionsReihe(name: tag.name) {
                ZeichenReihe(alignment: .center) {
                    Text.ganz(TagebuchEmoji.of(tag)).opacity(tag.isActive ? 1 : 0.45).accessibilityHidden(true)
                } content: {
                    HStack(spacing: Theme.Space.s) {
                        Text.ganz(tag.name).foregroundStyle(tag.isActive ? Theme.text : Theme.textFaint).fixedSize(horizontal: false, vertical: true)
                        if tag.isPinned { Image(systemName: "pin.fill").font(.footnote).foregroundStyle(Theme.accent).accessibilityLabel("Angeheftet") }
                    }
                }
            } actions: {
                Button(tag.isPinned ? "Lösen" : "Anheften", systemImage: tag.isPinned ? "pin.slash" : "pin") { change(tag.id) { $0.isPinned.toggle() } }
                Button("Zu „\(other.title)“ verschieben", systemImage: other == .night ? "moon" : "sun.max") { change(tag.id) { $0.category = other } }
            }
            // `SchalterStil` zeigt die Beschriftung in größter Schrift trotz `labelsHidden`, der Name stünde doppelt da.
            Toggle(ganz: "\(tag.name) anzeigen", isOn: active(tag)).labelsHidden().toggleStyle(.switch)
        }
    }

    private func active(_ tag: JournalTag) -> Binding<Bool> {
        Binding(get: { tag.isActive }, set: { on in change(tag.id) { $0.isActive = on } })
    }

    private func change(_ id: String, _ edit: (inout JournalTag) -> Void) {
        model.update(\.tags, recompute: false) { list in
            if let index = list.firstIndex(where: { $0.id == id }) { edit(&list[index]) }
        }
    }

    private func delete(_ tag: JournalTag) {
        model.update(\.journal, recompute: false) { $0.removeAll { $0.tagID == tag.id } }
        model.update(\.tags) { $0.removeAll { $0.id == tag.id } }
        pendingDelete = nil
    }
}

private enum TagebuchArt: String, CaseIterable, Identifiable {
    case yesNo = "Ja / Nein", amount = "Menge", scale = "Skala 1–5"
    var id: String { rawValue }
}

/// Neuen Eintrag anlegen.
struct TagebuchNeuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var symbol = "star"
    @State private var kind = TagebuchArt.yesNo
    @State private var unit = "Stück"
    @State private var stepText = "1"
    @State private var category = JournalTag.Category.everyday
    @State private var isShared = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isPrivate: Bool { PrivateWords.hide(draft) }
    private var step: Double? { TagebuchZahl.parse(stepText).flatMap { $0 > 0 ? $0 : nil } }
    private var isValid: Bool {
        !trimmedName.isEmpty && (kind != .amount || (step != nil && !unit.trimmingCharacters(in: .whitespaces).isEmpty))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") { TextField(leise: "zum Beispiel Sauna", text: $name) }.listRowBackground(Theme.card)
                Section("Zeichen") { symbolGrid }.listRowBackground(Theme.card)
                Section("Art") {
                    MenueFeld(title: "Art", selection: $kind, options: TagebuchArt.allCases.map { ($0, $0.rawValue) })
                    if kind == .amount {
                        HStack {
                            Text("Einheit")
                            TextField(leise: "Stück", text: $unit).multilineTextAlignment(.trailing)
                        }
                        .formularZeile()
                        TagebuchZahlFeld(title: "Schrittweite", unit: unit, text: $stepText)
                    }
                    MenueFeld(title: "Kategorie", selection: $category, options: JournalTag.Category.allCases.map { ($0, $0.title) })
                }
                .listRowBackground(Theme.card)
                Section {
                    if isPrivate { Text.ganz(FreigabeSchalter.never).foregroundStyle(Theme.textSoft) } else { Toggle(ganz: "Für KI freigeben", isOn: $isShared) }
                } footer: { if !isPrivate { Text.ganz(FreigabeSchalter.note) } }
                .listRowBackground(Theme.card)
            }
            .lichtForm()
            .navigationTitle("Neuer Eintrag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Anlegen") { create() }.disabled(!isValid) }
            }
        }
    }

    private var symbolGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: Theme.Space.s) {
            ForEach(TagebuchEmoji.choices, id: \.symbol) { item in
                let isOn = symbol == item.symbol
                Button {
                    symbol = item.symbol
                } label: {
                    Text.ganz(item.emoji).font(.title3)
                        .frame(width: 46, height: 46)
                        .background(isOn ? Theme.accent.opacity(0.35) : Theme.cardStrong, in: Circle())
                        .overlay { if isOn { Circle().strokeBorder(Theme.accent, lineWidth: 2) } }
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    private var draft: JournalTag {
        let input: JournalTag.Input = switch kind {
        case .yesNo: .yesNo
        case .amount: .amount(unit: unit.trimmingCharacters(in: .whitespaces), step: step ?? 1)
        case .scale: .scale
        }
        return JournalTag(id: "custom-\(UUID().uuidString)", name: trimmedName, symbol: symbol, input: input, daypart: category == .night ? .evening : .day, isCustom: true)
    }

    private func create() {
        var tag = draft
        tag.isShared = isShared && !isPrivate
        model.update(\.tags, recompute: false) { $0.append(tag) }
        dismiss()
    }
}
