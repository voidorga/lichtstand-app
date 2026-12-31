import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was auf der Seite an den Standardgetränken geändert ist. Gesichert wird erst mit der ganzen Seite.
struct GetraenkeEntwurf {
    /// `nil`: noch nichts geändert, dann gilt die gesicherte Liste.
    var list: [StandardDrink]?
    var isEditing = false
    /// Seit „Bearbeiten“ wurde etwas entfernt.
    var hasRemoved = false
    var open: GetraenkZiel?
    var asksToReset = false

    static let unsaved = "Deine Getränke sind noch nicht gesichert."
    func isChanged(from saved: [StandardDrink]) -> Bool { list.map { !$0.matches(saved) } ?? false }

    mutating func remove(_ item: StandardDrink, from items: [StandardDrink]) {
        let left = items.filter { $0.id != item.id }
        list = left; hasRemoved = true
        // Die leere Liste hat kein „Fertig“.
        if left.isEmpty { isEditing = false }
    }
}

/// Das Getränk, dessen Blatt offen ist.
struct GetraenkZiel: Identifiable {
    let item: StandardDrink, isNew: Bool
    var id: String { item.id }
}

/// Abschnitt „Standardgetränke“ in einem Formular, für Wasser und Koffein gleich. Die Seite braucht dazu `getraenkeBlaetter` und gibt `isEditing` an `ZielSeite` weiter.
struct GetraenkeAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let drink: Drink
    @Binding var draft: GetraenkeEntwurf

    private var items: [StandardDrink] { draft.list ?? model.data.standardDrinks[drink] }
    private var isFull: Bool { items.count >= StandardDrinks.most }
    private var note: String {
        if draft.isEditing { return draft.hasRemoved ? "Was du schon eingetragen hast, bleibt." : "Zieh ein Getränk an den Griffen an seinen Platz." }
        return isFull ? "Mehr als sechs passen nicht. Entferne eins, um ein neues anzulegen." : "Diese Getränke stehen beim Eintragen als Kacheln bereit."
    }

    var body: some View {
        Section {
            if items.isEmpty {
                empty
            } else {
                ForEach(items) { item in row(item).moveDisabled(!draft.isEditing) }.onMove { source, target in move(source, target) }
                if !draft.isEditing, !isFull { new }
            }
        } header: {
            if items.isEmpty { FormTitel("Standardgetränke") } else {
                TitelMitKnopf("Standardgetränke", button: draft.isEditing ? "Fertig" : "Bearbeiten") {
                    withAnimation { draft.isEditing.toggle(); draft.hasRemoved = false }
                }
            }
        } footer: {
            if !items.isEmpty { Text.ganz(note) }
        }
        .listRowBackground(Theme.card)
        if !items.matches(drink.standard) {
            Section {
                Button(ganz: "Auf Vorgabe zurücksetzen") { draft.asksToReset = true }
                    .buttonStyle(TextButtonStyle()).font(.callout.weight(.semibold)).foregroundStyle(Theme.text).frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
    }

    // MARK: Zeilen

    @ViewBuilder private func row(_ item: StandardDrink) -> some View {
        if draft.isEditing {
            HStack(spacing: 0) {
                Button { withAnimation { draft.remove(item, from: items) } } label: {
                    Image(systemName: "minus.circle.fill").font(.system(size: 22)).symbolRenderingMode(.palette).foregroundStyle(Theme.onAccent, Theme.alert).tapSquare()
                }
                .buttonStyle(.tap).accessibilityLabel("\(item.name) entfernen").padding(.leading, -11)
                content(item).accessibilityElement(children: .combine)
            }
            .formularZeile()
        } else {
            Button(action: { Haptic.tap.play(); draft.open = GetraenkZiel(item: item, isNew: false) }) { Zielzeile { content(item) } }.formularZeile()
        }
    }

    private func content(_ item: StandardDrink) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            ZeichenReihe(alignment: .center) {
                GetraenkSymbol(symbol: item.symbol, color: TagebuchGetraenk.color(drink))
            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    Text.ganz(item.name).foregroundStyle(Theme.text)
                    if item.isQuick {
                        HStack(spacing: 4) { Image(systemName: "plus.circle.fill").imageScale(.small).accessibilityHidden(true); Text.ganz("Im Plus-Menü") }
                            .font(.caption).foregroundStyle(Theme.textSoft)
                    }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            if !isLarge { Spacer(minLength: 0) }
            Text.ganz(TagebuchGetraenk.amount(item, drink)).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var new: some View {
        Button(action: { Haptic.tap.play(); add() }) {
            ZeichenReihe(alignment: .center) {
                GetraenkSymbol(symbol: "plus", color: Theme.accent)
            } content: {
                Text.ganz("Getränk hinzufügen").fontWeight(.semibold).foregroundStyle(Theme.accent).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .formularZeile()
    }

    private var empty: some View {
        VStack(spacing: Theme.Space.s) {
            GetraenkSymbol(symbol: drink == .water ? "drop.fill" : "cup.and.saucer.fill", color: TagebuchGetraenk.color(drink), size: 44)
            Text.ganz("Keine Standardgetränke").font(.headline).foregroundStyle(Theme.text)
            Text.ganz("Du kannst beim Eintragen weiter jede Menge einstellen.").font(.subheadline).foregroundStyle(Theme.textSoft)
            Button(action: add) {
                Text.ganz("Getränk hinzufügen").font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 46)
                    .background(Theme.cardStrong, in: .rect(cornerRadius: 23, style: .continuous)).contentShape(.rect(cornerRadius: 23))
            }
            .buttonStyle(.card).padding(.top, Theme.Space.xs)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.vertical, Theme.Space.m)
    }

    private func add() {
        let item = drink == .water ? StandardDrink(name: "", symbol: "waterbottle.fill", amount: 750, isQuick: true) : StandardDrink(name: "", symbol: "leaf.fill", amount: 70)
        draft.open = GetraenkZiel(item: item, isNew: true)
    }

    private func move(_ source: IndexSet, _ target: Int) {
        var list = items
        list.move(fromOffsets: source, toOffset: target)
        draft.list = list
    }
}

/// Blatt und Rückfrage zu `GetraenkeAbschnitt`. Gehört an die Seite: An einem Abschnitt hinge alles an jeder Zeile einzeln.
private struct GetraenkeBlaetter: ViewModifier {
    @Environment(AppModel.self) private var model
    let drink: Drink
    @Binding var draft: GetraenkeEntwurf

    private var items: [StandardDrink] { draft.list ?? model.data.standardDrinks[drink] }

    func body(content: Content) -> some View {
        content
            .sheet(item: $draft.open) { target in
                GetraenkBlatt(drink: drink, target: target, others: items) { item in
                    var list = items
                    list.put(item, drink)
                    draft.list = list
                } remove: {
                    draft.remove(target.item, from: items)
                }
            }
            .rueckfrage("Zur Vorgabe zurück?", isPresented: $draft.asksToReset) {
                Button("Zurücksetzen", role: .destructive) { Haptic.tap.play(); draft = GetraenkeEntwurf(list: drink.standard) }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); draft.asksToReset = false }
            } message: {
                Text("Deine eigenen Getränke verschwinden aus der Liste. " + (drink == .water ? "Dein Ziel und deine Einträge bleiben." : "Deine Einträge bleiben."))
            }
    }
}

extension View {
    func getraenkeBlaetter(_ drink: Drink, _ draft: Binding<GetraenkeEntwurf>) -> some View { modifier(GetraenkeBlaetter(drink: drink, draft: draft)) }
}
