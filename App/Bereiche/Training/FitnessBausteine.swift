import LichtstandKit
import LichtstandUI
import SwiftUI

// Gemeinsame Bausteine im Bereich Fitness, Maße aus dem freigegebenen Entwurf. Knöpfe: `.buttonStyle(.fitness)`, Überschriften: `SectionHeader`,
// kleine Blätter: `CompactSheet(…, look: .fitness)`, Farben: `Theme.Fitness`.

/// Runder Knopf mit Zeichen. Zu sehen sind `size` Punkt, die Tippfläche ist immer groß genug.
struct FitnessKreis: View {
    let symbol: String, size: CGFloat, fill: Color, sign: Color, hasRim: Bool
    init(_ symbol: String, size: CGFloat = 42, fill: Color = Theme.Fitness.glass, sign: Color = Theme.text, hasRim: Bool = true) {
        self.symbol = symbol; self.size = size; self.fill = fill; self.sign = sign; self.hasRim = hasRim
    }
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(sign)
            .frame(width: size, height: size).background(fill, in: .circle)
            .overlay { if hasRim { Circle().strokeBorder(Theme.Fitness.rim, lineWidth: 1) } }
            .tapSquare()
    }
}

// MARK: Karten und Zeilen

extension View {
    /// Karte auf einer Seite im Bereich Fitness.
    func fitnessCard(padding: CGFloat = Theme.Space.l) -> some View {
        let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
        return self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: shape).overlay { shape.strokeBorder(Theme.Fitness.rimSoft, lineWidth: 1) }
    }
}

/// Zusammengehörige Zeilen in einem Blatt, mit einem Strich dazwischen, der unter dem Text beginnt.
struct FitnessGruppe<Rows: View>: View {
    /// Hier beginnt der Text und mit ihm der Strich.
    var inset: CGFloat = 52
    @ViewBuilder let rows: () -> Rows
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group(subviews: rows()) { parts in
            VStack(spacing: 0) {
                ForEach(parts) { part in
                    if part.id != parts.first?.id { Theme.Fitness.line.frame(height: 1).padding(.leading, typeSize.isAccessibilitySize ? Theme.Space.l : inset).accessibilityHidden(true) }
                    part
                }
            }
        }
        .background(Theme.Fitness.group, in: .rect(cornerRadius: 26, style: .continuous))
    }
}

/// Eine Zeile darin: Zeichen, Titel, Unterzeile und rechts, was dazugehört. In großer Schrift steht das unter dem Text.
struct FitnessZeile<Trailing: View>: View {
    let symbol: String, title: String, detail: String, trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    init(_ title: String, detail: String, symbol: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title; self.detail = detail; self.symbol = symbol; self.trailing = trailing()
    }
    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.Fitness.bright).frame(width: 22).accessibilityHidden(true)
            FitnessText(title: title, detail: detail)
            trailing.frame(maxWidth: isLarge ? .infinity : nil, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, 9).frame(maxWidth: .infinity, minHeight: 62, alignment: .leading).contentShape(.rect)
    }
}

/// Dieselbe Zeile mit einem Schalter.
struct FitnessSchalter: View {
    let title: String, detail: String, symbol: String
    @Binding var isOn: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    init(_ title: String, detail: String, symbol: String, isOn: Binding<Bool>) { self.title = title; self.detail = detail; self.symbol = symbol; _isOn = isOn }
    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.Fitness.bright).frame(width: 22).accessibilityHidden(true)
            Toggle(isOn: $isOn) { FitnessText(title: title, detail: detail) }.toggleStyle(SchalterStil()).tint(Theme.Fitness.doneMark)
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, 9).frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
    }
}

