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
                .mask { content }
                .allowsHitTesting(false)
            }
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
