import LichtstandUI
import SwiftUI

/// Das Logo genau dort, wo es das Startbild von iOS zeigt (`UILaunchScreen` in `Info.plist`): gleiche Farbe, gleiches Bild, Mitte des ganzen Bildschirms.
/// Der Schein dahinter beginnt bei null, damit beim Wechsel nichts springt.
struct Ladebildschirm: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        ZStack {
            Theme.page
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { time in
                let passed = reduceMotion ? 0 : max(time.date.timeIntervalSince(start), 0)
                Circle()
                    .fill(RadialGradient(colors: [Theme.load.opacity(0.45), Theme.load.opacity(0)], center: .center, startRadius: 44, endRadius: 150))
                    .frame(width: 300, height: 300).opacity((1 - cos(passed * 2 * .pi / 2.6)) / 2)
            }
            Image(.logo)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore).accessibilityLabel("Lichtstand lädt")
    }
}
