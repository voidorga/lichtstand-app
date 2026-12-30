import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was sich mit einer Übung machen lässt, in der Liste und auf ihrer Seite.
enum UebungsPlus {
    /// Nur ansehen, etwa aus dem laufenden Training.
    case none
    /// Mehrere auswählen. `goal`: wohin sie kommen, „Zur Routine hinzufügen“.
    case pick(Binding<[String]>, goal: String)
    /// Genau eine nehmen.
    case choose((Exercise) -> Void)
    /// In eine Routine legen, aus dem Katalog.
    case routines
}

/// Durchsuchbare Liste aller Übungen, zuletzt benutzte zuerst. Ein Tipp auf den Namen öffnet die Übung, der Kreis rechts wählt sie.
private struct UebungsListe: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var query: String
    @Binding var filter: ExerciseFilter
    let plus: UebungsPlus, create: () -> Void

    /// Eigene Kennung: Stünde dieselbe Übung zweimal mit derselben Kennung im Stapel, bliebe ihre Zeile unten leer.
    private struct Recent: Identifiable { let exercise: Exercise; var id: String { "zuletzt-\(exercise.id)" } }

    /// Wird nur neu gebaut, wenn sich die eigenen Übungen ändern.
    @State private var search = ExerciseSearch()
    @State private var position = ScrollPosition(edge: .top)
    @State private var showsFilter = false
    @FocusState private var isSearching: Bool

    private var isActive: Bool { !cleanQuery.isEmpty || !filter.isEmpty }
    private var cleanQuery: String { query.trimmingCharacters(in: .whitespaces) }
    private var recent: [Recent] {
        var seen = Set<String>()
        let ids = model.finishedSessions.sorted { $0.start > $1.start }.prefix(12).flatMap(\.blocks).map(\.exerciseID).filter { seen.insert($0).inserted }
        return ids.prefix(8).compactMap { model.exercise($0) }.map(Recent.init)
    }

    var body: some View {
        let matches = search.matches(query, filter: filter)
        // Einmal je Aufbau: Dafür werden alle Trainings sortiert.
        let recent = isActive ? [] : recent
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // In sehr großer Schrift bliebe unter einer festen Leiste mit den Kapseln kaum Platz für Treffer.
                if typeSize.isAccessibilitySize { capsules.padding(.horizontal, -Theme.Space.l) }
                if !recent.isEmpty {
                    title("ZULETZT BENUTZT", spoken: "Zuletzt benutzt")
                    ForEach(recent) { item in row(item.exercise) }
                }
                results(matches)
                if matches.isEmpty { noResult }
            }
            .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden(isBelowPills: true)
        .safeAreaBar(edge: .top) {
            VStack(spacing: Theme.Space.xs) {
                field.padding(.horizontal, Theme.Space.l)
                if !typeSize.isAccessibilitySize { capsules }
            }
        }
        .onChange(of: model.data.customExercises, initial: true) { _, custom in search = ExerciseSearch(custom: custom) }
        // Neue Suche, neuer Anfang: Sonst stünde man mitten oder am Ende der Treffer.
        .scrollPosition($position)
        .onChange(of: query) { position.scrollTo(edge: .top) }
        .onChange(of: filter) { position.scrollTo(edge: .top) }
        .scrollDismissesKeyboard(.immediately)
        .sheet(isPresented: $showsFilter) { UebungsFilterBlatt(filter: filter, count: { search.matches(query, filter: $0).count }) { filter = $0 } }
    }

    // MARK: Leiste

    private var field: some View {
        HStack(spacing: 0) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.Fitness.soft).padding(.trailing, Theme.Space.m).accessibilityHidden(true)
            TextField(leise: "Übung suchen", text: $query).submitLabel(.search).autocorrectionDisabled().focused($isSearching).foregroundStyle(Theme.text)
                .accessibilityLabel("Übung suchen").accessibilityAddTraits(.isSearchField)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Theme.Fitness.quiet).tapSquare() }
                    .buttonStyle(.tap).accessibilityLabel("Suche löschen")
            }
        }
        .padding(.leading, Theme.Space.l).padding(.trailing, query.isEmpty ? Theme.Space.l : Theme.Space.xs).frame(minHeight: 48)
        .background(Theme.Fitness.picture, in: .rect(cornerRadius: 24, style: .continuous))
        .overlay { if isSearching { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.Fitness.current, lineWidth: 1.5) } }
        .tippKasten($isSearching)
    }

    private var capsules: some View {
        FitnessReihe {
            capsule("Alle Muskeln", filter.muscleTitle, name: "Muskel")
            capsule("Alle Geräte", filter.equipmentTitle, name: "Gerät")
        }
    }
    private func capsule(_ all: String, _ chosen: String?, name: String) -> some View {
        Button { isSearching = false; showsFilter = true } label: { FitnessKapsel(chosen ?? all, isOn: chosen != nil, hasArrow: true) }
            .buttonStyle(.tap).accessibilityLabel(name).accessibilityValue(chosen ?? "Alle").accessibilityHint("Öffnet den Filter")
    }

    // MARK: Liste

    /// Ohne Filter nach Buchstaben, mit Muskelfilter der Hauptmuskel zuerst.
    @ViewBuilder private func results(_ matches: [Exercise]) -> some View {
        if !isActive {
            ForEach(search.sections(matches)) { section in
                title(section.id, spoken: section.id)
                ForEach(section.exercises) { exercise in row(exercise) }
            }
        } else {
            let main: [Exercise] = filter.muscles.isEmpty ? matches : matches.filter { !filter.muscles.isDisjoint(with: $0.primary) }
            let also: [Exercise] = filter.muscles.isEmpty ? [] : matches.filter { filter.muscles.isDisjoint(with: $0.primary) }
            ForEach(main) { exercise in row(exercise, hasLine: exercise.id != main.first?.id) }
            if !also.isEmpty {
                title("AUCH BETEILIGT", spoken: "Auch beteiligt")
                ForEach(also) { exercise in row(exercise) }
            }
        }
    }

    private func title(_ text: String, spoken: String) -> some View {
        Text.ganz(text, spoken: spoken).font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.textSoft)
            .padding(.leading, 2).padding(.top, 14).padding(.bottom, 7).accessibilityAddTraits(.isHeader)
    }

    private func row(_ exercise: Exercise, hasLine: Bool = true) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(hasLine ? Theme.Fitness.faint : .clear).frame(height: 1).accessibilityHidden(true)
            HStack(spacing: Theme.Space.s) {
                NavigationLink { UebungDetailView(exerciseID: exercise.id, plus: plus) } label: { UebungsZeile(exercise: exercise) }.buttonStyle(.card)
                circle(exercise)
            }
        }
    }

    @ViewBuilder private func circle(_ exercise: Exercise) -> some View {
        switch plus {
        case .none, .routines: EmptyView()
        case .pick(let chosen, _):
            let isOn = chosen.wrappedValue.contains(exercise.id)
            Button { chosen.wrappedValue.toggle(exercise.id) } label: {
                KraftKreis(isOn ? "checkmark" : "plus", size: 36, fill: isOn ? Theme.selected : Theme.Fitness.rim, sign: isOn ? Theme.onAccent : Theme.text, hasRim: false)
            }
            .buttonStyle(.tap(nil)).accessibilityLabel("\(exercise.name) auswählen").accessibilityAddTraits(isOn ? .isSelected : [])
        case .choose(let action):
            Button { action(exercise) } label: { KraftKreis("arrow.left.arrow.right", size: 36, fill: Theme.Fitness.rim, hasRim: false) }
                .buttonStyle(.tap).accessibilityLabel("\(exercise.name) nehmen")
        }
    }

    private var noResult: some View {
        FitnessLeer("Nichts gefunden", cleanQuery.isEmpty ? "Zu diesem Filter gibt es keine Übung." : "„\(cleanQuery)“ gibt es noch nicht. \(filter.isEmpty ? "Leg" : "Nimm den Filter weg oder leg") die Übung selbst an.") {
            Image(systemName: "magnifyingglass").font(.system(size: 26, weight: .medium))
        } actions: {
            FitnessKnopf("Eigene Übung anlegen", action: create).frame(maxWidth: 280)
            if !filter.isEmpty { FitnessLink("Filter entfernen") { filter = ExerciseFilter() } }
        }
    }
}

