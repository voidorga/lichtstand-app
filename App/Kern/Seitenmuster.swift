import LichtstandUI
import SwiftUI
import UIKit

/// Motiv, das unter dem Bild einer Seite leise bis ans Ende weiterläuft. Jedes Stück ist aus seiner Nummer gewürfelt: keine Kachel, keine Wiederholung, und beim Zurückrollen steht alles wieder da.
enum PagePattern: Hashable, Sendable {
    /// Beginnt bei `from` Punkten unter dem Seitenanfang und wird über das erste Stück allmählich voll.
    case stars(from: CGFloat)
    case dunes, hills, peaks, bands

    /// Wo das erste Stück beginnt. Es liegt noch hinter dem auslaufenden Bild, so gibt es keinen Rand.
    private var start: CGFloat { if case .stars(let from) = self { from } else { 390 } }

    /// Abstand von Stück zu Stück und Höhe eines Stücks. Ist es höher als der Abstand, laufen die Stücke ineinander.
    var step: CGFloat { switch self { case .stars: 200; case .dunes: 100; case .hills: 105; case .peaks: 140; case .bands: 125 } }
    var height: CGFloat { switch self { case .stars: 200; case .dunes, .hills: 260; case .peaks: 300; case .bands: 310 } }

    /// Abstand der Stücke vom Seitenanfang.
    func top(of piece: Int) -> CGFloat {
        let even = start + CGFloat(piece) * step
        if case .stars = self { return even }
        var dice = Dice(piece, salt: 9)
        return even + dice.roll(-0.22, 0.22) * step
    }

    /// Die Deckkraft eines ganzen Stücks. Die ersten sind blasser, solange das Bild noch ausläuft.
    func strength(of piece: Int) -> Double {
        if case .stars = self { return 1 }
        var dice = Dice(piece, salt: 9); _ = dice.roll(0, 1)
        return dice.roll(0.7, 1) * min(1, 0.45 + Double(piece) * 0.3)
    }

    /// Welche Stücke auf einem Ausschnitt der Seite liegen, mit je einem Stück Vorrat.
    func pieces(from top: CGFloat, height visible: CGFloat) -> ClosedRange<Int> {
        let first = max(0, Int(((top - start - height) / step).rounded(.down)) - 1)
        return first...max(first, Int(((top + visible - start) / step).rounded(.up)) + 1)
    }

    func draw(_ piece: Int, with brush: PatternBrush) {
        let size = CGSize(width: brush.width, height: height)
        switch self {
        case .stars: Self.drawStars(piece, with: brush, size: size)
        case .dunes: Self.drawDunes(piece, with: brush, size: size)
        case .hills: Self.drawHills(piece, with: brush, size: size)
        case .peaks: Self.drawPeaks(piece, with: brush, size: size)
        case .bands: Self.drawBands(piece, with: brush, size: size)
        }
    }

    /// Kleine, matte Sterne. Menge, Größe und Helligkeit stehen nur hier.
    private static func drawStars(_ piece: Int, with brush: PatternBrush, size: CGSize) {
        var dice = Dice(piece, salt: 5)
        for _ in 0..<Int(dice.roll(34, 58)) {
            let x = dice.roll(0, size.width), y = dice.roll(1.5, size.height - 1.5), light = pow(dice.roll(0, 1), 4), radius = 0.5 + 0.8 * light
            let fade: Double = piece == 0 ? y / Double(size.height) : 1
            brush.dot(at: CGPoint(x: x, y: y), radius: radius, light: (0.18 + 0.37 * light) * fade)
        }
    }

    /// Weiche Kämme mit einer Schattenseite, deren Grenze schräg den Hang hinabläuft.
    private static func drawDunes(_ piece: Int, with brush: PatternBrush, size: CGSize) {
        var dice = Dice(piece, salt: 1); let width = Double(size.width)
        let first = dice.roll(0, 2 * .pi), second = dice.roll(0, 2 * .pi), swing = dice.roll(0.9, 1.3), lift = dice.roll(26, 40)
        func crest(_ x: Double) -> Double {
            let u: Double = x / 390 * .pi * swing
            return 74 + lift * sin(u + first) + 11 * sin(u * 2.3 + second)
        }
        fill(under: crest, every: 4, with: brush, size: size, shade: Shade(color: brush.tint, from: 0.25, dark: 0.26, start: 34, end: 250, blur: 0.8))
        let ridge = dice.roll(0.2, 0.8) * width, isRight = dice.roll(0, 1) >= 0.5, side: Double = isRight ? -1 : 1, edge = isRight ? width + 8 : -8
        var shadow = [CGPoint(x: edge, y: Double(size.height) - 20)]
        for t in stride(from: 1.0, through: 0, by: -0.05) { shadow.append(CGPoint(x: ridge + side * (34 * sin(t * 3.1) + 70 * t), y: crest(ridge) + t * 200)) }
        for x in stride(from: ridge, through: edge, by: isRight ? 4 : -4) { shadow.append(CGPoint(x: x, y: crest(x))) }
        shadow.append(CGPoint(x: edge, y: crest(edge)))
        fill(shadow, with: brush, shade: Shade(color: brush.page, from: 0.2, start: 30, end: 230, blur: 2))
    }

