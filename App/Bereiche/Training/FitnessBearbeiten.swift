import LichtstandKit
import LichtstandUI
import SwiftUI

extension FitnessSection {
    var name: String {
        switch self {
        case .plans: "Trainingspläne"
        case .routines: "Routinen"
        case .load: "Trainingsbelastung"
        case .endurance: "Ausdauer"
        case .strength: "Krafttraining"
        case .muscles: "Muskelerholung"
        }
    }
    fileprivate var symbol: String {
        switch self {
        case .plans: "calendar"
        case .routines: "list.bullet.rectangle"
        case .load: "gauge.with.needle"
        case .endurance: "figure.run"
        case .strength: "dumbbell"
        case .muscles: "figure.arms.open"
        }
    }
}

/// Welche Bereiche in welcher Reihenfolge auf der Startseite stehen. Gesichert wird erst mit „Fertig“.
struct FitnessBearbeiten: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var home: FitnessHome

    init(home: FitnessHome) { _home = State(initialValue: home) }

    var body: some View {
        NavigationStack {
            List {
                Text.ganz("Zieh die Bereiche in deine Reihenfolge. Ausgeschaltete stehen nicht auf der Startseite.").massSchrift(15).foregroundStyle(Theme.Fitness.mid)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).padding(.top, Theme.Space.l).modifier(FreieZeile(bottom: 14))
                ForEach(home.items) { item in row(item) }.onMove { from, to in
                    guard let start = from.first, home.items.indices.contains(start) else { return }
                    Haptic.select.play()
                    // Nach unten zählt `to` den Platz mit, den der Bereich gerade verlässt.
                    home.move(home.items[start].section, to: to > start ? to - 1 : to)
                }
            }
            .listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 0)
            .unterLeisteAusblenden().pageBackground()
            .fitnessUnten { FitnessKnopf("Fertig") { save() } }
            .navigationTitle("Fitness bearbeiten").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", systemImage: "xmark") { Haptic.tap.play(); dismiss() } } }
        }
    }

    private func save() {
        if home != model.data.settings.fitness { model.update(\.settings, recompute: false) { $0.fitness = home } }
        dismiss()
    }

    private func row(_ item: FitnessHome.Item) -> some View {
        let section = item.section, place = home.items.firstIndex { $0.section == section } ?? 0, isLast = place + 1 == home.items.count
        let shape = UnevenRoundedRectangle(topLeadingRadius: place == 0 ? 26 : 0, bottomLeadingRadius: isLast ? 26 : 0, bottomTrailingRadius: isLast ? 26 : 0, topTrailingRadius: place == 0 ? 26 : 0, style: .continuous)
        return HStack(spacing: Theme.Space.s) {
            FitnessSchalter(section.name, detail: "", symbol: section.symbol, isOn: Binding(get: { item.isShown }, set: { home.show(section, $0) }))
            Image(systemName: "line.3.horizontal").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.Fitness.soft).accessibilityHidden(true)
        }
        .padding(.trailing, Theme.Space.l)
        .background(Theme.Fitness.group, in: shape)
        .overlay(alignment: .bottom) { if !isLast { Rectangle().fill(Theme.Fitness.line).frame(height: 1).padding(.leading, 52).accessibilityHidden(true) } }
        .contentShape(.dragPreview, .rect(cornerRadius: 22, style: .continuous))
        .modifier(FreieZeile(bottom: 0))
        // Ohne Ziehen, etwa mit VoiceOver.
        .accessibilityActions {
            if place > 0 { Button("Nach oben") { Haptic.select.play(); home.move(section, to: place - 1) } }
            if !isLast { Button("Nach unten") { Haptic.select.play(); home.move(section, to: place + 1) } }
        }
    }
}
