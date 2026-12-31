#if canImport(SwiftUI) && os(iOS)
import SwiftUI

/// Kleines Blatt von unten, überall gleich: gläsern, so hoch wie sein Inhalt, oben „Schließen“ und Titel, darunter Inhalt und Handlungen.
/// Kein `pageBackground` hineinsetzen, das deckte das Glas zu. In sehr großer Schrift nimmt es die ganze Höhe und rollt.
/// `pinsActions`: Die Handlungen stehen fest unter dem Inhalt, statt mitzurollen. Für Blätter, deren Ausweg immer zu sehen sein muss.
/// `info`: Erklärung hinter einem „i“ oben rechts. Dort steht entweder das „i“ oder `link`, nie beides.
/// `discards`: Das X verwirft Eingetragenes, weil erst eine Handlung speichert. VoiceOver liest dann „Abbrechen“ statt „Schließen“.
/// `subtitle`: ruhige Zeile unter dem Titel, etwa die Übung. `look`: im Bereich Fitness `.fitness`, dort sind X und Flächen größer und grauer.
public struct CompactSheet<Content: View, Actions: View>: View {
    private let title: String, subtitle: String?, info: [String], look: SheetLook, pinsActions: Bool, discards: Bool, isLocked: Bool, link: SheetLink?, content: Content, actions: Actions, discard: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var headHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    /// Nur fest stehende Handlungen, sonst zählen sie zum Inhalt.
    @State private var actionHeight: CGFloat = 0

    /// `isLocked`: Das X wartet, etwa während des Sicherns. „Abbrechen“ verspräche sonst etwas, das nicht mehr geht.
    public init(_ title: String, subtitle: String? = nil, info: [String] = [], look: SheetLook = .standard, pinsActions: Bool = false, discards: Bool = false, isLocked: Bool = false, link: SheetLink? = nil,
                @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions = { EmptyView() }, discard: (() -> Void)? = nil) {
        self.title = title; self.subtitle = subtitle; self.info = info; self.look = look; self.pinsActions = pinsActions; self.discards = discards; self.isLocked = isLocked; self.link = link; self.content = content(); self.actions = actions(); self.discard = discard
    }

    private var isFull: Bool { typeSize.isAccessibilitySize }
    private var detents: Set<PresentationDetent> { isFull ? [.large] : contentHeight > 0 && headHeight > 0 ? [.height(headHeight + contentHeight + actionHeight)] : [.medium] }

    public var body: some View {
        VStack(spacing: 0) {
            SheetHead(title, subtitle: subtitle, info: info, look: look, discards: discards, isLocked: isLocked, link: link, discard: discard).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            ScrollView {
                VStack(spacing: look == .fitness ? 14 : Theme.Space.xl) {
                    content
                    if !pinsActions { actionRows }
                }
                .frame(maxWidth: .infinity).padding(.horizontal, side).padding(.top, Theme.Space.s).padding(.bottom, look == .fitness ? 22 : Theme.Space.l)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
            // Neben dem Rollbereich statt darüber: So liegt nie Text unter den Knöpfen.
            if pinsActions {
                actionRows.padding(.horizontal, side).padding(.bottom, look == .fitness ? 22 : Theme.Space.l)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionHeight = $0 }
            }
        }
        .umbruchwache()
        .sheetGlass(isFull: isFull, look: look)
        .blattHoehe(detents)
    }
    private var side: CGFloat { look == .fitness ? 18 : Theme.Space.l }

    private var actionRows: some View {
        Group(subviews: actions) { parts in
            if !parts.isEmpty { VStack(spacing: look == .fitness ? 9 : Theme.Space.xs) { ForEach(parts) { $0 } } }
        }
    }
}

/// Aussehen eines kleinen Blatts. `fitness` nur im Bereich Fitness, Maße aus dem freigegebenen Entwurf.
public enum SheetLook: Sendable { case standard, fitness }

/// Kurzer Textlink oben rechts im Kopf eines kleinen Blatts, etwa „Leeren“. Als `overlay` am Blatt läge er außerhalb von `blattHoehe` und bliebe unter 44 Punkt.
public struct SheetLink {
    let title: String, action: @MainActor () -> Void
    public init(_ title: String, action: @escaping @MainActor () -> Void) { self.title = title; self.action = action }
}

