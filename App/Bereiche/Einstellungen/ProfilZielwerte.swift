import LichtstandKit
import LichtstandUI
import SwiftUI

/// Welches Blatt eine Zeile unter „Zielwerte“ öffnet. Die Blätter der Zielwerte gibt es auch auf ihrer eigenen Seite.
enum ProfilZiel: String, Identifiable {
    case sleep, nutrition, water, caffeine
    var id: String { rawValue }

    @MainActor @ViewBuilder var sheet: some View {
        switch self {
        case .sleep: SchlafzielBlatt()
        case .nutrition: ErnaehrungZieleSheet()
        case .water: WasserSeite()
        case .caffeine: KoffeinSeite()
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
    private var water: String { "\(ZielText.liters(profile.waterGoalMl)) l" }
    private var weight: String { profile.weightGoalKg.map { "\(Format.number($0, digits: $0.rounded() == $0 ? 0 : 1)) kg" } ?? "Kein Ziel" }

    var body: some View {
        Section {
            ZielwertZeile(title: "Schlaf", symbol: "moon.fill", color: Theme.sleep, value: Format.duration(sleep), detail: profile.ownSleepGoal == nil ? "Nach Empfehlung" : nil) { open(.sleep) }
            ZielwertZeile(title: "Kalorien und Protein", symbol: "fork.knife", color: Theme.nutrition, value: kcal, detail: profile.kcalGoal == nil ? "Automatisch" : nil) { open(.nutrition) }
            ZielwertZeile(title: "Wasser", symbol: "drop.fill", color: Theme.water, value: water, detail: "Ziel und Standardgetränke") { open(.water) }
            ZielwertZeile(title: "Koffein", symbol: "cup.and.saucer.fill", color: Theme.goldEdge, value: nil, detail: "Standardgetränke") { open(.caffeine) }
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
        Button(action: { Haptic.tap.play(); open() }) {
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
