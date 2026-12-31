import LichtstandKit
import LichtstandUI
import SwiftUI

/// Das Bild zum Teilen in seinen festen Maßen (`ShareFormat`). Vorschau und fertiges Bild sind dieselbe Ansicht, nur anders vergrößert.
/// Schriftgröße, Fettdruck und Gerät ändern daran nichts. `photo`: `nil` lässt den Grund durchsichtig.
struct Teilbild: View {
    let content: ShareContent, overlay: ShareOverlay, format: ShareFormat, photo: UIImage?

    var body: some View {
        ZStack {
            if let photo { Image(uiImage: photo).resizable().aspectRatio(contentMode: .fill).frame(width: format.width, height: format.height).clipped() }
            Teiltext(content: content, overlay: overlay, format: format).modifier(TeilSchrift())
        }
        .frame(width: format.width, height: format.height).clipped()
    }
}

/// Weiß auf jedem Foto lesbar, und überall gleich groß. Gehört nur an den Text: Am ganzen Bild läge der Schatten hinter dem Foto.
struct TeilSchrift: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(.white).monospacedDigit()
            // Erst alles zusammen, dann ein Schatten. Sonst wirft jede Ansicht darin ihren eigenen.
            .compositingGroup().shadow(color: Theme.Fitness.textShade, radius: 11, y: 1.5)
            .environment(\.dynamicTypeSize, .large).environment(\.legibilityWeight, .regular).environment(\.colorScheme, .dark).environment(\.layoutDirection, .leftToRight)
    }
}

/// Eine Zeile auf dem Bild. Zu Langes wird kleiner, bevor es endet.
private struct Teilzeile: View {
    let text: String, size: CGFloat, weight: Font.Weight, lines: Int
    init(_ text: String, _ size: CGFloat, _ weight: Font.Weight = .medium, lines: Int = 1) { self.text = text; self.size = size; self.weight = weight; self.lines = lines }
    var body: some View {
        Text(verbatim: text).typesettingLanguage(Umbruchwache.language).font(.system(size: size, weight: weight)).lineLimit(lines).minimumScaleFactor(0.6)
    }
}

/// Name und Zeichen von Lichtstand, steht auf jedem Bild und lässt sich nicht ausschalten.
private struct Teilmarke: View {
    var body: some View {
        HStack(spacing: 7.4) {
            TeilZeichen().frame(width: 23.5, height: 23.5)
            Text(verbatim: "Lichtstand").font(.system(size: 17.9, weight: .semibold)).lineLimit(1).fixedSize()
        }
    }
}

/// Die Kugel aus dem Entwurf: weißer Ring, unten Licht mit einer Welle.
private struct TeilZeichen: View {
    var body: some View {
        ZStack {
            TeilWelle().fill(Theme.Fitness.workSign)
            Circle().stroke(.white, lineWidth: 1.4).padding(0.95)
        }
    }
}
private struct TeilWelle: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 100
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit) }
        var path = Path()
        path.move(to: point(11, 55))
        path.addQuadCurve(to: point(50, 54), control: point(31, 64))
        path.addQuadCurve(to: point(89, 52), control: point(69, 44))
        path.addArc(center: point(50, 53.5), radius: 39 * unit, startAngle: .degrees(-2), endAngle: .degrees(178), clockwise: false)
        path.closeSubpath()
        return path
    }
}

private struct Teiltext: View {
    let content: ShareContent, overlay: ShareOverlay, format: ShareFormat
    private var isStory: Bool { format == .story }

    var body: some View {
        switch overlay {
        case .quiet:
            TeilUnten(content: content).padding(.horizontal, 26).padding(.bottom, isStory ? 104 : 40).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        case .hero: hero
        case .exercises: exercises
        case .figures: figures
        }
    }

    // MARK: B, große Zahl