extension [String] {
    /// Nimmt eine Übung in die Auswahl oder wieder heraus.
    mutating func toggle(_ id: String) { if let i = firstIndex(of: id) { remove(at: i) } else { append(id) } }
}

/// Bild, Name, Gerät und Hauptmuskel einer Übung.
private struct UebungsZeile: View {
    let exercise: Exercise
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        HStack(spacing: Theme.Space.m) {
            // In sehr großer Schrift braucht der Name den Platz.
            if !typeSize.isAccessibilitySize { UebungsBild(exercise, size: 44, radius: 12) }
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(exercise.name).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text)
                Text.ganz(exercise.facts(Exercise.groupNames(exercise.primary))).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6).frame(minHeight: 62).contentShape(.rect)
    }
}

extension Exercise {
    /// „Eigene“ unterscheidet sie von einer gleichnamigen aus dem Katalog.
    func facts(_ muscles: String) -> String {
        var parts: [String] = id.hasPrefix("eigen-") ? ["Eigene"] : []
        parts.append(equipment.choiceName)
        if !muscles.isEmpty { parts.append(muscles) }
        return parts.joined(separator: " · ")
    }
}

/// Muskeln und Geräte zugleich wählen. Gilt erst mit dem Knopf unten, der die Treffer schon zählt.
private struct UebungsFilterBlatt: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: ExerciseFilter
    private let count: (ExerciseFilter) -> Int, apply: (ExerciseFilter) -> Void

    init(filter: ExerciseFilter, count: @escaping (ExerciseFilter) -> Int, apply: @escaping (ExerciseFilter) -> Void) {
        _draft = State(initialValue: filter); self.count = count; self.apply = apply
    }

    var body: some View {
        CompactSheet("Filter", pinsActions: true, discards: true) {
            VStack(alignment: .leading, spacing: 0) {
                if typeSize.isAccessibilitySize { clear }
                title("Muskel")
                KapselFluss(spacing: Theme.Space.s) {
                    FitnessWahl("Alle", isOn: draft.muscles.isEmpty) { draft.muscles = [] }
                    ForEach(MuscleChoice.allCases) { choice in FitnessWahl(choice.name, isOn: draft.contains(choice)) { draft.toggle(choice) } }
                }
                title("Gerät").padding(.top, Theme.Space.l)
                KapselFluss(spacing: Theme.Space.s) {
                    FitnessWahl("Alle", isOn: draft.equipment.isEmpty) { draft.equipment = [] }
                    ForEach(Equipment.choices, id: \.self) { item in FitnessWahl(item.choiceName, isOn: draft.equipment.contains(item)) { draft.toggle(item) } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            FitnessKnopf("\(TrainingText.count(count(draft), "Übung", "Übungen")) zeigen") { apply(draft); dismiss() }
        }
        .overlay(alignment: .topTrailing) { if !typeSize.isAccessibilitySize { clear.padding(.top, Theme.Space.m).padding(.trailing, Theme.Space.l) } }
    }

    @ViewBuilder private var clear: some View { if !draft.isEmpty { FitnessLink("Leeren") { draft = ExerciseFilter() } } }
    private func title(_ text: String) -> some View {
        Text.ganz(text).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text).padding(.leading, 2).padding(.bottom, Theme.Space.xs).accessibilityAddTraits(.isHeader)
    }
}

/// Alle Übungen zum Nachschlagen: Fortschritt, Verlauf, Anleitung.
struct UebungenView: View {
    @State private var query = ""
    @State private var filter = ExerciseFilter()
    @State private var createsOwn = false

    var body: some View {
        UebungsListe(query: $query, filter: $filter, plus: .routines) { createsOwn = true }
            .pageBackground()
            .navigationTitle("Übungen").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) { Button { createsOwn = true } label: { Image(systemName: "plus") }.accessibilityLabel("Eigene Übung anlegen") }
            }
            .sheet(isPresented: $createsOwn) { EigeneUebungView(name: query, filter: filter) }
    }
}

