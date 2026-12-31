import LichtstandUI
import SwiftUI

/// Abgesetzte Fläche hinter Uhrzeit und Kopfleiste, solange der Kopf der Seite (Wochenleiste, Zykluskalender) dort noch steht. Sie wandert mit ihm nach oben.
/// `unterLeisteAusblenden()` blendet die Fläche im Inhalt dort aus, ohne diese hier wäre der Kopf oben dunkler und hätte eine Kante.
private struct Kopfflaeche: ViewModifier {
    /// Höhe des Seitenkopfs. `nil`: Die Seite hat gerade keinen.
    let height: CGFloat?, color: Color, radius: CGFloat
    @State private var offset: CGFloat = 0
    func body(content: Content) -> some View {
        content
            // Die Grenze liegt weit über jedem Seitenkopf, auch in größter Schrift. Danach ändert sich beim Rollen nichts mehr.
            .onScrollGeometryChange(for: CGFloat.self) { min(max($0.contentOffset.y + $0.contentInsets.top, 0), 3000) } action: { _, new in offset = new }
            .background(alignment: .top) {
                if let height { Color.clear.frame(height: height).background { UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous).fill(color).padding(.top, -1200) }.offset(y: -offset).accessibilityHidden(true) }
            }
    }
}

extension View {
    /// Nach `unterLeisteAusblenden()` und vor `pageBackground(…)`.
    func kopfFlaeche(_ height: CGFloat?, color: Color = Theme.raised, radius: CGFloat = 0) -> some View { modifier(Kopfflaeche(height: height, color: color, radius: radius)) }
}
