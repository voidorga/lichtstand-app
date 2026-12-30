import LichtstandKit
import LichtstandUI
import SwiftUI

/// Himmel hinter der Einrichtung. Er wandert mit den Seiten vom Abend über die Nacht in den Tag, die Bilder liegen übereinander und blenden.
struct StartHimmel: View {
    let step: StartStep

    /// Deckkraft der Nacht. Vor dem Morgen scheint das Abendrot wieder durch.
    private var night: Double {
        switch step {
        case .welcome: 0
        case .name: 0.45
        case .birthday: 0.85
        case .sex, .body, .activity, .focus, .reminders, .calculate, .goals, .finish: 1
        case .health: 0.7
        }
    }
    private var day: Double { step == .finish ? 1 : 0 }

    var body: some View {
        ZStack {
            picture(.himmelAbend)
            picture(.himmelNacht).opacity(night)
            TwinklingStars().opacity(night * (1 - day))
            picture(.himmelKlar).opacity(day)
            // Unten dunkler, damit Knöpfe und kleine Schrift auf jedem Himmel gleich gut zu lesen sind.
            Theme.nightPage.opacity(0.12)
            LinearGradient(stops: [.init(color: Theme.nightPage.opacity(0), location: 0.35), .init(color: Theme.nightPage.opacity(0.72), location: 1)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea().accessibilityHidden(true)
    }

    private func picture(_ image: ImageResource) -> some View {
        Color.clear.overlay { Image(image).resizable().scaledToFill() }.clipped()
    }
}