/// Titel mit ruhiger Unterzeile, nimmt die übrige Breite.
struct FitnessText: View {
    let title: String, detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text.ganz(title).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
            if !detail.isEmpty { Text.ganz(detail).font(.footnote).foregroundStyle(Theme.Fitness.mid) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Pfeil am Ende einer Zeile, die etwas öffnet.
struct FitnessPfeil: View {
    var body: some View { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Fitness.soft).accessibilityHidden(true) }
}

// MARK: Übung

extension Equipment {
    /// Name des Geräts im Bereich Fitness.
    var fitnessName: String { switch self { case .dumbbell: "Kurzhanteln"; case .bodyweight: "Ohne Gerät"; default: name } }
}

/// Zeichen der Übung auf dunkler Fläche, solange es keine Bilder gibt.
struct UebungsBild: View {
    let equipment: Equipment?, size: CGFloat
    init(_ equipment: Equipment?, size: CGFloat = 41) { self.equipment = equipment; self.size = size }
    var body: some View {
        GeraetZeichen(equipment, size: size * 0.585).foregroundStyle(Theme.Fitness.pictureSign)
            .frame(width: size, height: size).background(Theme.Fitness.picture, in: .rect(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
    }
}

/// Gezeichnetes Gerät in der Vordergrundfarbe. iOS hat für Kabelzug und Maschine kein eigenes Zeichen.
struct GeraetZeichen: View {
    let equipment: Equipment?, size: CGFloat
    init(_ equipment: Equipment?, size: CGFloat = 24) { self.equipment = equipment; self.size = size }
    private var isWeight: Bool { switch equipment { case .barbell, .dumbbell, .other, nil: true; default: false } }
    var body: some View {
        Umriss(equipment: equipment).stroke(style: StrokeStyle(lineWidth: size / 24 * (isWeight ? 2.4 : 1.9), lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size).accessibilityHidden(true)
    }

    /// Gezeichnet auf 24 × 24 Punkt.
    private struct Umriss: Shape {
        let equipment: Equipment?
        func path(in rect: CGRect) -> Path {
            var path = Path()
            func line(_ points: (Double, Double)..., isClosed: Bool = false) {
                path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                if isClosed { path.closeSubpath() }
            }
            func curve(_ x: Double, _ y: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
                path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            }
            switch equipment {
            case .cable:
                line((19, 21), (19, 3), (9, 3)); line((15.5, 21), (21, 21))
                path.addEllipse(in: CGRect(x: 6.5, y: 3, width: 5, height: 5))
                line((6.5, 5.5), (6.5, 14)); line((3.5, 18.5), (9.5, 18.5), (6.5, 14), isClosed: true)
            case .machine:
                line((4, 4), (20, 4)); line((12, 4), (12, 8)); line((5, 21), (19, 21))
                for y in [8, 11.5, 15] { path.addRect(CGRect(x: 7, y: y, width: 10, height: 3.5)) }
            case .bodyweight:
                path.addEllipse(in: CGRect(x: 9, y: 3, width: 6, height: 6))
                path.move(to: CGPoint(x: 5, y: 20)); curve(12, 11.5, 5, 15, 7.5, 11.5); curve(19, 20, 16.5, 11.5, 19, 15)
            case .kettlebell:
                path.addArc(center: CGPoint(x: 12, y: 8), radius: 3, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                line((8, 8), (16, 8), (19, 20), (5, 20), isClosed: true)
            case .band:
                path.addEllipse(in: CGRect(x: 3, y: 7, width: 18, height: 10))
                path.move(to: CGPoint(x: 4, y: 14.5)); path.addLine(to: CGPoint(x: 4, y: 16.5))
                curve(12, 20, 5.5, 19, 8.5, 20); curve(20, 16.5, 15.5, 20, 18.5, 19); path.addLine(to: CGPoint(x: 20, y: 14.5))
            case .barbell, .dumbbell, .other, nil:
                line((3, 10), (3, 14)); line((6, 7), (6, 17)); line((18, 7), (18, 17)); line((21, 10), (21, 14)); line((6, 12), (18, 12))
            }
            return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
        }
    }
}

/// Eine Übung in einer Liste: Bild, Name, Unterzeile und rechts ein Knopf.
struct FitnessUebung<Trailing: View>: View {
    let name: String, detail: String, equipment: Equipment?, trailing: Trailing
    init(_ name: String, detail: String, equipment: Equipment?, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.name = name; self.detail = detail; self.equipment = equipment; self.trailing = trailing()
    }
    var body: some View {
        HStack(spacing: 10) { UebungsBild(equipment); FitnessText(title: name, detail: detail); trailing }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Theme.Fitness.card, in: .rect(cornerRadius: 24, style: .continuous))
    }
}
