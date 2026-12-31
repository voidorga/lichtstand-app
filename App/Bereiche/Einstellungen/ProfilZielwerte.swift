import LichtstandKit
import LichtstandUI
import SwiftUI

/// Welches Blatt die Karte „Mein Ziel“ oder eine Zeile unter „Zielwerte“ öffnet. Die Blätter der Zielwerte gibt es auch auf ihrer eigenen Seite.
enum ProfilZiel: String, Identifiable {
    case personal, sleep, nutrition
    var id: String { rawValue }

    @MainActor @ViewBuilder var sheet: some View {
        switch self {
        case .personal: MeinZielBlatt()
        case .sleep: SchlafzielBlatt()
        case .nutrition: ErnaehrungZieleSheet()
        }
    }
}

/// Die Ziele, an denen Lichtstand den Tag misst, mit ihrem Stand.
struct ProfilZielwerte: View {
    @Environment(AppModel.self) private var model
    /// Was auf der Seite gerade steht. Ein neues Geburtsdatum ändert die Empfehlung sofort.
    let age: Double?
    let open: (ProfilZiel) -> Void

    private var profile: UserProfile { model.data.profile }
    private var sleep: Double { profile.ownSleepGoal ?? SleepGoal(age: age).recommended }
    /// Vor den ersten Werten ist der Verbrauch nicht bekannt, eine Zahl spränge gleich danach.
    private var kcal: String? { profile.kcalGoal == nil && model.awaitsFirstValues ? nil : "\(Format.number(model.foodGoal(on: model.day).kcal)) kcal" }
    /// Angepasst wird nur mit Bewegung aus Apple Health, sonst verspräche die Zeile zu viel.
    private var kcalDetail: String? {
        if profile.adjustsGoalDaily, !model.awaitsFirstValues, GoalSuggestion(profile: profile, records: model.records).canAdjustDaily { return "Jeden Tag angepasst" }
        return profile.kcalGoal == nil ? "Automatisch" : nil
    }
    private var water: String { "\(Format.number(profile.waterGoalMl / 1000, digits: profile.waterGoalMl.truncatingRemainder(dividingBy: 100) == 0 ? 1 : 2)) l" }
    private var weight: String { profile.weightGoalKg.map { "\(Format.number($0, digits: $0.rounded() == $0 ? 0 : 1)) kg" } ?? "Kein Ziel" }

    var body: some View {
        Section {
            ZielwertZeile(title: "Schlaf", symbol: "moon.fill", color: Theme.sleep, value: Format.duration(sleep), detail: profile.ownSleepGoal == nil ? "Nach Empfehlung" : nil) { open(.sleep) }
            ZielwertZeile(title: "Kalorien und Protein", symbol: "fork.knife", color: Theme.nutrition, value: kcal, detail: kcalDetail) { open(.nutrition) }
            ZielwertZeile(title: "Wasser", symbol: "drop.fill", color: Theme.water, value: water) { open(.nutrition) }
            ZielwertZeile(title: "Gewicht", symbol: "scalemass.fill", color: Theme.load, value: weight) { open(.nutrition) }
        } header: {
            FormTitel("Zielwerte", info: ["An deinem Schlafziel misst Lichtstand deinen Schlaf. Ein eigenes Ziel ändert sich nicht von selbst, sonst gilt die Empfehlung für dein Alter. Zuschläge für Belastung und Schlafdefizit kommen immer dazu.",
                                          "Kalorien, Protein, Wasser und Gewicht sind dieselben Ziele wie auf der Seite Ernährung."])
        }
        .listRowBackground(Theme.card)
    }
}

/// Zeile mit Stand am Rand. In den Bedienungshilfe-Größen steht er unter dem Titel.
private struct ZielwertZeile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String, symbol: String, color: Color, value: String?
    var detail: String?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Zielzeile {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) { label; amount }
                } else {
                    HStack(spacing: Theme.Space.s) { label; Spacer(minLength: 0); amount.multilineTextAlignment(.trailing).layoutPriority(1) }
                }
            }
        }
        .formularZeile()
    }

    private var label: FarbLabel { FarbLabel(title, symbol, color, detail: detail) }
    @ViewBuilder private var amount: some View { if let value { Text.ganz(value).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true) } }
}
