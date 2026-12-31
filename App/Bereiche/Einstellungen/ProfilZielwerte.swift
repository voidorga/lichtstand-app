import LichtstandKit
import LichtstandUI
import SwiftUI

/// Welche Seite eine Zeile unter „Zielwerte“ öffnet. Kalorien, Wasser und Gewicht gibt es auch in der Ernährung hinter „Ziele anpassen“.
enum ProfilZiel: String, Identifiable {
    case sleep, energy, water, caffeine, weight
    var id: String { rawValue }

    /// `done`: gesichert. Schlaf und Koffein melden es nicht, beide gibt es nur im Profil.
    @MainActor @ViewBuilder func sheet(done: @escaping () -> Void = {}) -> some View {
        switch self {
        case .sleep: SchlafzielBlatt()
        case .energy: KalorienSeite(done: done)
        case .water: WasserSeite(done: done)
        case .caffeine: KoffeinSeite()
        case .weight: GewichtSeite(done: done)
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
    var body: some View {
        Section {
            ZielwertZeile(title: "Schlaf", symbol: "moon.fill", color: Theme.sleep, value: Format.duration(sleep), detail: profile.ownSleepGoal == nil ? "Nach Empfehlung" : nil) { open(.sleep) }.formularZeile()
            ForEach(NaehrZiel.all) { target in
                ZielwertZeile(target, model, detail: target.id == .water ? "Ziel und Standardgetränke" : nil) { open(target.id) }.formularZeile()
                // Koffein hat kein Ziel, nur eigene Getränke.
                if target.id == .water {
                    ZielwertZeile(title: "Koffein", symbol: "cup.and.saucer.fill", color: Theme.goldEdge, value: nil, detail: "Standardgetränke") { open(.caffeine) }.formularZeile()
                }
            }
        } header: {
            FormTitel("Zielwerte", info: ["An deinem Schlafziel misst Lichtstand deinen Schlaf. Ein eigenes Ziel ändert sich nicht von selbst, sonst gilt die Empfehlung für dein Alter. Zuschläge für Belastung und Schlafdefizit kommen immer dazu.",
                                          "Kalorien, Protein, Wasser und Gewicht sind dieselben Ziele wie auf der Seite Ernährung. Jedes hat seine eigene Seite."])
        }
        .listRowBackground(Theme.card)
    }
}

/// Zeile für ein Ziel, das auch zur Ernährung gehört.
private struct NaehrZiel: Identifiable {
    let id: ProfilZiel, title: String, symbol: String, color: Color
    static let all = [NaehrZiel(id: .energy, title: "Kalorien und Protein", symbol: "fork.knife", color: Theme.nutrition), NaehrZiel(id: .water, title: "Wasser", symbol: "drop.fill", color: Theme.water),
                      NaehrZiel(id: .weight, title: "Gewicht", symbol: "scalemass.fill", color: Theme.load)]

    @MainActor func state(_ model: AppModel) -> (value: String?, detail: String?) {
        let profile = model.data.profile
        switch id {
        case .energy:
            let isOwn = profile.ownKcalGoal != nil
            // Vor den ersten Werten ist der Verbrauch nicht bekannt, eine Zahl spränge gleich danach.
            guard isOwn || !model.awaitsFirstValues else { return (nil, "Automatisch") }
            let energy = GoalSuggestion(profile: profile, records: model.records).energy
            return ("\(Format.number(energy.kcal)) kcal", isOwn ? "Eigenes Ziel" : energy.source == .reference ? "Richtwert" : "Automatisch")
        case .water: return ("\(ZielText.liters(profile.waterGoalMl)) l", nil)
        case .weight: return (profile.weightGoalKg.map(ZielText.kg) ?? "Kein Ziel", nil)
        case .sleep, .caffeine: return (nil, nil)
        }
    }
}

/// „Ziele anpassen“ in der Ernährung. Die Wahl schließt dieses Blatt, erst danach öffnet sich die Seite: Über einem zweiten Blatt ginge dort kein Menü auf.
struct ZielAuswahl: View {
    @Environment(AppModel.self) private var model
    let choose: (ProfilZiel) -> Void

    var body: some View {
        CompactSheet("Ziele anpassen") {
            VStack(spacing: 0) {
                ForEach(NaehrZiel.all) { target in
                    if target.id != NaehrZiel.all.first?.id { Divider().overlay(Theme.line) }
                    ZielwertZeile(target, model) { choose(target.id) }.padding(.vertical, Theme.Space.s)
                }
            }
            .glassCard()
        }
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
            .tapArea(alignment: .leading)
        }
        .foregroundStyle(Theme.text)
    }

    private var label: FarbLabel { FarbLabel(title, symbol, color, detail: detail) }
    @ViewBuilder private var amount: some View { if let value { Text.ganz(value).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true) } }
}

private extension ZielwertZeile {
    /// `detail`: ergänzt den Stand, wo die Seite noch mehr enthält.
    init(_ target: NaehrZiel, _ model: AppModel, detail: String? = nil, open: @escaping () -> Void) {
        let state = target.state(model)
        self.init(title: target.title, symbol: target.symbol, color: target.color, value: state.value, detail: detail ?? state.detail, open: open)
    }
}
