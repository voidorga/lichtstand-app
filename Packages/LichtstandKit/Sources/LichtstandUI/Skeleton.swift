#if canImport(SwiftUI)
import SwiftUI

/// Platzhalter, solange etwas lädt: graue Flächen in der Form des späteren Inhalts, über die ein sanfter Schein läuft. Mit „Bewegung reduzieren“ steht er still.
public struct Skeleton<Content: View>: View {
    private let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    public var body: some View {
        content
            .overlay {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { time in
                    let phase = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                    GeometryReader { geo in
                        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.09), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.7).offset(x: geo.size.width * (phase * 1.8 - 0.75))
                    }
                    .opacity(reduceMotion ? 0 : 1)
                }
                // Der Schein trifft nur, was schon gezeichnet ist. Eine Maske aus `content` würde ein zweites Mal angeordnet und säße dann versetzt.
                .blendMode(.sourceAtop).allowsHitTesting(false)
            }
            .compositingGroup()
            .accessibilityElement(children: .ignore).accessibilityLabel("Wird geladen")
    }
}

/// Graue Fläche anstelle einer Zeile, Zahl oder eines Bilds. Ohne Breite füllt sie die Zeile.
public struct SkeletonBlock: View {
    let width: CGFloat?, height: CGFloat, radius: CGFloat
    public init(width: CGFloat? = nil, height: CGFloat = 14, radius: CGFloat = 7) { self.width = width; self.height = height; self.radius = radius }
    public var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.cardStrong)
            .frame(maxWidth: width ?? .infinity).frame(height: height)
    }
}

/// Karte mit Überschrift und Zeilen, auf Wunsch mit der Fläche eines Diagramms.
public struct SkeletonCard: View {
    let lines: Int, chartHeight: CGFloat?
    public init(lines: Int = 2, chartHeight: CGFloat? = nil) { self.lines = lines; self.chartHeight = chartHeight }
    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SkeletonBlock(width: 130)
            if let chartHeight { SkeletonBlock(height: chartHeight, radius: Theme.Radius.small) }
            ForEach(0..<lines, id: \.self) { line in SkeletonBlock(width: line == lines - 1 ? 190 : nil, height: 12, radius: 6) }
        }
        .glassCard()
    }
}

/// Platzhalter in der Größe einer `ValueTile`.
public struct SkeletonTile: View {
    public init() {}
    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SkeletonBlock(width: 80, height: 12, radius: 6)
            Spacer(minLength: 0)
            SkeletonBlock(width: 70, height: 24, radius: 8)
            SkeletonBlock(width: 60, height: 12, radius: 6)
        }
        .frame(minHeight: 88).glassCard(padding: 14, radius: 22)
    }
}

/// Kreis anstelle eines Rings, eines Zeichens oder eines Tages.
public struct SkeletonRing: View {
    let width: CGFloat
    public init(width: CGFloat = 9) { self.width = width }
    public var body: some View { Circle().strokeBorder(Theme.cardStrong, lineWidth: width).aspectRatio(1, contentMode: .fit) }
}

/// Platzhalter einer Listenzeile mit Zeichen und Wert.
public struct SkeletonRow: View {
    let height: CGFloat
    public init(height: CGFloat = 50) { self.height = height }
    public var body: some View {
        HStack(spacing: Theme.Space.m) {
            Circle().fill(Theme.cardStrong).frame(width: 24, height: 24)
            SkeletonBlock(width: 120)
            Spacer(minLength: 0)
            SkeletonBlock(width: 44)
        }
        .frame(minHeight: height - 12).rowCard()
    }
}

/// Fertige Platzhalter in der Anordnung einer ganzen Seite, solange die ersten Werte fehlen. Ohne Seitenrand und Hintergrund, die setzt die Seite.
public struct SkeletonPage: View {
    public enum Kind: Sendable {
        case overview, journal, fitness, biology
        /// Unterseite: Diagramm, darunter Kacheln.
        case detail
        /// Unterseite mit einer Liste von Karten oder Zeilen.
        case list
        /// Blatt hinter dem Plus, das Werte aus Apple Health zeigt.
        case entry
    }
    let kind: Kind
    public init(_ kind: Kind) { self.kind = kind }

