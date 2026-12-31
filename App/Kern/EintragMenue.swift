import LichtstandKit
import LichtstandUI
import SwiftUI

/// Das Menü hinter dem Plus. Es liegt auf der Seite, aber unter der Leiste von iOS: Die Leiste bleibt vorn und bedienbar, das Glas wächst aus ihr heraus.
/// Gehört an jede Seite der Leiste, zu sehen ist es nur auf der offenen.
private struct EintragMenueEbene: ViewModifier {
    let section: AppRouter.Section
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Das Menü ist gebaut. Es bleibt es, bis es ganz in der Leiste verschwunden ist.
    @State private var isBuilt = false
    /// 0 steckt es in der Leiste, 1 steht es ganz. Der einzige Zustand für die Bewegung: Finger, X, Tipp daneben, Bereich und Eintrag ändern nur ihn.
    /// Ein eigener Versatz für den Finger liefe beim Loslassen zurück und zöge das Menü noch einmal hoch.
    @State private var growth: CGFloat = 0
    /// So weit ist es gerade zu sehen. `growth` nennt während einer Bewegung schon deren Ziel, dorthin spränge ein Menü, das man mittendrin greift.
    @State private var visible = Sichtbar()
    /// Wo der Finger das Menü gefasst hat.
    @State private var grip: Grip?
    /// Wird auch dann falsch, wenn iOS die Geste abbricht. `onEnded` kommt dann nicht.
    @GestureState private var isPulling = false
    /// So schnell ließ der Finger los, in ganzen Höhen je Sekunde.
    @State private var speed: CGFloat = 0
    /// Höhe des ganzen Menüs.
    @State private var height: CGFloat = 0
    /// Zählt die Bewegungen. Das Ende einer überholten räumt nichts weg.
    @State private var turn = 0
    /// Maße beim Öffnen. Beim Schließen kommt die Frageleiste zurück und schöbe es sonst nach oben.
    @State private var frame = Frame()

    private struct Frame: Equatable { var bar: CGFloat = 0, room: CGFloat = 0 }
    final class Sichtbar { var growth: CGFloat = 0 }
    private struct Grip { let growth: CGFloat, finger: CGFloat }

    /// Abstand zum Rand des Bildschirms. Die Leiste liegt etwas weiter innen, das Glas fasst sie ein.
    private static let margin: CGFloat = 12
    private var isOpen: Bool { router.isEntryMenuOpen && router.section == section }
    /// So weit läuft die Oberkante zwischen offen und zu.
    private var way: CGFloat { max(height - frame.bar, 1) }

    func body(content: Content) -> some View {
        content.background { SeiteOhneVoiceOver(isHidden: isOpen) }.background { PlusOhneWechsel(pause: { router.plusPause }) { Haptic.tap.play(); router.toggleEntryMenu() } }.overlay {
            GeometryReader { space in
                // So hoch steht die Leiste über dem Glasrand.
                let bar = max(space.safeAreaInsets.bottom - Self.margin, 0), now = Frame(bar: bar, room: space.size.height + bar - Theme.Space.l)
                // Die leere Fläche füllt den Bildschirm, das Menü liegt nur darauf. In sehr großer Schrift ist es höher als der Platz zwischen den sicheren
                // Rändern. Bestimmte es die Größe selbst mit, schöbe `ignoresSafeArea` es um den Unterschied nach oben.
                Color.clear.allowsHitTesting(false)
                    .overlay(alignment: .bottom) { ZStack(alignment: .bottom) { if isBuilt { menu(isOpen ? now : frame) } } }
                    .ignoresSafeArea()
                    .onChange(of: now, initial: true) { if isOpen { frame = now } }
                    .onChange(of: isOpen, initial: true) { _, opens in
                        if opens { frame = now; if isBuilt { grow() } else { isBuilt = true } } else if isBuilt { shrink() }
                    }
            }
        }
    }