/// Übungen suchen, filtern und auswählen. Als Sheet mit eigenem NavigationStack.
struct UebungsAuswahl: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// `goal`: Knopf auf der Seite einer Übung, wenn mehrere wählbar sind.
    let title: String, allowsMany: Bool
    var goal = "Zum Training hinzufügen"
    let choose: ([Exercise]) -> Void
    @State private var query = ""
    @State private var filter = ExerciseFilter()
    @State private var chosen: [String] = []
    @State private var createsOwn = false

    private var plus: UebungsPlus { allowsMany ? .pick($chosen, goal: goal) : .choose { take([$0]) } }

    var body: some View {
        NavigationStack {
            UebungsListe(query: $query, filter: $filter, plus: plus) { createsOwn = true }
                // Bleibt auch über der Tastatur erreichbar.
                .fitnessUnten {
                    if !chosen.isEmpty { FitnessKnopf("\(TrainingText.count(chosen.count, "Übung", "Übungen")) hinzufügen") { take(chosen.compactMap { model.exercise($0) }) } }
                }
                .pageBackground()
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", systemImage: "xmark") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) { Button { createsOwn = true } label: { Image(systemName: "plus") }.accessibilityLabel("Eigene Übung anlegen") }
                }
        }
        .haptic(.select, trigger: chosen)
        .sheet(isPresented: $createsOwn) {
            EigeneUebungView(name: query, filter: filter, isAdded: true) { exercise in
                if allowsMany { chosen.append(exercise.id); query = "" } else { take([exercise]) }
            }
        }
    }

    private func take(_ exercises: [Exercise]) { choose(exercises); dismiss() }
}