/// Kopf eines kleinen Blatts. Der Titel steht mittig zwischen zwei gleich breiten Seiten und rollt nicht mit.
public struct SheetHead: View {
    private let title: String, subtitle: String?, info: [String], look: SheetLook, discards: Bool, isLocked: Bool, link: SheetLink?, discard: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    public init(_ title: String, subtitle: String? = nil, info: [String] = [], look: SheetLook = .standard, discards: Bool = false, isLocked: Bool = false, link: SheetLink? = nil, discard: (() -> Void)? = nil) {
        self.title = title; self.subtitle = subtitle; self.info = info; self.look = look; self.discards = discards; self.isLocked = isLocked; self.link = link; self.discard = discard
    }

    public var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            Button { discard?(); dismiss() } label: { cross.tapSquare() }.buttonStyle(TapButtonStyle(dims: false)).accessibilityLabel(discards ? "Abbrechen" : "Schließen").disabled(isLocked)
            VStack(spacing: 0) {
                Text.ganz(title).font(.headline).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("blatt-titel")     // so erkennen die Bedientests ein offenes Blatt ohne Kopfleiste
                if let subtitle { Text.ganz(subtitle).font(.footnote).foregroundStyle(Theme.Fitness.soft) }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            if !info.isEmpty {
                InfoButton(title, paragraphs: info)
            } else {
                Color.clear.frame(height: 1).tapSquare().accessibilityHidden(true)
                    .overlay(alignment: .trailing) {
                        if let link {
                            Button(ganz: link.title, action: link.action).buttonStyle(TextButtonStyle()).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.Fitness.link).fixedSize()
                        }
                    }
            }
        }
        .padding(.horizontal, look == .fitness ? 17 : Theme.Space.m).padding(.top, look == .fitness ? 15 : Theme.Space.m).padding(.bottom, Theme.Space.xs)
    }

    @ViewBuilder private var cross: some View {
        let sign = Image(systemName: "xmark").foregroundStyle(Theme.text)
        if look == .fitness {
            sign.font(.system(size: 17, weight: .medium)).frame(width: 45, height: 45).background(Theme.Fitness.glass, in: .circle)
                .overlay { Circle().strokeBorder(Theme.Fitness.rim, lineWidth: 1) }
        } else {
            sign.font(.system(size: 15, weight: .semibold)).frame(width: 34, height: 34).background(Theme.cardStrong, in: .circle)
        }
    }
}

/// Eine ganze Seite, die von unten hochfährt und beim Schließen oder Herunterwischen wieder verschwindet. Gehört in `.sheet` oder als Fall in `AppRouter.Sheet`.
/// Bringt Navigation und „Schließen“ mit, die Seite selbst behält Titel, Grund und Knöpfe. Verweise darin schieben wie gewohnt nach links.
/// `close`: Was das X stattdessen tut, etwa erst nachfragen. Herunterwischen sperrt die Seite dann selbst.
public struct RisingPage<Content: View>: View {
    private let content: Content, close: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    public init(close: (() -> Void)? = nil, @ViewBuilder _ content: () -> Content) { self.close = close; self.content = content() }
    public var body: some View {
        NavigationStack {
            content.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { Haptic.tap.play(); if let close { close() } else { dismiss() } } } }
        }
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
    /// Grund eines Blatts: ein Hauch Graphit über dem Glas, das iOS einem niedrigen Blatt von selbst gibt. Ohne Glas und in voller Höhe deckend.
    func sheetGlass(isFull: Bool = false, look: SheetLook = .standard) -> some View { modifier(SheetGlass(isFull: isFull, look: look)) }
}

private struct SheetGlass: ViewModifier {
    let isFull: Bool, look: SheetLook
    @ActiveGlass private var glass
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { (look == .fitness ? Theme.Fitness.sheet : Theme.page.opacity(isFull || !glass.isOn ? 1 : 0.6)).ignoresSafeArea() }
    }
}
#endif
