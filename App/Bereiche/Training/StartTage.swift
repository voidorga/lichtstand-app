import LichtstandKit
import LichtstandUI
import SwiftUI

/// Wischbare Tage oben auf der Startseite. Der Tag in der Mitte ist gewählt: durch Antippen oder sobald die Leiste nach dem Wischen steht.
struct StartTage: View {
    @Binding var day: DayKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Startet leer, weil `scrollPosition(id:)` einen Startwert nicht übernimmt.
    @State private var centered: DayKey?

    /// Gleich viele Tage vor und nach heute, damit die Mitte der Leiste beim Öffnen heute ist.
    static let days: [DayKey] = { let today = DayKey.today; return (-364...364).map { today.adding($0) } }()

    var body: some View {
        VStack(spacing: 5) {
            StartDreieck().fill(Theme.Fitness.curve).frame(width: 12, height: 8).accessibilityHidden(true)
            GeometryReader { (geo: GeometryProxy) in strip(margin: max(0, (geo.size.width - StartTagKapsel.width * typeSize.frameScale) / 2)) }
                .frame(height: StartTagKapsel.height * typeSize.frameScale)
                // Die äußersten Tage treten zurück.
                .mask { LinearGradient(stops: [.init(color: .black.opacity(0.62), location: 0.12), .init(color: .black, location: 0.17), .init(color: .black, location: 0.83), .init(color: .black.opacity(0.62), location: 0.88)], startPoint: .leading, endPoint: .trailing) }
                .padding(.horizontal, -Theme.Space.l)
        }
        .onAppear { if centered == nil { centered = shownDay } }
        .onChange(of: day) { _, _ in if centered != shownDay { withAnimation(reduceMotion ? nil : .smooth) { centered = shownDay } } }
    }

    /// Aus dem Kalender kann ein Tag kommen, den die Leiste nicht hat. Dann steht sie am nächsten Rand.
    private var shownDay: DayKey {
        guard let first = Self.days.first, let last = Self.days.last else { return day }
        return min(max(day, first), last)
    }

    private func strip(margin: CGFloat) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8.5) {
                ForEach(Self.days) { item in StartTagKapsel(day: item, isSelected: item == day) { day = item }.id(item) }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollPosition(id: $centered, anchor: .center)
        .defaultScrollAnchor(.center)
        .onScrollPhaseChange { _, phase in
            // VoiceOver verschiebt die Leiste beim Vorlesen, dort wählt nur das Antippen.
            if phase == .idle, !isSpoken, let centered, centered != shownDay { Haptic.select.play(); day = centered }
        }
    }
}

/// Zeigt auf den gewählten Tag.
private struct StartDreieck: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.midX, y: rect.maxY)])
        path.closeSubpath()
        return path
    }
}

/// Ein Tag: Wochentag, Zahl und was geplant oder erledigt ist.
private struct StartTagKapsel: View {
    static let width: CGFloat = 48, height: CGFloat = 88
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: DayKey, isSelected: Bool, select: () -> Void

    var body: some View {
        let mark = StartZeichen.Mark(day, model), scale = typeSize.frameScale
        return Button(action: select) {
            VStack(spacing: 3 * scale) {
                Text(String(TrainingText.weekdaysShort[day.trainingWeekday - 1].prefix(1))).fixedSize().font(.system(size: 13 * scale, weight: .medium))
                    .foregroundStyle(day == .today ? Theme.text : Theme.Fitness.unit)
                Text("\(day.day)").fixedSize().font(.system(size: 13 * scale, weight: .semibold).monospacedDigit())
                    .foregroundStyle(day == .today ? Theme.Fitness.link : day < .today ? Theme.text : Theme.Fitness.unit)
                StartZeichen(mark: mark, size: 33 * scale)
            }
            .padding(.top, 8 * scale)
            .frame(width: Self.width * scale, height: Self.height * scale, alignment: .top)
            .background(Theme.Fitness.day, in: .rect(cornerRadius: 24 * scale, style: .continuous)).contentShape(.rect(cornerRadius: 24 * scale))
        }
        .buttonStyle(.tap(.select))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(TrainingText.day(day)), \(mark.spoken)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Runde Marke eines Tages: erledigt, geplant, ausgelassen, Ruhetag oder nichts.
struct StartZeichen: View {
    enum Mark {
        case done(WorkoutKind), planned(WorkoutKind), missed(WorkoutKind), rest, open

        @MainActor init(_ day: DayKey, _ model: AppModel) {
            let units = model.plannedUnits(on: day), activities = model.trainingActivities(on: day), completed = model.completedUnits(on: day)
            // Offenes geht vor: Ein Spaziergang hakt die geplante Krafteinheit nicht ab.
            if let unit = units.first(where: { !completed.contains($0.id) && $0.isSkipped != true }) { self = day < .today ? .missed(unit.kind) : .planned(unit.kind); return }
            if let first = activities.first { self = .done(first.kind); return }
            if let unit = units.first(where: { completed.contains($0.id) }) { self = .done(unit.kind); return }
            if let unit = units.first { self = .missed(unit.kind); return }
            self = model.activePlan?.weekIndex(for: day) != nil ? .rest : .open
        }

        var spoken: String {
            switch self {
            case .done: "Training erledigt"
            case .planned: "Training geplant"
            case .missed: "Training ausgelassen"
            case .rest: "Ruhetag"
            case .open: "Nichts geplant"
            }
        }
    }
    let mark: Mark, size: CGFloat

    var body: some View {
        switch mark {
        case .done(let kind): PlanKreis(kind: kind, look: .done, size: size)
        case .planned(let kind): PlanKreis(kind: kind, look: .open, size: size)
        case .missed(let kind): PlanKreis(kind: kind, look: .skipped, size: size)
        case .rest:
            Text("zZ").fixedSize().font(.system(size: size * 0.33, weight: .bold)).foregroundStyle(Theme.Fitness.mid)
                .frame(width: size, height: size).background(Theme.Plan.restMark, in: .circle)
        case .open: Circle().strokeBorder(Theme.Fitness.barRim, style: StrokeStyle(lineWidth: 2, dash: [4, 4])).frame(width: size, height: size)
        }
    }
}