    public var body: some View {
        Skeleton {
            VStack(alignment: .leading, spacing: 20) {
                switch kind {
                case .overview: overview
                case .journal: rows(5); rows(4)
                case .fitness: fitness
                case .biology: biology
                case .detail: detail
                case .list: ForEach(0..<3, id: \.self) { _ in SkeletonCard() }; rows(3)
                case .entry: entry
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var overview: some View {
        SkeletonBlock(width: 210, height: 26, radius: 9).frame(height: 29) // Zeilenhöhe von `PageTitle`
        HStack(spacing: 17) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(spacing: Theme.Space.s) { SkeletonRing().frame(maxWidth: 124); SkeletonBlock(width: 62) }.frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Theme.Space.xs).padding(.vertical, Theme.Space.s)
        SkeletonCard(lines: 3)
        section { gaugeCard; SkeletonCard() }
        section { tiles(2) }
    }

    @ViewBuilder private var fitness: some View {
        HStack(spacing: 9) { ForEach(0..<7, id: \.self) { _ in SkeletonBlock(height: 89, radius: 24) } }.padding(.top, Theme.Space.l)
        section { SkeletonCard() }
        section { gaugeCard }
        SkeletonCard(lines: 2, chartHeight: 130)
    }

    @ViewBuilder private var biology: some View {
        VStack(spacing: Theme.Space.l) {
            SkeletonBlock(width: 220, height: 26, radius: 9).frame(height: 29)
            SkeletonBlock(width: 132, height: 56, radius: 16)
            SkeletonBlock(width: 170)
        }
        .frame(maxWidth: .infinity).padding(.bottom, 76)
        SkeletonCard()
        rows(6)
    }

    @ViewBuilder private var detail: some View {
        SkeletonCard(lines: 1, chartHeight: 190)
        tiles(4)
        SkeletonCard()
    }

    @ViewBuilder private var entry: some View {
        block(rows: 2, height: 100)
        section { block(rows: 1, height: 100) }
        section { block(rows: 1, height: 100) }
    }

    private var gaugeCard: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.m) { SkeletonBlock(width: 120); SkeletonBlock(width: 170, height: 12, radius: 6); SkeletonBlock(width: 150, height: 24, radius: 8) }
            Spacer(minLength: 0)
            SkeletonRing().frame(width: 86)
        }
        .glassCard()
    }

    private func section(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 11) { SkeletonBlock(width: 150, height: 17, radius: 8); content() }
    }
    private func rows(_ count: Int) -> some View {
        section { ForEach(0..<count, id: \.self) { _ in SkeletonRow() } }
    }
    private func tiles(_ count: Int) -> some View {
        VStack(spacing: 10) { ForEach(0..<max(count / 2, 1), id: \.self) { _ in HStack(spacing: 10) { SkeletonTile(); SkeletonTile() } } }
    }
    private func block(rows: Int, height: CGFloat) -> some View {
        VStack(spacing: 10) { ForEach(0..<rows, id: \.self) { _ in HStack(spacing: 10) { ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: height, radius: 20) } } } }
    }
}

public extension View {
    /// Zeigt statt der Ansicht einen Platzhalter und blendet dann weich um. `placeholder` hat am besten dieselbe Höhe, sonst springt die Seite.
    func skeleton(_ isLoading: Bool, @ViewBuilder _ placeholder: () -> some View) -> some View {
        let shown = placeholder()
        return ZStack(alignment: .top) {
            if isLoading { Skeleton { shown }.transition(.opacity) } else { self.transition(.opacity) }
        }
        .animation(.smooth(duration: 0.3), value: isLoading)
    }
}
#endif
