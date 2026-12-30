import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

extension AppModel {
    /// Ändert Menge, Uhrzeit und Gruppe eines Eintrags und gleicht den Eintrag in Apple Health an.
    func change(_ meal: MealEntry, grams: Double, date: Date, group: FoodGroup?) {
        var changed = meal
        changed.grams = grams; changed.food.scoreGroup = group
        if date != meal.date { changed.date = date; changed.slot = MealSlot(at: date) }
        update(\.meals) { list in
            if let index = list.firstIndex(where: { $0.id == meal.id }) { list[index] = changed }
        }
        // Beim nächsten Mal gilt die Wahl wieder.
        if group != meal.food.scoreGroup {
            let recipes = data.recipes
            update(\.foods, recompute: false) { $0.setGroup(group, for: meal.food, recipes: recipes) }
        }
        guard !showsSamples else { return }
        Task {
            do {
                try await health.deleteMeals([meal.id])
                if try await health.saveMeal(changed) { noteMealInHealth(meal.id) }
            } catch {
                notice = "Die Änderung ist gespeichert, aber nicht in Apple Health: \(error.localizedDescription)"
            }
        }
    }
}

struct ErnaehrungMengeAendern: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let meal: MealEntry, entry: FoodEntryScore?
    /// Bekommt die Rückmeldung für die Seite darunter.
    let done: (String) -> Void
    @State private var text = ""
    @State private var date: Date
    @State private var group: FoodGroup?

    init(meal: MealEntry, entry: FoodEntryScore?, done: @escaping (String) -> Void) {
        self.meal = meal; self.entry = entry; self.done = done
        _date = State(initialValue: meal.date); _group = State(initialValue: meal.food.scoreGroup)
    }

    private var grams: Double? { TagebuchZahl.grams(text) }
    private static let groups: [(value: FoodGroup?, name: String)] = [(value: nil, name: "Automatisch")] + FoodGroup.allCases.map { (value: Optional($0), name: $0.name) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TagebuchZahlFeld(title: "Menge", unit: "g", text: $text)
                    TagebuchUhrzeit(day: DayKey(meal.date), latest: meal.date, date: $date)
                } header: {
                    Text.ganz(meal.food.name)
                }
                .listRowBackground(Theme.card)
                // Die Punkte gelten für den gesicherten Eintrag, nicht für das, was gerade geändert wird.
                if let entry, grams == meal.grams, group == meal.food.scoreGroup {
                    ErnaehrungEintragPunkte(entry: entry, isToday: DayKey(meal.date) == model.day).listRowBackground(Theme.card)
                }
                Section { MenueFeld(title: "Zählt als", selection: $group, options: Self.groups) }.listRowBackground(Theme.card)
                Section {
                    if let grams { EssenWerteListe(values: meal.food.per100g * (grams / 100)) } else {
                        Text.ganz("Gib eine Menge bis höchstens 5.000 g ein.").foregroundStyle(Theme.textSoft)
                    }
                }
                .listRowBackground(Theme.card)
                Section {
                    Button(ganz: "Eintrag löschen", systemImage: "trash", role: .destructive) {
                        model.deleteMeal(meal)
                        done("\(meal.food.name) gelöscht")
                        dismiss()
                    }
                    .foregroundStyle(Theme.alert).tint(Theme.alert)
                }
                .listRowBackground(Theme.card)
            }
            .unterLeisteAusblenden().lichtForm()
            .navigationTitle("Eintrag ändern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if let grams { model.change(meal, grams: grams, date: date, group: group); done("\(meal.food.name) geändert") }
                        dismiss()
                    }
                    .disabled(grams == nil)
                }
            }
        }
        .blattHoehe([.medium, .large])
        .onAppear { text = TagebuchZahl.input(meal.grams) }
    }
}