    /// Bewaldete Hänge, die mal von links und mal von rechts ins Tal fallen.
    private static func drawHills(_ piece: Int, with brush: PatternBrush, size: CGSize) {
        var dice = Dice(piece, salt: 2); let width = Double(size.width)
        let isLeft = piece.isMultiple(of: 2) == (dice.roll(0, 1) < 0.8), waves = [dice.roll(0, 2 * .pi), dice.roll(0, 2 * .pi), dice.roll(0, 2 * .pi)]
        let reach = dice.roll(0.55, 0.85), lift = dice.roll(70, 100), wide = width / 390
        func crest(_ x: Double) -> Double {
            let u: Double = x / 390, away: Double = (isLeft ? u : wide - u) / reach
            var y: Double = 130 - lift * exp(-away * away)
            y += 9 * sin(u * 8 + waves[0])
            y += 4 * sin(u * 21 + waves[1])
            y += 1.6 * sin(u * 57 + waves[2])
            return y
        }
        fill(under: crest, every: 3, with: brush, size: size, shade: Shade(color: brush.tint, from: 0.3, dark: 0.3, start: 34, end: 250, blur: 0.9))
    }

    /// Ein Bergkamm mit zwei oder drei Gipfeln, die beiden großen mit einer hellen Schneeflanke.
    private static func drawPeaks(_ piece: Int, with brush: PatternBrush, size: CGSize) {
        struct Summit { let x, y, left, right: Double }
        var dice = Dice(piece, salt: 3); let width = Double(size.width)
        let start = dice.roll(-0.1, 0.35)
        var summits = [Summit(x: start * width, y: dice.roll(30, 80), left: dice.roll(0.55, 0.8), right: dice.roll(0.6, 0.95))]
        summits.append(Summit(x: (start + dice.roll(0.5, 0.75)) * width, y: dice.roll(20, 90), left: dice.roll(0.6, 0.95), right: dice.roll(0.55, 0.8)))
        let main = summits
        if dice.roll(0, 1) < 0.6 { summits.append(Summit(x: (start + dice.roll(0.25, 0.4)) * width, y: dice.roll(95, 125), left: dice.roll(0.6, 0.8), right: dice.roll(0.6, 0.8))) }
        let all = summits, coarse = (0..<60).map { _ in dice.roll(-1, 1) }, fine = (0..<160).map { _ in dice.roll(-1, 1) }
        func noise(_ values: [Double], _ place: Double) -> Double {
            let spot = min(max(place, 0), Double(values.count - 2)), i = Int(spot), part = spot - Double(i)
            return values[i] * (1 - part) + values[i + 1] * part
        }
        func slope(_ x: Double) -> Double { all.map { $0.y + ($0.x - x) * (x < $0.x ? $0.left : -$0.right) }.min() ?? 0 }
        func crest(_ x: Double) -> Double {
            let nearest: Double = all.map { abs(x - $0.x) }.min() ?? 0, calm: Double = min(1, nearest / 14)
            let rough: Double = noise(coarse, (x + 20) / 21) * 8 + noise(fine, (x + 20) / 8) * 2.6
            let floor: Double = 215 + noise(coarse, (x + 20) / 34) * 8
            return min(slope(x), floor) + rough * calm
        }
        fill(under: crest, every: 2, with: brush, size: size, shade: Shade(color: brush.tint, from: 0.15, dark: 0.34, start: 24, end: 290, blur: 0.8))
        for summit in main where summit.y <= slope(summit.x) + 1 {
            let reach = dice.roll(46, 80), foot = crest(summit.x + reach)
            var snow = (0...14).map { step in let x = summit.x + reach * Double(step) / 14; return CGPoint(x: x, y: crest(x)) }
            snow.append(CGPoint(x: summit.x + reach * 0.66 + dice.roll(-5, 5), y: foot + dice.roll(10, 34)))
            snow.append(CGPoint(x: summit.x + reach * 0.44 + dice.roll(-5, 5), y: summit.y + (foot - summit.y) * 0.86))
            snow.append(CGPoint(x: summit.x + reach * 0.30 + dice.roll(-5, 5), y: foot + dice.roll(4, 26)))
            snow.append(CGPoint(x: summit.x + reach * 0.10 + dice.roll(-3, 5), y: summit.y + (foot - summit.y) * 0.55))
            fill(snow, with: brush, shade: Shade(color: brush.text, from: 0.1, start: 20, end: 185, blur: 1.2))
        }
    }

