import LichtstandKit
import LichtstandUI
import SwiftUI

// Bausteine der Planseiten, Maße aus dem freigegebenen Entwurf.

// MARK: Grund und Schrift

extension View {
    /// Fester Grund einer Planseite: oben ein ruhiger Ton, der in den Seitengrund ausläuft. Rollt nicht mit.
    func planGrund(_ top: Color = Theme.page, to ground: Color = Theme.page, reach: Double = 0.45) -> some View {
        background {
            LinearGradient(stops: [.init(color: top, location: 0), .init(color: ground, location: reach)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        }
        .umbruchwache()
    }

    /// Halbfette Schrift in einer Größe aus dem Entwurf, die mit der Schrift des iPhones wächst.
    func planSchrift(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> some View { modifier(PlanSchrift(size: size, relativeTo: style)) }
}

private struct PlanSchrift: ViewModifier {
    @ScaledMetric private var size: CGFloat
    init(size: CGFloat, relativeTo style: Font.TextStyle) { _size = ScaledMetric(wrappedValue: size, relativeTo: style) }
    func body(content: Content) -> some View { content.font(.system(size: size, weight: .semibold)) }
}

extension DynamicTypeSize {
    /// Ab hier passt die Schrift nicht mehr in den Bogen und steht darunter.
    var isBeyondArc: Bool { self >= .xxLarge }
}

// MARK: Zeichen

extension WorkoutKind {
    /// Farbe auf den Planseiten: Kraft orange, alles andere grün.
    var planColor: Color { isStrength ? Theme.Fitness.tint : Theme.Plan.move }
}

/// Zeichen einer Sportart. Krafttraining bekommt die gezeichnete Hantel des Entwurfs.
struct PlanZeichen: View {
    let kind: WorkoutKind, size: CGFloat
    var body: some View {
        Group {
            if kind == .strength { GeraetZeichen(.barbell, size: size) } else {
                Image(systemName: kind.trainingSymbol).resizable().scaledToFit().fontWeight(.medium).frame(width: size * 0.84, height: size * 0.84).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Runde Marke einer Einheit: gefüllt erledigt, farbig gestrichelt geplant, grau gestrichelt ausgelassen.
struct PlanKreis: View {
    enum Look { case done, open, skipped }
    let kind: WorkoutKind, look: Look
    var size: CGFloat = 41
    var body: some View {
        let color = kind.planColor
        PlanZeichen(kind: kind, size: size * 0.6).foregroundStyle(look == .skipped ? Theme.Fitness.soft : color)
            .frame(width: size, height: size)
            .background(look == .done ? color.opacity(0.15) : .clear, in: .circle)
            .overlay {
                if look != .done { Circle().strokeBorder(look == .open ? color.opacity(0.5) : Theme.Plan.dashed, style: StrokeStyle(lineWidth: 2, dash: [4, 4])) }
            }
    }
}

/// Runde Fläche mit einem Zeichen, etwa die Pause oder der Pokal.
struct PlanMarke: View {
    let symbol: String, sign: Color, fill: Color
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(sign)
            .frame(width: size, height: size).background(fill, in: .circle).accessibilityHidden(true)
    }
}

// MARK: Bogen

/// Ein Stück Kreis im Uhrzeigersinn, 0 Grad ist rechts.
private struct Bogenstueck: Shape {
    let from: Double, to: Double, radius: CGFloat
    /// Mittelpunkt von oben. Ohne: die Mitte des Rahmens.
    var middle: CGFloat?
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: middle.map { rect.minY + $0 } ?? rect.midY), radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        return path
    }
}

/// Der Bogen einer Woche: je Training ein Stück. In großer Schrift bleibt darin nur das Zeichen, der Text steht darunter.
struct PlanBogen<Sign: View>: View {
    let parts: [Color], title: String, detail: String
    @ViewBuilder let sign: () -> Sign
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var start: Double { 145 }
    private static var sweep: Double { 250 }
    private var gap: Double { parts.count > 8 ? 7 : 9 }
    private var share: Double { (Self.sweep - gap * Double(max(0, parts.count - 1))) / Double(max(1, parts.count)) }

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            ZStack {
                Bogenstueck(from: Self.start, to: Self.start + Self.sweep, radius: 140, middle: 150).stroke(Theme.Plan.track, style: StrokeStyle(lineWidth: 38, lineCap: .round))
                Circle().stroke(Theme.Plan.tick, style: StrokeStyle(lineWidth: 7, dash: [3, 4])).frame(width: 224, height: 224).offset(y: 25)
                ForEach(parts.indices, id: \.self) { index in
                    let from = Self.start + Double(index) * (share + gap)
                    Bogenstueck(from: from, to: from + share, radius: 140, middle: 150).stroke(parts[index], style: StrokeStyle(lineWidth: 13, lineCap: .round))
                }
                VStack(spacing: 6) {
                    sign().frame(width: 40, height: 40)
                    if !typeSize.isBeyondArc { words }
                }
                .frame(width: 204).offset(y: 22)
            }
            .frame(width: 322, height: 250)
            .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: parts)
            if typeSize.isBeyondArc { words }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(detail.isEmpty ? title : "\(title): \(detail)")
    }

    private var words: some View {
        VStack(spacing: 2) {
            Text.ganz(title).planSchrift(27, relativeTo: .title).foregroundStyle(Theme.text)
            if !detail.isEmpty { Text.ganz(detail).font(.callout).foregroundStyle(Theme.Fitness.mid) }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
}

/// Kleiner Bogen aus drei Stücken in der Liste der Pläne: wie viel dieser Woche geschafft ist.
struct PlanMiniBogen: View {
    let kind: WorkoutKind, share: Double
    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let from = 145 + Double(index) * 90
                Bogenstueck(from: from, to: from + 70, radius: 19).stroke(Double(index) < (share * 3).rounded(.up) ? Theme.Plan.sign : Theme.Plan.open, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
            PlanZeichen(kind: kind, size: 22).foregroundStyle(Theme.Plan.sign)
        }
        .frame(width: 44, height: 44).accessibilityHidden(true)
    }
}

/// Ring des geschafften Plans, je Woche ein Stück. Viele Wochen bekommen gerade Enden, runde liefen ineinander.
struct PlanRing: View {
    /// Je Woche, ob darin etwas erledigt ist.
    let weeks: [Bool]
    var body: some View {
        let step = 360 / Double(max(1, weeks.count)), isFine = step < 24, gap = isFine ? step * 0.3 : 12
        ZStack {
            Circle().stroke(Theme.Plan.track, lineWidth: 16).frame(width: 132, height: 132)
            ForEach(weeks.indices, id: \.self) { index in
                let from = -90 + Double(index) * step + gap / 2
                Bogenstueck(from: from, to: from + step - gap, radius: 66)
                    .stroke(weeks[index] ? Theme.Plan.done : Theme.Plan.open, style: StrokeStyle(lineWidth: 8, lineCap: isFine ? .butt : .round))
            }
            Image(systemName: "trophy").font(.system(size: 50, weight: .medium)).foregroundStyle(Theme.Fitness.tintText)
        }
        .frame(width: 150, height: 150).accessibilityHidden(true)
    }
}

/// Schmale Balken nebeneinander, je Training oder je Woche einer.
struct PlanBalken: View {
    let colors: [Color]
    var body: some View {
        HStack(spacing: colors.count > 26 ? 1 : 3) {
            ForEach(colors.indices, id: \.self) { index in RoundedRectangle(cornerRadius: 3).fill(colors[index]) }
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}

extension PlanProgress.State {
    var barColor: Color {
        switch self { case .done: Theme.Plan.barDone; case .skipped: Theme.Plan.barSkipped; case .today, .upcoming, .waiting: Theme.Plan.barOpen }
    }
    func arcColor(isResting: Bool) -> Color {
        switch self {
        case .done: isResting ? Theme.Plan.doneResting : Theme.Plan.done
        case .skipped: Theme.Plan.skipped
        case .today, .upcoming, .waiting: Theme.Plan.open
        }
    }
}

// MARK: Texte und Zeilen

enum PlanWorte {
    static func trainings(_ n: Int) -> String { TrainingText.count(n, "Training", "Trainings") }
    static func weeks(_ n: Int) -> String { TrainingText.count(n, "Woche", "Wochen") }
    /// „3 Tage je Woche · 6 Wochen“
    static func size(_ plan: TrainingPlan) -> String {
        TrainingText.joined([days(plan), weeks(plan.trainingWeeks)])
    }
    /// „4 Tage je Woche“
    static func days(_ plan: TrainingPlan) -> String {
        let days = plan.weeks.map { Set($0.map(\.weekday)).count }.max() ?? 0
        return days == 1 ? "1 Tag je Woche" : "\(days) Tage je Woche"
    }
    /// „7. Februar“
    static func longDay(_ day: DayKey) -> String { day.start().formatted(Date.FormatStyle(locale: TrainingText.german).day().month(.wide)) }
    /// „Begonnen am 14. Dez. 2026“, je nach Zustand.
    static func since(_ plan: TrainingPlan, today: DayKey) -> String {
        func on(_ day: DayKey) -> String { PlanText.date(day, hasYear: true) }
        switch plan.status {
        case .draft: return size(plan)
        case .active: return plan.start > today ? "Beginnt am \(on(plan.start))" : "Begonnen am \(on(plan.start))"
        case .paused: return plan.pausedOn.map { "Pausiert seit \(on($0))" } ?? "Pausiert"
        case .finished: return plan.finishedOn.map { "Beendet am \(on($0))" } ?? "Beendet"
        }
    }
    /// „4 Übungen“, „14 Sätze“
    static func amount(_ routine: Routine) -> [String] {
        [TrainingText.count(routine.blocks.count, "Übung", "Übungen"), TrainingText.count(routine.blocks.reduce(0) { $0 + $1.sets.count }, "Satz", "Sätze")]
    }
}

/// Eine Möglichkeit in einem Blatt, die gewählte mit hellem Rand und Haken.
struct PlanWahl<Sign: View>: View {
    let title: String, detail: String, isOn: Bool, leadsOn: Bool, sign: Sign, action: () -> Void
    /// `leadsOn`: Ein Tipp zeigt noch etwas zum Aussuchen.
    init(_ title: String, detail: String, isOn: Bool, leadsOn: Bool = false, action: @escaping () -> Void, @ViewBuilder sign: () -> Sign = { EmptyView() }) {
        self.title = title; self.detail = detail; self.isOn = isOn; self.leadsOn = leadsOn; self.action = action; self.sign = sign()
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center, spacing: Theme.Space.m) { sign } content: { FitnessText(title: title, detail: detail) }
                if isOn {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.onAccent)
                        .frame(width: 26, height: 26).background(Theme.selected, in: .circle).accessibilityHidden(true)
                } else if leadsOn { FitnessPfeil() }
            }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).tapArea(maxWidth: .infinity).frame(minHeight: 58)
            .background(isOn ? Theme.Plan.chosen : Theme.Fitness.card, in: shape)
            .overlay { shape.strokeBorder(isOn ? Theme.selected : Theme.Fitness.rimSoft, lineWidth: isOn ? 2 : 1) }.contentShape(shape)
        }
        .buttonStyle(.card(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Warum die Knöpfe eines Plans gerade gesperrt sind.
struct PlanWartet: View {
    @Environment(AppModel.self) private var model
    let plan: TrainingPlan
    var body: some View {
        if model.isWaiting(plan) { Text.ganz(AppModel.waitsForTrainings).font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true) }
    }
}