    private var hero: some View {
        ZStack {
            VStack(spacing: 0) {
                if let title = content.title { Teilzeile(title, 22, .semibold) }
                ForEach(content.figures, id: \.self) { figure in
                    Text(verbatim: figure.value).font(.system(size: 112, weight: .bold)).tracking(-3.4).lineLimit(1).minimumScaleFactor(0.3).frame(height: 114)
                    Teilzeile(figure.label == "Kilogramm" ? "Kilogramm bewegt" : figure.label, 27, .semibold)
                }
                if let line = content.line { Teilzeile(line, 19, lines: 2).padding(.top, 18) }
            }
            .multilineTextAlignment(.center).padding(.horizontal, 24).padding(.top, isStory ? 196 : 96).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Teilmarke().padding(.bottom, isStory ? 70 : 40).frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    // MARK: C, alle Übungen

    private var exercises: some View {
        let top: CGFloat = isStory ? 84 : 32, bottom: CGFloat = isStory ? 70 : 32
        let head: CGFloat = (content.title == nil ? 0 : 42) + (content.date == nil ? 0 : 24)
        // Mehr als „1 Std. 12 min“ passt nicht neben den Namen der App und steht darüber.
        let isBeside = (content.line?.count ?? 0) <= 14, foot: CGFloat = isBeside ? 24 : 54
        let room = CGFloat(format.height) - top - head - 11 - foot - 16 - bottom, fit = ShareFit.exercises(content.exercises.count, height: Double(room))
        let scale = CGFloat(fit.scale), hidden = content.exercises.count - fit.shown
        return ZStack {
            VStack(alignment: .leading, spacing: 0) {
                if let title = content.title { Teilzeile(title, 34, .semibold).frame(height: 42, alignment: .leading) }
                if let date = content.date { Teilzeile(date, 18).frame(height: 24, alignment: .leading) }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(content.exercises.prefix(fit.shown).enumerated()), id: \.offset) { _, exercise in
                        VStack(alignment: .leading, spacing: 0) {
                            Teilzeile(exercise.name, 17 * scale).frame(height: 22 * scale, alignment: .leading)
                            Teilzeile(exercise.result, 25 * scale, .semibold).frame(height: 30 * scale, alignment: .leading)
                        }
                        .padding(.top, 15 * scale)
                    }
                    if hidden > 0 { Teilzeile("+ \(hidden) weitere", 17 * scale).frame(height: 23 * scale, alignment: .leading).padding(.top, 15 * scale) }
                }
                .padding(.top, 11)
            }
            .padding(.top, top).padding(.horizontal, 26).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 8) {
                if !isBeside, let line = content.line { Teilzeile(line, 17).frame(height: 22) }
                HStack(spacing: 14) {
                    Teilmarke()
                    Spacer(minLength: 0)
                    if isBeside, let line = content.line { Teilzeile(line, 17) }
                }
            }
            .padding(.horizontal, 26).padding(.bottom, bottom).frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    // MARK: D, drei Zahlen

    private var figures: some View {
        let top: CGFloat = isStory ? 84 : 32, bottom: CGFloat = isStory ? 64 : 32
        let room = Double(CGFloat(format.height) - top - 24 - 20 - bottom), scale = CGFloat(ShareFit.figures(content.figures.count, hasLine: content.line != nil, height: room))
        return ZStack {
            Teilmarke().padding(.leading, 26).padding(.top, top).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(content.figures, id: \.self) { figure in
                    Text(verbatim: figure.value).font(.system(size: 74 * scale, weight: .bold)).tracking(-2.2 * scale).lineLimit(1).minimumScaleFactor(0.5).frame(height: 73 * scale, alignment: .leading)
                    Teilzeile(figure.label, 20 * scale, .semibold).frame(height: 26 * scale, alignment: .leading).padding(.bottom, 12 * scale)
                }
                // Ein langer Name endet in der Mitte, das Datum bleibt ganz.
                if let line = content.line { Teilzeile(line, 18).truncationMode(.middle).frame(height: 24).padding(.top, 8) }
            }
            .padding(.horizontal, 24).padding(.bottom, bottom).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

// MARK: A, leise unten

/// Titel, Datum, Werte und Marke untereinander. Steht so auch über dem Bild der Kamera.
struct TeilUnten: View {
    let content: ShareContent
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title = content.title { Teilzeile(title, 34, .semibold, lines: 2) }
            if let date = content.date { Teilzeile(date, 18) }
            if !content.figures.isEmpty {
                TeilSpalten {
                    ForEach(content.figures, id: \.self) { figure in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: figure.label).font(.system(size: 17, weight: .medium)).lineLimit(1)
                            Text(verbatim: figure.value).font(.system(size: 25, weight: .semibold)).lineLimit(1)
                        }
                        .fixedSize()
                    }
                }
                .padding(.top, 20)
            }
            Teilmarke().padding(.top, 20)
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Werte in Spalten über die ganze Breite, gerechnet in `ShareFit.columns`.
private struct TeilSpalten: Layout {
    private static let gap = 18.0, rowGap: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 308, sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: width, height: places(sizes, width: width).height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let found = places(subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width)
        for (view, point) in zip(subviews, found.points) { view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified) }
    }
    private func places(_ sizes: [CGSize], width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
        let columns: [Double] = ShareFit.columns(sizes.map { Double($0.width) }, width: Double(width), gap: Self.gap), row: CGFloat = sizes.map(\.height).max() ?? 0
        guard !columns.isEmpty else { return ([], 0) }
        let points: [CGPoint] = sizes.indices.map { CGPoint(x: CGFloat(columns[$0 % columns.count]), y: CGFloat($0 / columns.count) * (row + Self.rowGap)) }
        let rows = CGFloat((sizes.count - 1) / columns.count + 1)
        return (points, rows * row + (rows - 1) * Self.rowGap)
    }
}