struct ErnaehrungZieleSheet: View {
    /// Meldet der Seite darunter, dass gesichert ist.
    var done: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var protein = 1.6
    @State private var automatic = true
    @State private var kcal = 2200.0
    @State private var activity: ActivityLevel?
    @State private var adjustsDaily = false
    /// Was „Jeden Tag anpassen“ bewirkt. Steht beim Öffnen fest, sonst rechnete jede Eingabe neu. `nil`: Apple Health liest noch.
    @State private var daily: GoalSuggestion.DailyEffect?
    @State private var water = 2500.0
    @State private var hasWeightGoal = false
    /// Das Einsetzen der gespeicherten Werte ist keine Bedienung.
    @State private var isLoaded = false
    @State private var weight = ""

    private var weightGoal: Double? { TagebuchZahl.parse(weight).flatMap { $0 >= 20 && $0 <= 350 ? $0 : nil } }
    /// Letztes bekanntes Gewicht bis heute.
    private var current: Double? { model.records.values.filter { $0.weightKg != nil }.max { $0.day < $1.day }?.weightKg }

    var body: some View {
        NavigationStack {
            Form {
                Section(ganz: "Protein") {
                    Stepper(value: $protein, in: 0.8...3.0, step: 0.1) { Text.ganz("\(Format.number(protein, digits: 1)) g je kg Körpergewicht") }
                }
                .listRowBackground(Theme.card)
                Section {
                    Toggle(ganz: "Automatisch aus dem Verbrauch", isOn: $automatic)
                    if !automatic {
                        Stepper(value: $kcal, in: 1200...6000, step: 50) { Text.ganz("\(Format.number(kcal)) kcal") }
                    }
                    dailyToggle
                } header: {
                    FormTitel("Kalorien", info: ["Lichtstand rechnet mit Gewicht, Größe, Alter, Geschlecht und Aktivität. Kennt Apple Health mindestens 3 Tage, zählt dein gemessener Verbrauch.",
                                                 "Passt sich das Ziel jeden Tag an, startet es mit deinem üblichen Tag. Es steigt, sobald du dich mehr bewegt hast als sonst am ganzen Tag. An ruhigen Tagen sinkt es ab 20 Uhr. Dafür braucht es Messungen von 3 Tagen und Puls über den Tag.",
                                                 "Es ändert sich höchstens um ein Fünftel und sinkt nie unter 1.400 kcal. Dein Protein und vergangene Tage bleiben gleich."])
                }
                .listRowBackground(Theme.card)
                activitySection
                weightSection
                Section(ganz: "Wasser") {
                    Stepper(value: $water, in: 1000...6000, step: 250) { Text.ganz("\(Format.number(water)) ml am Tag") }
                }
                .listRowBackground(Theme.card)
            }
            .unterLeisteAusblenden().lichtForm()
            .haptic(.select, trigger: [protein, kcal, water]) { _, _ in isLoaded }
            .haptic(.select, trigger: activity) { _, _ in isLoaded }
            .navigationTitle("Ziele")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { save() }.disabled(hasWeightGoal && weightGoal == nil) }
            }
        }
        .onAppear { load() }
        .task { isLoaded = true }
        // Das Blatt kann offen sein, bevor Apple Health gelesen ist.
        .onChange(of: model.awaitsFirstValues) { checkMovement() }
    }

    private var canAdjust: Bool { daily == .raises || daily == .raisesAndLowers }

    /// Grau und aus, solange es nichts bewirkt. Die gespeicherte Wahl bleibt dabei erhalten.
    private var dailyToggle: some View {
        Toggle(isOn: canAdjust ? $adjustsDaily : .constant(false)) {
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz("Jeden Tag anpassen").blassWennGesperrt()
                Text.ganz(dailyNote).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(SchalterStil()).disabled(!canAdjust)
    }

    private var dailyNote: String {
        switch daily {
        case .raisesAndLowers: "An aktiven Tagen mehr, an ruhigen weniger"
        case .raises: "An aktiven Tagen mehr"
        case .lacksBody: "Braucht Gewicht, Größe und Alter"
        case .noMovement: model.needsHealthAccess || model.lacksHealth ? "Braucht Apple Health" : "Noch keine Bewegung aus Apple Health"
        case nil: "Lichtstand liest gerade Apple Health"
        }
    }

    private var activitySection: some View {
        Section {
            ForEach(ActivityLevel.allCases) { level in
                // Noch einmal antippen nimmt die Antwort zurück, sie ist freiwillig.
                Button { activity = activity == level ? nil : level } label: {
                    HStack(spacing: Theme.Space.s) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text.ganz(level.title).foregroundStyle(Theme.text)
                            Text.ganz(level.detail).font(.footnote).foregroundStyle(Theme.textSoft)
                        }
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        if activity == level { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.accent).accessibilityHidden(true) }
                    }
                }
                .formularZeile().accessibilityAddTraits(activity == level ? .isSelected : [])
            }
        } header: {
            FormTitel("Wie aktiv bist du?")
        } footer: {
            Text.ganz("Zählt, bis Apple Health deinen Verbrauch an 3 Tagen kennt.")
        }
        .listRowBackground(Theme.card)
    }

    private func checkMovement() { daily = model.awaitsFirstValues ? nil : GoalSuggestion(profile: model.data.profile, records: model.records).daily }

    private var weightSection: some View {
        Section {
            Toggle(ganz: "Gewichtsziel", isOn: $hasWeightGoal)
            if hasWeightGoal { TagebuchZahlFeld(title: "Zielgewicht", unit: "kg", text: $weight) }
        } header: {
            FormTitel("Gewicht", info: ["Mit einem Ziel passt Lichtstand das automatische Kalorienziel an. Ein festes Kalorienziel bleibt, wie es ist.",
                                        "Liegt das Ziel mehr als 1 kg unter deinem Gewicht, sind es 300 kcal weniger, aber nie unter 1.400 kcal.", "Liegt es mehr als 1 kg darüber, sind es 250 kcal mehr."])
        } footer: {
            if let weightNote { Text.ganz(weightNote) }
        }
        .listRowBackground(Theme.card)
    }

    private var weightNote: String? {
        guard hasWeightGoal else { return model.data.profile.weightGoalKg == nil ? nil : "Beim Sichern wird dein Gewichtsziel gelöscht." }
        guard weightGoal != nil else { return "Gib ein Ziel zwischen 20 und 350 kg ein." }
        return current.map { "Zuletzt gewogen: \(Format.number($0, digits: 1)) kg" } ?? "Es wirkt erst, wenn dein Gewicht bekannt ist."
    }

    private func load() {
        let profile = model.data.profile
        protein = profile.proteinPerKg
        automatic = profile.kcalGoal == nil
        if let fixed = profile.kcalGoal {
            kcal = fixed
        } else if let current = model.report(model.selectedDay)?.nutrition?.scoreGoal.kcal, current >= 1200 {
            kcal = (current / 50).rounded() * 50
        }
        activity = profile.activity
        adjustsDaily = profile.adjustsGoalDaily
        checkMovement()
        water = profile.waterGoalMl
        hasWeightGoal = profile.weightGoalKg != nil
        if let start = profile.weightGoalKg ?? current { weight = TagebuchZahl.input(start) }
    }

    private func save() {
        model.update(\.profile) { profile in
            profile.proteinPerKg = protein
            profile.kcalGoal = automatic ? nil : kcal
            profile.activity = activity
            profile.adjustGoalDaily(adjustsDaily, from: model.day)
            profile.waterGoalMl = water
            profile.weightGoalKg = hasWeightGoal ? weightGoal : nil
        }
        done()
        dismiss()
    }
}

