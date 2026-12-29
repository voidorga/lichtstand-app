import LichtstandKit
import LichtstandUI
import Foundation
import SwiftUI

/// Das Menü hinter dem Plus. Es liegt auf der Seite, aber unter der Leiste von iOS: Die Leiste bleibt vorn und bedienbar, das Glas wächst aus ihr heraus.
/// Gehört an jede Seite der Leiste, zu sehen ist es nur auf der offenen.
private struct EintragMenueEbene: ViewModifier {
    let section: AppRouter.Section
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// So weit ist das Menü gerade nach unten gezogen. Bricht iOS die Geste ab, geht es von selbst auf null zurück.
    @GestureState(resetTransaction: Transaction(animation: .smooth(duration: 0.3))) private var drag: CGFloat = 0
    /// Das Menü ist gebaut. Es bleibt es, bis es ganz in der Leiste verschwunden ist.
    @State private var isBuilt = false
    /// 0 steckt es in der Leiste, 1 steht es ganz.
    @State private var growth: CGFloat = 0
    /// Maße beim Öffnen. Beim Schließen kommt die Frageleiste zurück und schöbe es sonst nach oben.
    @State private var frame = Frame()

    private struct Frame: Equatable { var bar: CGFloat = 0, room: CGFloat = 0 }

    /// Abstand zum Rand des Bildschirms. Die Leiste liegt etwas weiter innen, das Glas fasst sie ein.
    private static let margin: CGFloat = 12
    private var isOpen: Bool { router.isEntryMenuOpen && router.section == section }
    private var motion: Animation { reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.16) }

    func body(content: Content) -> some View {
        content.background { SeiteOhneVoiceOver(isHidden: isOpen) }.overlay {
            GeometryReader { space in
                // So hoch steht die Leiste über dem Glasrand.
                let bar = max(space.safeAreaInsets.bottom - Self.margin, 0), now = Frame(bar: bar, room: space.size.height + bar - Theme.Space.l)
                Group {
                    if MS.way == "5" {
                        Unten { if isBuilt { menu(isOpen ? now : frame) } }
                    } else {
                        ZStack(alignment: .bottom) {
                            if isBuilt { menu(isOpen ? now : frame) }
                        }
                        .messen("stapel")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .messen("rahmen")
                .ignoresSafeArea()
                .messen("aussen")
                .overlay(alignment: .top) { if MS.way != nil { Messwerte(extra: "raum \(space.size) unten \(space.safeAreaInsets.bottom) oben \(space.safeAreaInsets.top) wuchs \(growth) zug \(drag) bar \(frame.bar) room \(frame.room)") } }
                .onChange(of: now, initial: true) { if isOpen { frame = now } }
                .onChange(of: isOpen, initial: true) { _, opens in
                    if opens { frame = now; if isBuilt { grow() } else { isBuilt = true } } else if isBuilt { shrink() }
                }
            }
        }
    }

    /// Bis zum Ende der Bewegung fängt es Tipps ab. Sonst träfe der zweite eines Doppeltipps die Seite dahinter.
    @ViewBuilder private func menu(_ frame: Frame) -> some View {
        Theme.page.opacity(0.55).contentShape(.rect).onTapGesture { router.closeEntryMenu() }
            .accessibilityLabel("Menü schließen").accessibilityAddTraits(.isButton).accessibilityAction { router.closeEntryMenu() }
            .accessibilityAction(.escape) { router.closeEntryMenu() }
            .opacity(growth).accessibilityHidden(!isOpen)
        EintragMenue(bar: frame.bar, room: frame.room)
            .modifier(AusDerLeiste(growth: growth, bar: frame.bar, isCalm: reduceMotion)).messen("glas")
            // Auch die Lücken zwischen den Knöpfen gehören zum Menü, ein Tipp dort schließt es nicht.
            .contentShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
            .offset(y: drag)
            // In sehr großer Schrift rollt das Menü und schließt sich selbst, siehe `EintragMenue`.
            .highPriorityGesture(swipe, isEnabled: MS.way == "3" || !typeSize.isAccessibilitySize)
            .messen("geste")
            .padding(Self.margin)
            .messen("mitrand")
            .accessibilityHidden(!isOpen)
            .onAppear { if isOpen { grow() } }
    }

    private func grow() { withAnimation(motion) { growth = 1 } }
    private func shrink() { withAnimation(motion) { growth = 0 } completion: { if !isOpen { isBuilt = false } } }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($drag) { value, drag, _ in drag = max(value.translation.height, 0) }
            .onEnded { if $0.translation.height > 60 || $0.predictedEndTranslation.height > 160 { router.closeEntryMenu() } }
    }
}

