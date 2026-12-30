import LichtstandKit
import LichtstandUI
import SwiftUI

/// Leiste über der Tastatur im laufenden Training: Schritte, Scheiben oder die Wahl zwischen Wiederholungen und Dauer, dann „Weiter“.
struct KraftEingabe: View {
    /// `isTimed` fehlt bei einem erledigten Satz, dort gibt es nichts umzuschalten.
    let part: SatzFeld.Part, stepText: String, showsPlates: Bool, isTimed: Bool?
    let step: (Bool) -> Void, plates: () -> Void, count: (Bool) -> Void, next: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            if part == .amount, isTimed != nil { units }
            button("−\(stepText)", "\(stepText) weniger") { step(false) }
            button("+\(stepText)", "\(stepText) mehr") { step(true) }
            if showsPlates { button("Scheiben", "Scheiben berechnen", isWide: false, action: plates) }
            button("Weiter", "Weiter", fill: Theme.selected, text: Theme.page, action: next)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background {
            // Reicht hinter die Tastatur, sonst schaute an ihren runden Ecken die Seite hervor.
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous).fill(Theme.Fitness.keys).ignoresSafeArea(edges: .bottom)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func button(_ title: String, _ name: String, isWide: Bool = true, fill: Color = Theme.Fitness.glass, text: Color = Theme.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).lineLimit(1).minimumScaleFactor(0.6).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(text)
                .padding(.horizontal, isWide ? 6 : 17).frame(maxWidth: isWide ? .infinity : nil, minHeight: 44).background(fill, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.tap(.select)).accessibilityLabel(name)
    }

    private var units: some View {
        HStack(spacing: 2) { unit("Wdh.", "Wiederholungen", time: false); unit("Dauer", "Dauer", time: true) }
            .background(Theme.orbBottom, in: .capsule).frame(minWidth: 132)
    }
    private func unit(_ title: String, _ name: String, time: Bool) -> some View {
        let isOn = isTimed == time
        return Button { if !isOn { count(time) } } label: {
            Text(title).lineLimit(1).minimumScaleFactor(0.6).font(.subheadline.weight(.semibold)).foregroundStyle(isOn ? Theme.text : Theme.Fitness.mid)
                .frame(maxWidth: .infinity, minHeight: 44).background(isOn ? Theme.Fitness.button : .clear, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.tap(.select)).accessibilityLabel(name).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
