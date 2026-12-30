import LichtstandKit
import LichtstandUI
import SwiftUI

/// Foto unter dem Kreis verschieben und vergrößern, mit den Fingern. Knöpfe dafür stehen nicht da: VoiceOver, Schaltersteuerung und Tastatursteuerung finden dieselben Schritte als Aktionen am Foto.
struct ProfilbildZuschnitt: View {
    let image: UIImage
    @Binding var crop: PhotoCrop
    /// Stand der laufenden Geste, die ihre Werte immer ab dem Anfang zählt.
    @State private var lastWay = CGSize.zero
    @State private var lastZoom = 1.0
    /// Fällt auch dann zurück, wenn iOS die Geste abbricht.
    @GestureState private var isTouched = false

    private let side: CGFloat = 280
    private static let step = 0.1, zoomStep = 1.25

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            picture
            Text.ganz("Schieb das Foto zurecht und zieh es mit zwei Fingern größer.").font(.footnote).foregroundStyle(Theme.textSoft)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    /// Eine Aktion der Bedienungshilfen. Anders als beim Verstellen liest iOS den neuen Stand danach nicht von selbst vor.
    private func change(_ step: (inout PhotoCrop) -> Void) {
        step(&crop)
        AccessibilityNotification.Announcement(place).post()
    }

    /// Vergrößerung und Lage des Fotos im Kreis. Eine Richtung ohne Spielraum fehlt.
    private var place: String {
        var parts = ["\(Format.number(crop.zoom, digits: 1))-fach vergrößert"]
        for (room, start, side) in [(crop.width - crop.side, crop.left, "links"), (crop.height - crop.side, crop.top, "oben")] where room > 1 {
            parts.append("\(Format.percent(start / room)) von \(side)")
        }
        return parts.joined(separator: ", ")
    }

    // In drei Stufen, eine einzige Kette ist dem Typprüfer von Xcode zu lang.
    private var picture: some View {
        adjustable
            .accessibilityAction(named: "Nach links schieben") { change { $0.move(right: -Self.step, down: 0) } }
            .accessibilityAction(named: "Nach rechts schieben") { change { $0.move(right: Self.step, down: 0) } }
            .accessibilityAction(named: "Nach oben schieben") { change { $0.move(right: 0, down: -Self.step) } }
            .accessibilityAction(named: "Nach unten schieben") { change { $0.move(right: 0, down: Self.step) } }
            .accessibilityAction(named: "Vergrößern") { change { $0.magnify(by: Self.zoomStep) } }
            .accessibilityAction(named: "Verkleinern") { change { $0.magnify(by: 1 / Self.zoomStep) } }
            .accessibilityIdentifier("ausschnitt")
    }

    private var adjustable: some View {
        photo
            // Vorrang vor dem Rollen des Blatts.
            .highPriorityGesture(gesture)
            .onChange(of: isTouched) { if !isTouched { lastWay = .zero; lastZoom = 1 } }
            .accessibilityElement(children: .ignore).accessibilityLabel("Ausschnitt").accessibilityValue(place)
            .accessibilityHint("Vergrößern mit Wischen nach oben oder unten, schieben mit den Aktionen.")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: crop.magnify(by: Self.zoomStep)
                case .decrement: crop.magnify(by: 1 / Self.zoomStep)
                @unknown default: break
                }
            }
    }

    private var photo: some View {
        let scale: CGFloat = side / CGFloat(crop.side)
        let width: CGFloat = CGFloat(crop.width) * scale, height: CGFloat = CGFloat(crop.height) * scale
        let left: CGFloat = -CGFloat(crop.left) * scale, top: CGFloat = -CGFloat(crop.top) * scale
        return Theme.page.frame(width: side, height: side)
            .overlay(alignment: .topLeading) {
                Image(uiImage: image).resizable().interpolation(.high).frame(width: width, height: height).offset(x: left, y: top)
            }
            .overlay { shade }
            .clipShape(.rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .contentShape(.rect)
    }

    /// Was außerhalb des Kreises liegt, ist nachher nicht zu sehen.
    private var shade: some View {
        ZStack {
            Path { path in
                path.addRect(CGRect(x: 0, y: 0, width: side, height: side))
                path.addEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
            }
            .fill(Theme.page.opacity(0.65), style: FillStyle(eoFill: true))
            Circle().strokeBorder(Theme.text.opacity(0.8), lineWidth: 2)
        }
        .frame(width: side, height: side).allowsHitTesting(false)
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0).simultaneously(with: MagnifyGesture(minimumScaleDelta: 0))
            .updating($isTouched) { _, isTouched, _ in isTouched = true }
            .onChanged { value in
                if let zoom = value.second.map({ Double($0.magnification) }), zoom > 0 { crop.magnify(by: zoom / lastZoom); lastZoom = zoom }
                if let way = value.first?.translation {
                    crop.move(right: Double((way.width - lastWay.width) / side), down: Double((way.height - lastWay.height) / side))
                    lastWay = way
                }
            }
    }
}
