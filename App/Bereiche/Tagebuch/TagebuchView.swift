import LichtstandKit
import LichtstandUI
import SwiftUI

/// Das offene Blatt mit seinem Tag: Bleibt es über Mitternacht offen, gehört die Antwort weiter zum alten Tag.
private struct EintragsZiel: Identifiable {
    let tag: JournalTag, day: DayKey
    var id: String { "\(tag.id) \(day)" }
}

/// Journal: Woche im Kopf, darunter die Einträge des gewählten Tages.
struct TagebuchView: View {
    @Environment(AppModel.self) private var model
    @State private var showManage = false
    @State private var showNew = false
    @State private var edited: EintragsZiel?
    @State private var hint: TagebuchHinweis?
    @State private var insights = EinblickeWeg()
    @State private var headHeight: CGFloat = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TagebuchWochenleiste().onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headHeight = $0 }
                    VStack(alignment: .leading, spacing: Theme.Space.xl) { dayContent }
                        .padding(.horizontal, Theme.Space.l).padding(.top, 26).padding(.bottom, Theme.Space.xl)
                }
            }
            .unterLeisteAusblenden().kopfFlaeche(headHeight).pageBackground()
            .shownPage(.diary)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { barItems }
            .sheet(isPresented: $showManage) { TagebuchVerwaltenView() }
            .sheet(isPresented: $showNew) { TagebuchNeuView() }
            .sheet(item: $edited) { target in editor(target.tag, on: target.day) }
            .einblickeOeffnen($insights)
            .tagebuchHinweis($hint)
        }
    }

    @ToolbarContentBuilder private var barItems: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { Haptic.tap.play(); insights.open(model) } label: {
                // Aus einem `Label` macht die Kopfleiste nur das Symbol.
                HStack(spacing: 6) { Image(systemName: "sparkles").accessibilityHidden(true); Text("Einblicke") }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).fixedSize().padding(.horizontal, Theme.Space.xs)
            }
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            MehrMenu {
                Button("Einträge verwalten", systemImage: "slider.horizontal.3") { Haptic.tap.play(); showManage = true }
                Button("Eigenen Eintrag anlegen", systemImage: "plus") { Haptic.tap.play(); showNew = true }
            }
        }
    }

    @ViewBuilder private func editor(_ tag: JournalTag, on day: DayKey) -> some View {
        if case .scale = tag.input {
            let current = model.entry(tag.id, on: day)?.value
            TagebuchSkalaBlatt(name: tag.name, day: day, question: tag.id == DefaultTags.morningFeeling.id ? "Wie hast du dich gefühlt?" : nil, selected: current.map { Int($0) }, isMood: model.isMoodScale(tag)) { picked in
                model.setEntry(tag.id, on: day, value: picked.map { Double($0) })
            }
        } else {
            TagebuchMengeSheet(tag: tag, day: day)
        }
    }

    @ViewBuilder private var dayContent: some View {
        switch model.phase {
        case .loading:
            ProgressView(ganz: "Einträge werden geladen").frame(maxWidth: .infinity).padding(Theme.Space.xxl)
        case .failed:
            LoadFailureNote()
            entries
        case .ready:
            entries
        }
    }

    /// Eigene Einträge brauchen keine Messwerte und bleiben auch nach einem Ladefehler benutzbar.
    @ViewBuilder private var entries: some View {
        FremdeKarten(areas: [.journal, .nutrition])
        Text.ganz(introTitle).font(.sectionTitle).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
        everyday
        night
        TagebuchAutomatisch(day: model.selectedDay)
        Button { showManage = true } label: { Label(ganz: "Einträge verwalten", systemImage: "slider.horizontal.3").labelStyle(ZeichenUeberText()) }
            .buttonStyle(TextButtonStyle()).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft)
            .frame(maxWidth: .infinity)
    }

    private var everyday: some View {
        let tags = shown(in: .everyday)
        return TagebuchGruppe(title: JournalTag.Category.everyday.title) {
            TagebuchTrinken(day: model.selectedDay, hint: $hint)
            rows(tags.filter(\.isPinned))
            NavigationLink { ErnaehrungView() } label: {
                TagebuchReihe(emoji: "🥗", title: "Ernährung") { TagebuchWert(foodText); ArrowBox() }
            }
            .buttonStyle(.card)
            TagebuchGewicht(day: model.selectedDay, hint: $hint)
            if model.data.settings.cycle.isOn { ZyklusZeile(day: model.selectedDay) }
            rows(tags.filter { !$0.isPinned })
        }
    }

    private var night: some View {
        let tags = shown(in: .night)
        return TagebuchGruppe(title: JournalTag.Category.night.title, note: JournalNight.span(after: model.selectedDay), spokenNote: JournalNight.spoken(after: model.selectedDay)) {
            rows(tags)
            if tags.isEmpty {
                Button { showManage = true } label: { TagebuchReihe(emoji: "🌙", title: "Einträge auswählen") { ArrowBox() } }.buttonStyle(.card)
            }
        }
    }

    private func shown(in category: JournalTag.Category) -> [JournalTag] {
        model.data.tags.shown(in: category).filter { $0.isShown(on: model.selectedDay, today: model.day) }
    }

    private func rows(_ tags: [JournalTag]) -> some View {
        ForEach(tags) { tag in TagebuchZeile(tag: tag, day: model.selectedDay) { edited = EintragsZiel(tag: tag, day: model.selectedDay) } }
    }

    private var introTitle: String {
        let day = model.selectedDay
        if day == model.day { return "Heutige Einträge" }
        return day == model.day.adding(-1) ? "Einträge von gestern" : "Einträge vom \(TagebuchDatum.short(day))"
    }

    private var foodText: String {
        let meals = model.meals(on: model.selectedDay)
        return meals.isEmpty ? "–" : "\(Format.number(meals.reduce(0) { $0 + $1.nutrients.kcal })) kcal"
    }
}