    /// Bis zum Ende der Bewegung fängt es Tipps ab. Sonst träfe der zweite eines Doppeltipps die Seite dahinter.
    @ViewBuilder private func menu(_ frame: Frame) -> some View {
        Theme.page.opacity(0.55).contentShape(.rect).onTapGesture { Haptic.tap.play(); router.closeEntryMenu() }
            .accessibilityLabel("Menü schließen").accessibilityAddTraits(.isButton).accessibilityAction { router.closeEntryMenu() }
            .accessibilityAction(.escape) { router.closeEntryMenu() }
            .opacity(growth).accessibilityHidden(!isOpen)
        EintragMenue(bar: frame.bar, room: frame.room, isHeld: grip != nil)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 }
            .modifier(AusDerLeiste(growth: growth, bar: frame.bar, isCalm: reduceMotion, visible: visible))
            // Auch die Lücken zwischen den Knöpfen gehören zum Menü, ein Tipp dort schließt es nicht.
            .contentShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
            // In sehr großer Schrift rollt das Menü und schließt sich selbst, siehe `EintragMenue`.
            .highPriorityGesture(swipe, isEnabled: !typeSize.isAccessibilitySize)
            .padding(Self.margin)
            .accessibilityHidden(!isOpen)
            .onAppear { if isOpen { grow() } }
            .onChange(of: isPulling) { if !isPulling, grip != nil { grip = nil; if isOpen { grow() } } }
    }

    private func grow() {
        // Nach dem Ziehen ohne Schwung über das Ziel, sonst federte es unter dem Finger nach.
        let motion: Animation = reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: growth > 0 ? 0 : 0.16)
        turn += 1; speed = 0
        #if DEBUG
        MenueWeg.shared.note("auf")
        #endif
        withAnimation(motion) { growth = 1 }
    }

    private func shrink() {
        // Nach dem Loslassen läuft es mit der Geschwindigkeit des Fingers weiter.
        let push = growth > 0.02 ? min(max(speed / growth, 0), 40) : 0
        let motion: Animation = reduceMotion ? .easeOut(duration: 0.2) : push > 0 ? .interpolatingSpring(duration: 0.42, bounce: 0, initialVelocity: push) : .spring(duration: 0.42, bounce: 0)
        let ending = turn + 1
        turn = ending; speed = 0; grip = nil
        #if DEBUG
        MenueWeg.shared.note("zu")
        #endif
        withAnimation(motion) { growth = 0 } completion: { if turn == ending, !isOpen { isBuilt = false } }
    }

    /// Gemessen am Bildschirm: Das Menü selbst wird unter dem Finger kleiner.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($isPulling) { _, isPulling, _ in isPulling = true }
            .onChanged { value in
                guard isOpen else { return }
                let held = grip ?? Grip(growth: min(max(visible.growth, 0), 1), finger: value.translation.height)
                grip = held
                growth = min(max(held.growth - (value.translation.height - held.finger) / way, 0), 1)
            }
            .onEnded { value in
                guard isOpen, grip != nil else { return }
                grip = nil
                if value.translation.height > 60 || value.predictedEndTranslation.height > 160 {
                    speed = value.velocity.height / way
                    router.closeEntryMenu()
                } else {
                    grow()
                }
            }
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
    let bar: CGFloat, isCalm: Bool, visible: EintragMenueEbene.Sichtbar
    var animatableData: CGFloat {
        get { growth }
        set { growth = newValue }
    }

    func body(content: Content) -> some View {
        // SwiftUI ruft das bei jedem Bild der Bewegung mit der Lage dazwischen auf.
        let _ = visible.growth = growth
        let shape = RoundedRectangle(cornerRadius: 40, style: .continuous), shown = min(max(growth, 0), 1)
        Wachstum(progress: isCalm ? 1 : max(growth, 0), start: bar) { content.opacity(shown) }
            .clipShape(shape)
            .glassSurface(.regular.tint(Theme.page.opacity(0.6)), in: shape, solid: Theme.raised)
            .menueMarke()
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
    /// Der Finger zieht gerade. Begann er auf einem Knopf, zählt das Loslassen nicht als Tipp.
    let isHeld: Bool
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
            if isLarge {
                // In sehr großer Schrift wäre der Inhalt höher als ein kleiner Bildschirm. Wer am Anfang weiter nach unten zieht, schließt es.
                ScrollView { items.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 } }
                    .scrollBounceBehavior(.always)
                    .onScrollPhaseChange { old, new, context in
                        if old == .interacting, new != .interacting, context.geometry.contentOffset.y + context.geometry.contentInsets.top < -40 { router.closeEntryMenu() }
                    }
                    .frame(height: height == 0 ? room : min(height, room))
            } else {
                items.fixedSize(horizontal: false, vertical: true)
            }
        }
        .umbruchwache()
        .accessibilityElement(children: .contain).accessibilityLabel("Was möchtest du eintragen?")
        .accessibilityAction(.escape) { router.closeEntryMenu() }
        .onAppear { router.entryMenuAppeared(); if opened == nil { opened = model.day } }
        // Erst, wenn das Menü steht, sonst springt VoiceOver zurück zur Leiste.
        .task { try? await Task.sleep(for: .milliseconds(500)); isFocused = true }
    }

    private var items: some View {
        VStack(spacing: Theme.Space.l) {
            TagebuchTagHinweis(day: day)
            // Vorher ist nicht bekannt, welche Einheit schon erledigt ist.
            if !model.awaitsFirstValues { training }
            buttons
            if !choices.isEmpty { quick }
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
        // Haptik: der Stil von `buttons`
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

    /// Krafttraining sofort beginnen: die offene Einheit des Tages und ein leeres. Läuft schon eins, steht nur dieses da.
    private var training: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.s)), flow = TrainingAblauf.shared
        return layout {
            if let running = flow.bar?.session {
                capsule(running.title, symbol: "timer", spoken: "\(running.title) läuft, öffnen") { flow.open() }
            } else {
                if let plan = model.activePlan, let unit = openUnit {
                    capsule(unit.title, symbol: "play.fill", spoken: "\(unit.title) starten") { flow.start(unit, plan: plan, day: day, model: model) }
                }
                capsule("Leer starten", symbol: "plus", spoken: "Krafttraining leer starten") { flow.startFree(model) }
            }
        }
    }

    /// Die erste Krafteinheit des Tages, die noch offen ist.
    private var openUnit: PlannedWorkout? {
        let done = model.completedUnits(on: day)
        return model.plannedUnits(on: day).first { $0.kind.isStrength && $0.isSkipped != true && !done.contains($0.id) }
    }

    private func capsule(_ title: String, symbol: String, spoken: String, action: @escaping () -> Void) -> some View {
        Button {
            guard router.isEntryMenuOpen, !isHeld else { return }
            router.closeEntryMenu()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Fitness.curve).accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, Theme.Space.m).tapArea(maxWidth: .infinity).background(Theme.cardStrong, in: .capsule)
            .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }
        }
        .buttonStyle(.card)
        .accessibilityLabel(spoken)
    }

    private var choices: [TagebuchSchnellwahl] { TagebuchSchnellwahl.all(model.data.standardDrinks) }

    /// Eigene Getränke, die ein Tipp sofort einträgt.
    private var quick: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            ForEach(choices) { choice in
                Button { add(choice) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: choice.item.symbol).font(.footnote.weight(.semibold)).foregroundStyle(TagebuchGetraenk.color(choice.drink)).accessibilityHidden(true)
                        ViewThatFits(in: .horizontal) {
                            Text(choice.title).lineLimit(1).font(.subheadline.weight(.semibold))
                            Text(choice.title).lineLimit(1).font(.caption.weight(.semibold))
                            Text(choice.amount).lineLimit(1).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(Theme.text)
                    }
                    .padding(.horizontal, Theme.Space.m).tapArea(maxWidth: .infinity).background(Theme.cardStrong, in: .capsule)
                    .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }
                }
                .buttonStyle(.card)
                .accessibilityLabel(choice.spoken)
            }
        }
    }

    /// Schließt das Menü schon, zählt ein weiterer Tipp nicht. Sonst trüge ein Doppeltipp zweimal ein.
    private func open(_ item: SchnellBlatt) {
        guard router.isEntryMenuOpen, !isHeld else { return }
        router.show(.eintrag(SchnellZiel(sheet: item, day: day)))
    }

    private func add(_ choice: TagebuchSchnellwahl) {
        guard router.isEntryMenuOpen, !isHeld else { return }
        let entered = day
        router.closeEntryMenu()
        Task { router.entryHint = await model.addDrink(choice.drink, choice.item.amount, on: entered) }
    }
}
