import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Puls eines Trainings: Verlauf, Mittel, Höchstwert und die Zeit in den Zonen. Ohne Messung fehlt die Karte.
struct TrainingPuls: View {
    let workout: Workout, maximum: Double
    @State private var showsZones = false

    private static let names = ["Sehr locker", "Locker", "Zügig", "Hart", "Maximal"]

    var body: some View {
        if let average = workout.averageHeartRate {
            VStack(alignment: .leading, spacing: 0) {
                head(average)
                if workout.heartRate.count > 1 {
                    TrainingPulsDiagramm(workout: workout, samples: samples, maximum: maximum).padding(.top, ScrubPoint.labelRoom - Theme.Space.l)
                    zones
                }
            }
            .fitnessCard()
            .sheet(isPresented: $showsZones) { TrainingZonenBlatt(minutes: HeartZones.minutes(in: workout, maximum: maximum), maximum: maximum) }
        }
    }

    private func head(_ average: Double) -> some View {
        let highest = workout.maxHeartRate.map { Format.number($0) }
        return HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text.ganz("Puls").massSchrift(15, .semibold).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            Text.ganz(TrainingText.joined(["Ø \(Format.number(average))"] + [highest.map { "höchstens \($0)" }].compactMap { $0 }),
                      spoken: TrainingText.joined(["Im Mittel \(Format.number(average))"] + [highest.map { "höchstens \($0)" }].compactMap { $0 }))
                .massSchrift(14, .semibold).foregroundStyle(Theme.Fitness.bright).multilineTextAlignment(.trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Höchstens rund 360 Punkte, bei mehr Messungen jeweils gemittelt.
    private var samples: [Sample] {
        let all = workout.heartRate, size = max(1, all.count / 180)
        return stride(from: 0, to: all.count, by: size).map { i in
            let part = all[i..<min(i + size, all.count)]
            return Sample(part[part.startIndex].date, part.map(\.value).reduce(0, +) / Double(part.count))
        }
    }

    // MARK: Zonen

    @ViewBuilder private var zones: some View {
        let minutes = HeartZones.minutes(in: workout, maximum: maximum), used = (0..<5).filter { minutes[$0] >= 0.5 }
        if !used.isEmpty {
            Button { showsZones = true } label: {
                VStack(alignment: .leading, spacing: 9) {
                    bar(minutes, used)
                    TrainingZonenSpalten(entries: used.map { TrainingZonenSpalten.Eintrag(id: $0, name: Self.names[$0], value: AuswertungText.duration(minutes[$0])) })
                }
                .padding(.top, 14).contentShape(.rect)
                .accessibilityElement(children: .ignore).accessibilityLabel("Zeit in den Zonen")
                .accessibilityValue(used.map { "\(Self.names[$0]) \(AuswertungText.spokenDuration(minutes[$0]))" }.joined(separator: ", "))
            }
            .buttonStyle(.tap)
        }
    }

    private func bar(_ minutes: [Double], _ used: [Int]) -> some View {
        let total = used.reduce(0) { $0 + minutes[$1] }
        return GeometryReader { (geo: GeometryProxy) in
            let room = geo.size.width - 3 * CGFloat(used.count - 1)
            HStack(spacing: 3) {
                ForEach(used, id: \.self) { zone in Capsule().fill(Theme.zone(zone)).frame(width: max(room * CGFloat(minutes[zone] / total), 1)) }
            }
        }
        .frame(height: 8)
    }
}

/// Name und Minuten je Zone nebeneinander, in größter Schrift untereinander.
private struct TrainingZonenSpalten: View {
    struct Eintrag: Identifiable { let id: Int, name: String, value: String }
    let entries: [Eintrag]
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let isLarge = typeSize.isAccessibilitySize, layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: 4))
        layout {
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 0) {
                    Text.ganz(entry.name, isNarrow: true).massSchrift(12).foregroundStyle(Theme.Fitness.mid)
                    Text.ganz(entry.value, isNarrow: true).massSchrift(14, .semibold).foregroundStyle(Theme.text)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// Jede Zone mit ihrem Pulsbereich.
private struct TrainingZonenBlatt: View {
    let minutes: [Double], maximum: Double

    /// „114 bis 132“ in ganzen Schlägen.
    private func range(_ zone: Int) -> String {
        func start(_ zone: Int) -> Int { Int(HeartZones.lowerBound(zone: zone, maximum: maximum).rounded(.up)) }
        return zone == 5 ? "ab \(start(5))" : "\(start(zone)) bis \(start(zone + 1) - 1)"
    }

    var body: some View {
        let longest = max(minutes.max() ?? 0, 1)
        CompactSheet("Zeit in den Zonen", look: .fitness) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach((0..<5).reversed(), id: \.self) { zone in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text.ganz(TrainingText.zone(zone + 1)).foregroundStyle(Theme.text)
                                Text.ganz("\(range(zone + 1)) S/min").font(.footnote).foregroundStyle(Theme.Fitness.soft)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text.ganz(Format.duration(minutes[zone])).fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.text)
                        }
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        LevelBar(value: minutes[zone] / longest, color: Theme.zone(zone), height: 8)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Eigene Ansicht, damit beim Streichen nur das Diagramm neu gezeichnet wird und nicht die Zonen darunter.
private struct TrainingPulsDiagramm: View {
    let workout: Workout, samples: [Sample], maximum: Double
    @State private var selection: Date?

    private var point: ScrubPoint? {
        guard let near = samples.nearest(to: selection) else { return nil }
        let zone = (0..<5).last { near.value >= HeartZones.lowerBound(zone: $0 + 1, maximum: maximum) }
        return ScrubPoint(x: near.date, y: near.value, value: "\(Format.number(near.value)) S/min", caption: Format.clock(near.date), color: zone.map { Theme.zone($0) } ?? Theme.textSoft)
    }

    var body: some View {
        let low = max(30, (samples.map(\.value).min() ?? 60) - 8), high = (samples.map(\.value).max() ?? 180) + 8
        let start = workout.start, end = max(workout.end, workout.start.addingTimeInterval(60))
        return Chart {
            ForEach(samples, id: \.date) { sample in
                AreaMark(x: .value("Zeit", sample.date), yStart: .value("Unten", low), yEnd: .value("Puls", sample.value)).foregroundStyle(Theme.Fitness.heart.opacity(0.12))
            }
            ForEach(samples, id: \.date) { sample in
                LineMark(x: .value("Zeit", sample.date), y: .value("Puls", sample.value))
                    .foregroundStyle(Theme.Fitness.heart).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .chartYScale(domain: low...high)
        .markAxis(start...end) { _ in [Achsenmarke(date: start, text: Format.time(start)), Achsenmarke(date: end, text: Format.time(end))] }
        .trainingValueAxis()
        .frame(height: 140)
        .scrub($selection, at: point, asPicture: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pulsverlauf")
        .accessibilityValue("Im Mittel \(Int(workout.averageHeartRate ?? 0)), höchstens \(Int(workout.maxHeartRate ?? 0)) Schläge pro Minute")
    }
}
