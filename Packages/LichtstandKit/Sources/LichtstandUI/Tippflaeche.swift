#if canImport(SwiftUI)
import Foundation
import SwiftUI
#if os(iOS)
import UIKit
#endif

// Tippflächen von mindestens 44 × 44 Punkt, auch in einem niedrigen Blatt.

private struct TapSizeKey: EnvironmentKey { static let defaultValue: CGFloat = 44 }
private struct InfoAlignmentKey: EnvironmentKey { static let defaultValue = Alignment.center }

public extension EnvironmentValues {
    /// Kleinste Tippfläche. iOS zeichnet ein Blatt, das nicht den ganzen Bildschirm füllt, auf rund 0,957 verkleinert:
    /// Aus 44 Punkt werden dort 42. `blattHoehe` setzt den Wert deshalb höher.
    var tapSize: CGFloat { get { self[TapSizeKey.self] } set { self[TapSizeKey.self] = newValue } }
    /// Wo das Zeichen eines `InfoButton` in seiner Tippfläche steht. Gesetzt mit `infoAtEdge()`.
    internal var infoAlignment: Alignment { get { self[InfoAlignmentKey.self] } set { self[InfoAlignmentKey.self] = newValue } }
}

private struct TapArea: ViewModifier {
    @Environment(\.tapSize) private var size
    let isWide: Bool, isSquare: Bool, maxWidth: CGFloat?, alignment: Alignment

    @ViewBuilder func body(content: Content) -> some View {
        if isSquare { content.frame(width: size, height: size, alignment: alignment).contentShape(.rect) } else {
            content.frame(minWidth: isWide ? size : nil, maxWidth: maxWidth, minHeight: size, alignment: alignment).contentShape(.rect)
        }
    }
}

#if os(iOS)
/// Nur Probe: schreibt mit, was beim Öffnen eines Blatts wann passiert.
@MainActor enum SheetTrace {
    static let mode: String = {
        let words = ProcessInfo.processInfo.arguments
        return words.firstIndex(of: "-blattfassung").flatMap { $0 + 1 < words.count ? words[$0 + 1] : nil } ?? "neu"
    }()
    static var wanted: CGFloat = 0
    static var higher: PresentationDetent { .height(wanted + 0.5) }
    private static let start = Date()
    private static let path = (ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] ?? "/tmp") + "/blattprobe.txt"
    static func note(_ text: String) {
        let line = "\(Int(Date().timeIntervalSince(start) * 1000)) \(text)\n"
        if let file = FileHandle(forWritingAtPath: path) { file.seekToEndOfFile(); file.write(Data(line.utf8)); try? file.close() }
        else { try? line.write(toFile: path, atomically: true, encoding: .utf8) }
    }
}

private struct SheetArrival: UIViewControllerRepresentable {
    let action: (Controller) -> Void
    func makeUIViewController(context: Context) -> Controller { let made = Controller(); made.action = action; return made }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.action = action }
    final class Controller: UIViewController {
        var action: (Controller) -> Void = { _ in }
        var root: UIViewController { var top: UIViewController = self; while let next = top.parent { top = next }; return top }
        var sheet: UISheetPresentationController? { root.sheetPresentationController }
        var sheetFrame: String { "\(root.view.frame) \(type(of: root))" }
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); SheetTrace.note("will erscheinen \(sheetFrame)") }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); action(self) }
    }
}
#endif

/// Nennt iOS mit den erlaubten Höhen immer auch die gewählte. Ein Blatt kennt seine Höhe erst nach dem ersten Messen, und ohne Auswahl blieb es manchmal auf der
/// halben Höhe stehen, wenn der Wechsel mitten ins Hochfahren fiel.
private struct SheetHeight: ViewModifier {
    let detents: Set<PresentationDetent>
    /// Von Hand gezogen. Gilt nur, solange es diese Höhe gibt.
    @State private var dragged: PresentationDetent?
    @State private var nudges = 0

    /// Wie bei iOS beginnt ein Blatt mit der kleinsten Höhe.
    private var smallest: PresentationDetent { detents.contains(.medium) ? .medium : detents.first { $0 != .large } ?? .large }

    func body(content: Content) -> some View {
        #if os(iOS)
        let shown = nudges > 0 ? Set(detents.map { $0 == .medium || $0 == .large ? $0 : SheetTrace.higher }) : detents
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { SheetTrace.note("aussen \($0)") }
            .background { SheetArrival { controller in
                SheetTrace.note("erschienen, Rahmen \(controller.sheetFrame)")
                if SheetTrace.mode == "nachholen" { nudges += 1 }
                if SheetTrace.mode == "uikit" { controller.sheet?.animateChanges { controller.sheet?.invalidateDetents() } }
            } }
            .onChange(of: detents, initial: true) { SheetTrace.note("Hoehen \(detents)") }
            .presentationDetents(shown, selection: Binding { shown.first { $0 != .large } ?? .large } set: { SheetTrace.note("iOS waehlt \($0)") })
        #else
        content
        #endif
    }
}

public extension View {
    /// Mindestens so hoch wie eine Tippfläche, mit `isWide` auch so breit. Gehört in den Knopf hinein, außen vergrößert es nichts.
    func tapArea(isWide: Bool = false, maxWidth: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(TapArea(isWide: isWide, isSquare: false, maxWidth: maxWidth, alignment: alignment))
    }
    /// Genau eine Tippfläche groß, für Zeichen.
    func tapSquare(alignment: Alignment = .center) -> some View { modifier(TapArea(isWide: true, isSquare: true, maxWidth: nil, alignment: alignment)) }
    /// Für ein „i“ ganz rechts in einer Zeile: Das Zeichen schließt mit dem Rand der Karte ab, die Tippfläche bleibt. `SectionHeader` macht es von selbst.
    func infoAtEdge() -> some View { environment(\.infoAlignment, .trailing) }

    /// Höhe eines Blatts, einziger Weg dorthin. In niedrigen Blättern sind die Tippflächen um so viel höher, wie iOS sie verkleinert.
    func blattHoehe(_ detents: Set<PresentationDetent>) -> some View {
        environment(\.tapSize, detents == [.large] ? 44 : 47).modifier(SheetHeight(detents: detents))
    }
}
#endif