    /// Weiche Lichtbänder wie im `Schleier` darüber.
    private static func drawBands(_ piece: Int, with brush: PatternBrush, size: CGSize) {
        var dice = Dice(piece, salt: 4)
        let first = dice.roll(0, 2 * .pi), second = dice.roll(0, 2 * .pi), swing = dice.roll(1, 1.5), tilt = dice.roll(-50, 50)
        func crest(_ x: Double) -> Double {
            let u: Double = x / 390, wave: Double = 42 * sin(u * .pi * swing + first), ripple: Double = 14 * sin(u * .pi * 2.9 + second)
            return 100 + wave + ripple + tilt * (u - 0.5)
        }
        fill(under: crest, every: 6, with: brush, size: size, shade: Shade(color: brush.tint, from: 0.23, dark: 0.3, start: 50, end: 300, blur: 9))
    }

    /// Farbe am Kamm, die nach unten ausläuft. Dazwischen dunkelt `dark` ab: So hebt sich der nächste Kamm ab, ohne dass die Seite heller wird und weiße Schrift schlechter zu lesen ist.
    struct Shade { let color: CGColor, from: Double; var dark = 0.0; let start, end, blur: Double }

    private static func fill(under crest: (Double) -> Double, every step: Double, with brush: PatternBrush, size: CGSize, shade: Shade) {
        let rim = 8 + shade.blur * 5, right = Double(size.width) + rim
        var points = stride(from: -rim, through: right, by: step).map { CGPoint(x: $0, y: crest($0)) }
        points += [CGPoint(x: right, y: Double(size.height)), CGPoint(x: -rim, y: Double(size.height))]
        brush.fill(points, shade: shade)
    }

    private static func fill(_ points: [CGPoint], with brush: PatternBrush, shade: Shade) { brush.fill(points, shade: shade) }

    /// Zufall, der zur selben Nummer immer dasselbe liefert (SplitMix64).
    struct Dice {
        private var state: UInt64
        init(_ piece: Int, salt: UInt64) { state = (UInt64(truncatingIfNeeded: piece) &+ 1) &* 0x9E37_79B9_7F4A_7C15 ^ (salt &* 0xBF58_476D_1CE4_E5B9) }
        mutating func roll(_ low: Double, _ high: Double) -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            mixed ^= mixed >> 31
            return low + (high - low) * Double(mixed >> 11) / Double(UInt64(1) << 53)
        }
    }
}

/// Wie weit eine Seite gerollt ist. Eigener Typ, damit beim Rollen nur der Hintergrund neu entsteht und nicht die Seite.
@Observable @MainActor final class ScrollPlace { var y: CGFloat = 0 }

/// Das Motiv unter dem Bild, in Blöcken fester Höhe. Fehlt bei „Transparenz reduzieren“ und erhöhtem Kontrast.
struct PagePatternLayer: View {
    let pattern: PagePattern, color: Color, place: ScrollPlace
    @Environment(\.accessibilityReduceTransparency) private var reducesTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var isHidden: Bool {
        #if DEBUG
        if Pruefansicht.reducesTransparency { return true }
        #endif
        return reducesTransparency || contrast == .increased
    }