/// Nimmt die Seite hinter dem Menü für VoiceOver weg, mit ihrer Kopfleiste. Gemessen am Simulator: `accessibilityHidden` am `NavigationStack` verbirgt
/// weder Kopfleiste noch Inhalt, und an der Ansicht der Navigation selbst nimmt SwiftUI den Wert nicht an. Er wirkt nur an der Kopfleiste und an den Seiten darin.
private struct SeiteOhneVoiceOver: UIViewRepresentable {
    let isHidden: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false; view.isAccessibilityElement = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        guard let page = navigation(near: view) else { return }
        page.navigationBar.accessibilityElementsHidden = isHidden
        for shown in page.viewControllers { shown.view.accessibilityElementsHidden = isHidden }
    }

    /// Der `NavigationStack` der Seite liegt neben dieser Ansicht, das Menü und die Leiste liegen außerhalb davon.
    private func navigation(near view: UIView) -> UINavigationController? {
        var parent = view.superview
        while let current = parent {
            if let found = navigation(in: current), !view.isDescendant(of: found.view) { return found }
            parent = current.superview
        }
        return nil
    }
    private func navigation(in view: UIView) -> UINavigationController? {
        if let controller = view.next as? UINavigationController, controller.view === view { return controller }
        for child in view.subviews { if let found = navigation(in: child) { return found } }
        return nil
    }
}

extension View {
    func eintragMenue(_ section: AppRouter.Section) -> some View { modifier(EintragMenueEbene(section: section)) }
}

/// Lässt das Glas aus der Leiste nach oben wachsen und beim Schließen dorthin zurück. Mit „Bewegung reduzieren“ blendet es nur ein und aus.
/// Kein `Transition`: Dort steht die Höhe beim Verschwinden still, das Glas blendete nur aus.
private struct AusDerLeiste: ViewModifier, Animatable {
    var growth: CGFloat
    let bar: CGFloat, isCalm: Bool
    var animatableData: CGFloat {
        get { growth }
        set { growth = newValue }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 40, style: .continuous), shown = min(max(growth, 0), 1)
        Wachstum(progress: isCalm ? 1 : max(growth, 0), start: bar) { content.opacity(shown) }
            .clipShape(shape)
            .glassEffect(.regular.tint(Theme.page.opacity(0.6)), in: shape)
            // Das Glas ist früh dicht, sonst läse man die Seite durch die Knöpfe.
            .opacity(isCalm ? shown : min(shown * 4, 1))
    }
}

/// Höhe zwischen `start` und der vollen Höhe des Inhalts. Der Inhalt hängt an der Oberkante und kommt so mit ihr hinter der Leiste hervor.
private struct Wachstum: Layout {
    let progress: CGFloat, start: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let full = subviews.first?.sizeThatFits(proposal) else { return .zero }
        return CGSize(width: full.width, height: max(start + (full.height - start) * progress, 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: proposal.height))
    }
}

/// Ein runder Knopf öffnet sein Eintragsblatt, eine Kapsel trägt sofort ein. Beides schließt das Menü.
private struct EintragMenue: View {
    /// Unten liegt die Leiste darauf, so viel bleibt frei.
    let bar: CGFloat
    /// Höher darf es nicht werden.
    let room: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var circle = 58.0
    /// Tag, an dem das Menü aufging.
    @State private var opened: DayKey?
    @State private var height: CGFloat = 0
    @AccessibilityFocusState private var isFocused: Bool

    private var isLarge: Bool { typeSize.isAccessibilitySize }
    private var day: DayKey { opened ?? model.day }

