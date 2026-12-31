import LichtstandKit
import LichtstandUI
import SwiftUI

/// Obergrenze für Koffein als Orientierung und die eigenen Getränke. Ein eigenes Ziel gibt es hier nicht.
struct KoffeinSeite: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var drinks = GetraenkeEntwurf()

    var body: some View {
        ZielSeite(title: "Koffein", isChanged: drinks.isChanged(from: model.data.standardDrinks[.caffeine]), isEditing: drinks.isEditing, unsaved: GetraenkeEntwurf.unsaved, save: save) {
            limit
            GetraenkeAbschnitt(drink: .caffeine, draft: $drinks)
        }
        .getraenkeBlaetter(.caffeine, $drinks)
    }

    private var limit: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 7))
        return Section {
            VStack(spacing: Theme.Space.xs) {
                layout {
                    Text.ganz("Höchstens").font(.headline).foregroundStyle(Theme.textSoft)
                    ZielZahl(value: Format.number(TagebuchGetraenk.caffeineReference), unit: "mg")
                }
                ZielSatz("Orientierung für gesunde Erwachsene (EFSA)")
            }
            .frame(maxWidth: .infinity).accessibilityElement(children: .combine).zielKarte()
        } header: {
            FormTitel("Am Tag", topic: "Koffein", info: TagebuchGetraenk.caffeineInfo)
        }
    }

    private func save() {
        if let list = drinks.list { model.update(\.standardDrinks, recompute: false) { $0[.caffeine] = list } }
    }
}
