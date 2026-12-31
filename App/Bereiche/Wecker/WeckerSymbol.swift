import LichtstandKit
import LichtstandUI
import SwiftUI

/// Der Wecker oben rechts auf der Schlafseite, führt zur eigenen Seite. Klingelt er nicht sicher, trägt er ein Warnzeichen.
struct WeckerSymbol: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let lage = model.wecker
        TimelineView(.everyMinute) { time in
            let sign = lage.display.sign(now: lage.now(time.date))
            NavigationLink { WeckerView().arrivalHaptic() } label: { icon(sign, isOn: lage.display.isOn) }.accessibilityLabel(sign.spoken)
        }
    }

    private func icon(_ sign: WakeSign, isOn: Bool) -> some View {
        Image(systemName: isOn ? "alarm.fill" : "alarm").foregroundStyle(Theme.text)
            .overlay(alignment: .topTrailing) {
                // Nicht höher setzen: Die Kopfleiste schneidet das Zeichen in großer Schrift sonst oben ab.
                if sign.warns {
                    Image(systemName: "exclamationmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(Theme.onAccent, Theme.attention)
                        .font(.system(size: 13, weight: .bold)).offset(x: 6, y: -2)
                }
            }
    }
}
