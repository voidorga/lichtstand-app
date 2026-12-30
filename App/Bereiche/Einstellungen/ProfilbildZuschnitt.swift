import LichtstandKit
import LichtstandUI
import SwiftUI

/// Foto unter dem Kreis verschieben und vergrößern, mit den Fingern oder mit den Knöpfen darunter.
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
            VStack(spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.s) {
                    move("Nach links schieben", "arrow.left", right: -Self.step)
                    move("Nach oben schieben", "arrow.up", down: -Self.step)
                    move("Nach unten schieben", "arrow.down", down: Self.step)
                    move("Nach rechts schieben", "arrow.right", right: Self.step)
                }
                HStack(spacing: Theme.Space.s) {
                    TagebuchRundknopf(label: "Verkleinern", symbol: "minus") { crop.magnify(by: 1 / Self.zoomStep) }.disabled(crop.zoom <= 1)
                    TagebuchRundknopf(label: "Vergrößern", symbol: "plus") { crop.magnify(by: Self.zoomStep) }.disabled(crop.zoom >= crop.largestZoom)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func move(_ label: String, _ symbol: String, right: Double = 0, down: Double = 0) -> some View {
        TagebuchRundknopf(label: label, symbol: symbol) { crop.move(right: right, down: down) }.disabled(crop.moved(right: right, down: down) == crop)
    }

    private var picture: some View {
        let scale = side / CGFloat(crop.side)
        return Theme.page.frame(width: side, height: side)
            .overlay(alignment: .topLeading) {
                Image(uiImage: image).resizable().interpolation(.high).frame(width: CGFloat(crop.width) * scale, height: CGFloat(crop.height) * scale)
                    .offset(x: -CGFloat(crop.left) * scale, y: -CGFloat(crop.top) * scale)
            }
            .overlay { shade }
            .clipShape(.rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .contentShape(.rect)
            // Vorrang vor dem Rollen des Blatts.
            .highPriorityGesture(gesture)
            .onChange(of: isTouched) { if !isTouched { lastWay = .zero; lastZoom = 1 } }
            .accessibilityElement(children: .ignore).accessibilityLabel("Ausschnitt").accessibilityValue("\(Format.number(crop.zoom, digits: 1))-fach vergrößert")
            .accessibilityHint("Schieben und vergrößern kannst du das Foto mit den Knöpfen darunter.")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: crop.magnify(by: Self.zoomStep)
                case .decrement: crop.magnify(by: 1 / Self.zoomStep)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("ausschnitt")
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