    var body: some View {
        Group {
            if (isLarge || MS.way == "8") && MS.way != "1" {
                // In sehr großer Schrift wäre der Inhalt höher als ein kleiner Bildschirm. Wer am Anfang weiter nach unten zieht, schließt es.
                // Die Höhe gibt eine leere Fläche vor. Gäbe sie der `ScrollView` selbst vor, säße das Glas 24 Punkt zu hoch.
                Color.clear.frame(height: height == 0 ? room : min(height, room)).overlay {
                    ScrollView { items.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 } }
                        .scrollBounceBehavior(.always).messen("rolle")
                        .onScrollPhaseChange { old, new, context in
                            if old == .interacting, new != .interacting, context.geometry.contentOffset.y + context.geometry.contentInsets.top < -40 { router.closeEntryMenu() }
                        }
                }
            } else {
                items.fixedSize(horizontal: false, vertical: true)
            }
        }
        .messen("inhalt")
        .modifier(Wache()).messen("wache")
        .accessibilityElement(children: .contain).accessibilityLabel("Was möchtest du eintragen?")
        .accessibilityAction(.escape) { router.closeEntryMenu() }
        .onAppear { router.entryMenuAppeared(); if opened == nil { opened = model.day } }
        // Erst, wenn das Menü steht, sonst springt VoiceOver zurück zur Leiste.
        .task { try? await Task.sleep(for: .milliseconds(500)); isFocused = true }
    }

    private var items: some View {
        VStack(spacing: Theme.Space.l) {
            TagebuchTagHinweis(day: day)
            buttons
            quick
        }
        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.xl).padding(.bottom, bar + Theme.Space.m)
        .frame(maxWidth: .infinity)
    }

    private var buttons: some View {
        let items = SchnellBlatt.allCases, columns = isLarge ? 2 : 3
        return Grid(horizontalSpacing: Theme.Space.s, verticalSpacing: Theme.Space.l) {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { first in
                GridRow(alignment: .top) {
                    ForEach(items[first..<min(first + columns, items.count)]) { item in
                        if item == items.first { button(item).accessibilityFocused($isFocused) } else { button(item) }
                    }
                }
            }
        }
        .buttonStyle(.card)
    }

    private func button(_ item: SchnellBlatt) -> some View {
        Button { open(item) } label: {
            VStack(spacing: Theme.Space.s) {
                Image(systemName: item.symbol).font(.system(size: circle * 0.4, weight: .semibold)).foregroundStyle(item.color)
                    .frame(width: circle, height: circle).background(Theme.cardStrong, in: .circle)
                    .overlay { Circle().strokeBorder(Theme.line, lineWidth: 1) }
                    .accessibilityHidden(true)
                Text.ganz(item.title, isNarrow: true).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
    }

    /// Übliche Mengen, die ein Tipp sofort einträgt.
    private var quick: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            ForEach(TagebuchSchnellwahl.all) { choice in
                Button { add(choice) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: choice.item.symbol).font(.footnote.weight(.semibold)).foregroundStyle(TagebuchGetraenk.color(choice.drink)).accessibilityHidden(true)
                        Text(choice.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, Theme.Space.m).tapArea(maxWidth: .infinity).background(Theme.cardStrong, in: .capsule)
                    .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }
                }
                // Die Haptik spielt die Meldung nach dem Eintragen.
                .buttonStyle(.card(nil))
                .accessibilityLabel(choice.spoken)
            }
        }
    }

    /// Schließt das Menü schon, zählt ein weiterer Tipp nicht. Sonst trüge ein Doppeltipp zweimal ein.
    private func open(_ item: SchnellBlatt) {
        guard router.isEntryMenuOpen else { return }
        router.show(.eintrag(SchnellZiel(sheet: item, day: day)))
    }

    private func add(_ choice: TagebuchSchnellwahl) {
        guard router.isEntryMenuOpen else { return }
        let entered = day
        router.closeEntryMenu()
        Task { router.entryHint = await model.addDrink(choice.drink, choice.item.amount, on: entered) }
    }
}

/// Nur Wegwerf-Branch: misst jede Schicht des Menüs.
@MainActor @Observable final class MS {
    static let shared = MS()
    static let way: String? = ProcessInfo.processInfo.arguments.first { $0.hasPrefix("-versatz") }.map { String($0.dropFirst(8)) }
    var frames: [String: String] = [:]
}
private struct Wache: ViewModifier {
    func body(content: Content) -> some View { if MS.way == "2" { content } else { content.umbruchwache() } }
}
private struct Messwerte: View {
    let extra: String
    var body: some View {
        Color.clear.frame(width: 60, height: 20).allowsHitTesting(false).accessibilityElement().accessibilityIdentifier("messung")
            .accessibilityLabel(extra + " | " + MS.shared.frames.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: " | "))
    }
}
private struct Unten: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: ProposedViewSize(bounds.size)) }
    }
}
private extension View {
    @ViewBuilder func messen(_ name: String) -> some View {
        if MS.way == nil { self } else {
            onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { MS.shared.frames[name] = "\(Int($0.minY.rounded()))-\(Int($0.maxY.rounded())) h\(Int($0.height.rounded()))" }
        }
    }
}
