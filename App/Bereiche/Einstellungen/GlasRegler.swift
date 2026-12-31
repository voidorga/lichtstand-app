import LichtstandKit
import LichtstandUI
import SwiftUI

/// Regler für „Stärke des Glases“ und „Stärke der Neigung“. Losgelassen steht er immer genau auf einer Stufe, in der Mitte auf der Vorgabe.
struct StaerkeRegler: View {
    let title: String
    @Binding var level: GlassLevel
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Wo der Finger gerade ist. Danach zählt wieder nur die Stufe, sonst bliebe der Knopf zwischen zweien stehen.
    @State private var finger: Double?

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Space.m))
        VStack(alignment: .leading, spacing: 0) {
            layout {
                Text.ganz(title).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
                Text.ganz(level.text).foregroundStyle(Theme.textSoft).monospacedDigit()
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
            // Ohne `step`: Dann spielt iOS keine eigene Haptik je Stufe, und keine kommt doppelt.
            Slider(value: Binding(get: { finger ?? Double(level.step) }, set: { new in
                if finger != nil { finger = new }
                choose(new)
            }), in: Self.bounds, onEditingChanged: { isDragging in finger = isDragging ? Double(level.step) : nil })
                // Die Höhe hält nur Abstand. Wie groß die Tippfläche ist, legt iOS fest.
                .tint(Theme.accent).frame(minHeight: 44)
                .background { Capsule().fill(Theme.textFaint).frame(width: 2, height: 18) }
                // Mit `step` geht VoiceOver genau eine Stufe weiter.
                .accessibilityRepresentation {
                    Slider(value: Binding(get: { Double(level.step) }, set: { choose($0) }), in: Self.bounds, step: 1) { Text.ganz(title) }.accessibilityValue(level.spoken)
                }
        }
    }

    private static let bounds = Double(GlassLevel.range.lowerBound)...Double(GlassLevel.range.upperBound)
    private func choose(_ place: Double) {
        let next = GlassLevel(nearest: place)
        guard next != level else { return }
        Haptic.slide.play(); level = next
    }
}

/// Eine Karte, auf der das Licht wie bei 10 Grad Neigung steht. Liegt das iPhone gerade, wäre am Regler sonst nichts zu sehen.
struct NeigungBeispiel: View {
    var body: some View {
        Text.ganz("So steht das Licht, wenn du das iPhone 10 Grad nach rechts kippst.").font(.footnote).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true).glassCard(padding: Theme.Space.l, radius: 18)
            .environment(\.glassTiltSample, GlassTilt.tenDegrees)
            .padding(Theme.Space.m).background(Theme.page, in: .rect(cornerRadius: 22, style: .continuous))
    }
}
