#if canImport(SwiftUI) && os(iOS)
import Foundation
import SwiftUI

/// Kleines Blatt von unten, überall gleich: gläsern, so hoch wie sein Inhalt, oben „Schließen“ und Titel, darunter Inhalt und Handlungen.
/// Kein `pageBackground` hineinsetzen, das deckte das Glas zu. In sehr großer Schrift nimmt es die ganze Höhe und rollt.
/// `pinsActions`: Die Handlungen stehen fest unter dem Inhalt, statt mitzurollen. Für Blätter, deren Ausweg immer zu sehen sein muss.
/// `discards`: Das X verwirft Eingetragenes, weil erst eine Handlung speichert. VoiceOver liest dann „Abbrechen“ statt „Schließen“.
private enum SheetProbe {
    nonisolated(unsafe) static var opened = 0
    static func next() -> Int { defer { opened += 1 }; return opened % 20 * 40 }
}

public struct CompactSheet<Content: View, Actions: View>: View {
    private let title: String, pinsActions: Bool, discards: Bool, content: Content, actions: Actions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var headHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    /// Nur fest stehende Handlungen, sonst zählen sie zum Inhalt.
    @State private var actionHeight: CGFloat = 0

    public init(_ title: String, pinsActions: Bool = false, discards: Bool = false, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.title = title; self.pinsActions = pinsActions; self.discards = discards; self.content = content(); self.actions = actions()
    }

    private var isFull: Bool { typeSize.isAccessibilitySize }
    private var detents: Set<PresentationDetent> { isFull ? [.large] : contentHeight > 0 && headHeight > 0 ? [.height(headHeight + contentHeight + actionHeight)] : [.medium] }

    public var body: some View {
        VStack(spacing: 0) {
            head.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            ScrollView {
                VStack(spacing: Theme.Space.xl) {
                    content
                    if !pinsActions { actionRows }
                }
                .frame(maxWidth: .infinity).padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.l)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    // Nur Probe: Die Höhe kommt bei jedem Öffnen 40 ms später an, von 0 bis 760 ms.
                    guard ProcessInfo.processInfo.arguments.contains("-spaete-hoehe") else { contentHeight = height; return }
                    let wait = SheetProbe.next()
                    Task { @MainActor in try? await Task.sleep(for: .milliseconds(wait)); contentHeight = height }
                }
            }
            .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
            // Neben dem Rollbereich statt darüber: So liegt nie Text unter den Knöpfen.
            if pinsActions {
                actionRows.padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.l)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionHeight = $0 }
            }
        }
        .umbruchwache()
        .sheetGlass(isFull: isFull)
        .blattHoehe(detents)
    }

    private var actionRows: some View {
        Group(subviews: actions) { parts in
            if !parts.isEmpty { VStack(spacing: Theme.Space.xs) { ForEach(parts) { $0 } } }
        }
    }

    /// Der Titel steht mittig zwischen zwei gleich breiten Seiten und rollt nicht mit.
    private var head: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                    .frame(width: 34, height: 34).background(Theme.cardStrong, in: .circle).tapSquare()
            }
            .buttonStyle(.tap).accessibilityLabel(discards ? "Abbrechen" : "Schließen")
            Text.ganz(title).font(.headline).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
            Color.clear.frame(height: 1).tapSquare().accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xs)
    }
}

/// Eine ganze Seite, die von unten hochfährt und beim Schließen oder Herunterwischen wieder verschwindet. Gehört in `.sheet` oder als Fall in `AppRouter.Sheet`.
/// Bringt Navigation und „Schließen“ mit, die Seite selbst behält Titel, Grund und Knöpfe. Verweise darin schieben wie gewohnt nach links.
public struct RisingPage<Content: View>: View {
    private let content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var closings = 0
    public init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    public var body: some View {
        NavigationStack {
            content.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { closings += 1; dismiss() } } }
        }
        .haptic(.tap, trigger: closings)
        .blattHoehe([.large])
    }
}

/// Kleines „i“ mit der Erklärung in einem Blatt. Ersetzt erklärende Sätze unter Karten und Werten.
public struct InfoButton: View {
    private let title: String, paragraphs: [String], isInBar: Bool
    @State private var isShown = false
    @Environment(\.infoAlignment) private var alignment
    /// `title`: worum es geht, steht auch über der Erklärung. `isInBar`: in einer Kopfleiste, dort ist es ein runder Knopf wie alle anderen.
    public init(_ title: String, _ paragraphs: String..., isInBar: Bool = false) { self.init(title, paragraphs: paragraphs, isInBar: isInBar) }
    public init(_ title: String, paragraphs: [String], isInBar: Bool = false) { self.title = title; self.paragraphs = paragraphs; self.isInBar = isInBar }
    public var body: some View {
        button.accessibilityLabel("Erklärung zu \(title)")
            .sheet(isPresented: $isShown) {
                CompactSheet(title) {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        ForEach(paragraphs, id: \.self) { (text: String) in
                            Text.ganz(text).font(.body).lineSpacing(4).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Theme.Space.s)
                }
            }
    }

    @ViewBuilder private var button: some View {
        if isInBar {
            // Gebaut wie das X gegenüber: iOS zeichnet den runden Glasknopf selbst. Eine eigene Tippfläche darin zöge ihn zum Oval.
            Button { Haptic.tap.play(); isShown = true } label: { Image(systemName: "info") }
        } else {
            Button { isShown = true } label: { Image(systemName: "info.circle").font(.body).foregroundStyle(Theme.textSoft).tapSquare(alignment: alignment) }.buttonStyle(.tap)
        }
    }
}

public extension View {
    /// Grund eines Blatts: ein Hauch Graphit über dem Glas, das iOS einem niedrigen Blatt von selbst gibt. Mit „Transparenz reduzieren“ und in voller Höhe deckend.
    func sheetGlass(isFull: Bool = false) -> some View { modifier(SheetGlass(isFull: isFull)) }
}

private struct SheetGlass: ViewModifier {
    let isFull: Bool
    @Environment(\.accessibilityReduceTransparency) private var isOpaque
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { Theme.page.opacity(isFull || isOpaque ? 1 : 0.6).ignoresSafeArea() }
    }
}
#endif
