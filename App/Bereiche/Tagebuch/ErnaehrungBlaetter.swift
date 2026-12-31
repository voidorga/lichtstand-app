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
                        Haptic.tap.play()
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
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { Haptic.tap.play(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if let grams { model.change(meal, grams: grams, date: date, group: group); done("\(meal.food.name) geändert") }
                        Haptic.tap.play(); dismiss()
                    }
                    .disabled(grams == nil)
                }
            }
        }
        .blattHoehe([.medium, .large])
        .onAppear { text = TagebuchZahl.input(meal.grams) }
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
