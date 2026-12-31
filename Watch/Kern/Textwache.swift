#if DEBUG
import Foundation
import SwiftUI
import WatchKit

/// Nur in den Prüfansichten des Krafttrainings: misst nach dem Bild jeden Text der Seite und schreibt nach stderr, welcher gekürzt ist oder einen anderen überdeckt.
/// `Scripts/bilder.sh` liest die Zeilen und meldet die Seite. Gemessen wird das fertige Layout, nicht das Bild.
/// Ob die Messung überhaupt etwas findet, sagt jedes Mal eine Probe mit absichtlich gekürztem Text.
/// Der Rest der Datei misst Höhen (`Hoehenwache`).
struct Textwache: ViewModifier {
    @State private var isMeasuring = false

    func body(content: Content) -> some View {
        if isMeasuring {
            content
                .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                    GeometryReader { proxy in
                        Color.clear.onAppear { Self.report(layouts, in: proxy) }
                    }.allowsHitTesting(false).accessibilityHidden(true)
                }
                .background { Probe() }
        } else {
            content.task {
                guard Pruefansicht.training != nil else { return }
                // Erst nach dem Bild (Scripts/bilder.sh wartet fünf Sekunden darauf), damit die Messung nichts daran ändert.
                try? await Task.sleep(for: .seconds(7))
                if !Task.isCancelled { isMeasuring = true }
            }
        }
    }

    private static func report(_ layouts: [Text.LayoutKey.AnchoredLayout], in proxy: GeometryProxy) {
        let page = proxy.frame(in: .global), screen = WKInterfaceDevice.current().screenBounds
        // Die Nachbarseiten beim Blättern liegen ganz daneben.
        guard page.minX < screen.maxX - 1, page.maxX > screen.minX + 1 else { return }
        let texts = layouts.map { entry -> (rect: CGRect, isCut: Bool) in
            let origin = proxy[entry.origin]
            let rect = entry.layout.reduce(CGRect.null) { $0.union($1.typographicBounds.rect) }.offsetBy(dx: origin.x, dy: origin.y)
            return (rect, entry.layout.isTruncated)
        }
        for text in texts where text.isCut { write("gekürzt bei \(place(text.rect))") }
        for (index, text) in texts.enumerated() {
            for other in texts.dropFirst(index + 1) {
                // Zeilen dürfen sich mit ihrem leeren Rand berühren, nicht mit den Buchstaben.
                let shared = letters(text.rect).intersection(letters(other.rect))
                if !shared.isNull, shared.width > 1, shared.height > 1 { write("überdeckt bei \(place(text.rect)) und \(place(other.rect))") }
            }
        }
        write("fertig, \(texts.count) Texte")
    }
    private static func letters(_ rect: CGRect) -> CGRect { rect.isNull ? rect : rect.insetBy(dx: 0, dy: rect.height * 0.2) }
    private static func place(_ rect: CGRect) -> String {
        rect.isNull ? "unbekannt" : "x \(Int(rect.minX)) bis \(Int(rect.maxX)), y \(Int(rect.minY)) bis \(Int(rect.maxY))"
    }
    static func write(_ line: String) { FileHandle.standardError.write(Data("TEXTWACHE \(line)\n".utf8)) }

    /// Ein Text, der sicher zu lang ist, und einer, der sicher passt. Findet die Messung nicht genau den ersten, taugt sie nichts.
    private struct Probe: View {
        var body: some View {
            VStack {
                Text(verbatim: "Dieser Satz passt nicht").lineLimit(1).frame(width: 30)
                Text(verbatim: "Passt").lineLimit(1).fixedSize()
            }
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                Color.clear.onAppear { Textwache.write(layouts.map(\.layout.isTruncated) == [true, false] ? "Probe gut" : "Probe schlecht: \(layouts.map(\.layout.isTruncated))") }
            }
            .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Meldet eine Trainingsseite, die höher ist als ihr Platz: Sie rollt in normaler Schrift, oder sie ragt über die Seitenpunkte oder den Rand hinaus.
/// Der ganze Bildschirm als Grenze wie bei `staysVisible` reicht dafür nicht, der Platz endet schon über den Punkten.
struct Hoehenwache: ViewModifier {
    let room: CGFloat
    var isRolling = false
    @State private var height: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            // Beim ersten Bild ist die Höhe der Uhrzeit noch nicht gemessen. Vor `staysVisible`, damit die Zeile auch vor einem Abbruch dasteht.
            .task(id: [height, room]) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let page = Pruefansicht.training, room > 0, height > room + 0.5 || isRolling && room.isFinite else { return }
                Textwache.write("Höhe: \(page.rawValue) \(isRolling ? "rollt" : "ragt hinaus") und braucht \(Int(height.rounded(.up))) von \(Int(room)) Punkt")
            }
    }
}
#endif