    var body: some View {
        if !isHidden {
            PatternPlane(pattern: pattern, color: color, y: place.y).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

private struct PatternPlane: UIViewRepresentable {
    let pattern: PagePattern, color: Color, y: CGFloat
    func makeUIView(context: Context) -> PatternView { PatternView() }
    func updateUIView(_ view: PatternView, context: Context) { view.show(pattern, tint: color.resolve(in: context.environment), at: y) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PatternView, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions() }
}

/// Verschiebt fertige Bilder. Mit `Canvas` zeichnete SwiftUI manche Blöcke bei jedem Schritt neu und wartete dabei auf die Grafikeinheit, dann ruckelte das Rollen. `Scripts/pruefe.sh` lässt hier deshalb keinen `Canvas` zu.
private final class PatternView: UIView {
    private final class Slot { let layer = CALayer(); var key: PatternBlock?; var work: Task<Void, Never>? }
    /// Drei Blöcke sind höher als jedes iPhone, der vierte ist der angeschnittene am Rand.
    private let slots = (0..<4).map { _ in Slot() }
    private var pattern: PagePattern?, tint: Color.Resolved?, y: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false; clipsToBounds = true
        for slot in slots { layer.addSublayer(slot.layer) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    func show(_ pattern: PagePattern, tint: Color.Resolved, at y: CGFloat) { self.pattern = pattern; self.tint = tint; self.y = y; arrange() }
    override func layoutSubviews() { super.layoutSubviews(); arrange() }
    override func didMoveToWindow() { super.didMoveToWindow(); arrange() }

    private func arrange() {
        guard let pattern, let tint, window != nil, bounds.width > 0 else { return }
        let scale = traitCollection.displayScale, height = PatternBlock.height, first = Int((y / height).rounded(.down))
        func block(_ number: Int) -> PatternBlock { PatternBlock(pattern: pattern, number: number, width: bounds.width, scale: scale, tint: tint) }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var hasNew = false
        for number in first..<first + slots.count {
            let slot = slots[(number % slots.count + slots.count) % slots.count], key = block(number)
            if slot.key != key { fill(slot, with: key); hasNew = true }
            // Auf ganze Bildpunkte, sonst zeigte sich zwischen zwei Blöcken eine feine Naht.
            slot.layer.frame = CGRect(x: 0, y: ((CGFloat(number) * height - y) * scale).rounded() / scale, width: bounds.width, height: height)
        }
        CATransaction.commit()
        // Die nächsten entstehen, bevor sie gebraucht werden.
        if hasNew { for number in [first + slots.count, first + slots.count + 1, first - 1] where number >= 0 { PatternStore.shared.prepare(block(number)) } }
    }

    private func fill(_ slot: Slot, with key: PatternBlock) {
        // Wechselt nur die Farbe, bleibt das alte Bild stehen, bis das neue fertig ist.
        let isSame = slot.key.map { $0.number == key.number && $0.pattern == key.pattern } ?? false, image = PatternStore.shared.ready(key)
        slot.key = key; slot.work?.cancel()
        if image != nil || !isSame { slot.layer.contents = image }
        guard image == nil else { return }
        slot.work = Task { [weak slot] in
            let image = await PatternStore.shared.image(key)
            guard let slot, slot.key == key else { return }
            // Ohne Bild versucht es der nächste Schritt noch einmal.
            guard let image else { slot.key = nil; return }
            let isFirst = slot.layer.contents == nil
            CATransaction.begin(); CATransaction.setDisableActions(true); slot.layer.contents = image; CATransaction.commit()
            guard isFirst else { return }
            let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 0; fade.duration = 0.2
            slot.layer.add(fade, forKey: "erscheinen")
        }
    }
}

/// Vorrat fertiger Blöcke, rund 48 MB. Was darüber hinausgeht, räumt iOS weg, auf sehr langen Seiten entsteht es beim Zurückrollen im Hintergrund neu.
@MainActor private final class PatternStore {
    static let shared = PatternStore()
    private let images = NSCache<NSNumber, Entry>()
    private var works: [PatternBlock: Task<CGImage?, Never>] = [:]
    private final class Entry { let key: PatternBlock, image: CGImage; init(_ key: PatternBlock, _ image: CGImage) { self.key = key; self.image = image } }

    private init() { images.totalCostLimit = 48 << 20 }

    func ready(_ key: PatternBlock) -> CGImage? {
        guard let entry = images.object(forKey: key.hashValue as NSNumber), entry.key == key else { return nil }
        return entry.image
    }
    func prepare(_ key: PatternBlock) { if ready(key) == nil { _ = work(key) } }
    func image(_ key: PatternBlock) async -> CGImage? {
        if let image = ready(key) { return image }
        return await work(key).value
    }

    private func work(_ key: PatternBlock) -> Task<CGImage?, Never> {
        if let running = works[key] { return running }
        #if DEBUG
        Zeichenzaehler.drew(key)
        #endif
        let work = Task { () -> CGImage? in
            let image = await Task.detached(priority: .userInitiated) { key.image() }.value
            if let image { images.setObject(Entry(key, image), forKey: key.hashValue as NSNumber, cost: image.bytesPerRow * image.height) }
            works[key] = nil
            return image
        }
        works[key] = work
        return work
    }
}

/// Ein Block der Seite mit allen Stücken, die hineinragen.
struct PatternBlock: Hashable, Sendable {
    static let height: CGFloat = 340
    let pattern: PagePattern, number: Int, width: CGFloat, scale: CGFloat, tint: Color.Resolved

    /// Rechnet das Bild, nie auf dem Hauptthread.
    func image() -> CGImage? {
        // Weiche Flächen brauchen nicht jeden Bildpunkt, Sterne schon.
        var detail = scale
        if case .stars = pattern {} else { detail = min(scale, 2) }
        guard let canvas = PatternBrush.canvas(width: width, height: Self.height, scale: detail) else { return nil }
        let top = CGFloat(number) * Self.height
        for piece in pattern.pieces(from: top, height: Self.height) {
            let y = pattern.top(of: piece) - top
            guard y < Self.height, y + pattern.height > 0 else { continue }
            pattern.draw(piece, with: PatternBrush(canvas: canvas, width: width, top: y, strength: pattern.strength(of: piece), tint: tint.cgColor))
        }
        return canvas.makeImage()
    }
}