/// Koffein im Körper über den Tag, mit der empfohlenen Zubettgehzeit.
struct ErnaehrungKoffein: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    /// Platz über dem Diagramm für die Bettzeit und den Wert beim Streichen.
    @ScaledMetric(relativeTo: .caption) private var labelSpace: CGFloat = 46
    @State private var selection: Date?

    private var curve: [Sample] { model.report(day)?.nutrition?.caffeineCurve ?? [] }
    private var bedtime: Date? { model.report(day)?.sleep?.tonight.bedtime }

    /// Wert der Kurve beim Zubettgehen, falls sie so weit reicht.
    private var atBedtime: Double? {
        guard let bedtime, let last = curve.last, bedtime <= last.date.addingTimeInterval(1800) else { return nil }
        return curve.min { abs($0.date.timeIntervalSince(bedtime)) < abs($1.date.timeIntervalSince(bedtime)) }?.value
    }

    var body: some View {
        SectionHeader("Koffein im Körper") {
            InfoButton("Koffein im Körper", "Die Kurve ist eine Schätzung: Nach 5 Stunden ist etwa die Hälfte abgebaut.", "Die gestrichelte Linie ist deine empfohlene Zeit zum Schlafen.")
        }
        if curve.contains(where: { $0.value >= 1 }) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if let headline { Text.ganz(headline).font(.headline).foregroundStyle(Theme.text) }
                chart.frame(height: 180).padding(.top, min(labelSpace, 90))
            }
            .glassCard()
        } else {
            EmptyNote(symbol: "cup.and.saucer", title: "Kein Koffein erfasst",
                      text: "Trag Kaffee, Tee oder eine eigene Menge ein, dann siehst du, wie viel noch wirkt.")
        }
    }

    /// Mitternacht oder eine halbe Stunde nach einer späteren Bettzeit, damit ihre Linie im Bild bleibt.
    private var end: Date { max(day.adding(1).start(), bedtime?.addingTimeInterval(1800) ?? .distantPast) }
    /// Obere Beschriftung der Achse in Schritten von 50 mg.
    private var top: Double { max(50, ((curve.map(\.value).max() ?? 0) / 50).rounded(.up) * 50) }

    private var headline: String? {
        guard let bedtime, let atBedtime else { return nil }
        return "Um \(Format.clock(bedtime)) noch etwa \(Format.number(atBedtime)) mg"
    }

    /// Die Stelle der Kurve unter dem Finger.
    private var point: ScrubPoint? {
        guard let selection, let near = curve.min(by: { abs($0.date.timeIntervalSince(selection)) < abs($1.date.timeIntervalSince(selection)) }) else { return nil }
        return ScrubPoint(x: near.date, y: near.value, value: "\(Format.number(near.value)) mg", caption: Format.clock(near.date), color: Theme.goldEdge)
    }

    private var chart: some View {
        Chart {
            ForEach(curve, id: \.date) { sample in
                AreaMark(x: .value("Zeit", sample.date), y: .value("Koffein in mg", sample.value))
                    .foregroundStyle(Theme.goldEdge.opacity(0.25))
                LineMark(x: .value("Zeit", sample.date), y: .value("Koffein in mg", sample.value))
                    .foregroundStyle(Theme.goldEdge)
            }
            if let bedtime {
                RuleMark(x: .value("Zubettgehen", bedtime))
                    .foregroundStyle(Theme.sleep)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    // Nur über der Zeichenfläche: Weiter rechts klebte sie an der Zahl der Achse.
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .plot), y: .disabled)) {
                        HStack(spacing: Theme.Space.xs) {
                            Image(systemName: "bed.double.fill")
                            Text.ganz("Bett \(Format.clock(bedtime))")
                        }
                        .font(.caption)
                        .foregroundStyle(Theme.sleep)
                        .fixedSize()
                        .opacity(selection == nil ? 1 : 0)      // beim Streichen steht dort der Wert
                    }
            }
        }
        .chartYScale(domain: 0...top)
        .hourAxis(day.start()...end)
        .valueAxis(Array(stride(from: 0.0, through: top, by: top / 2))) { "\(Format.number($0)) mg" }
        .scrub($selection, at: point)
        .accessibilityLabel("Verlauf des Koffeins im Körper. \(headline ?? "")")
    }
}
