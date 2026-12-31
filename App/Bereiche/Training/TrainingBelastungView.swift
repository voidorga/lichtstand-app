import LichtstandKit
import LichtstandUI
import SwiftUI

/// Trainingsbelastung der letzten 30 Tage, getrennt nach Cardio und Muskeln, mit dem eigenen Bereich und den Trainings dahinter.
struct TrainingBelastungView: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var kind: LoadBalance.Kind
    @State private var selection: Date?

    init(kind: LoadBalance.Kind = .muscular) { _kind = State(initialValue: kind) }

    var body: some View {
        AuswertungSeite {
            AuswertungSchalter(name: "Art der Belastung", options: [(.cardio, "Cardio"), (.muscular, "Muskulär")], selection: $kind)
            if let balance = model.output.analysis?.balance(kind) { filled(balance).padding(.top, 14) } else { empty.padding(.top, 70) }
            if let report = model.output.training { TrainingStandKarte(report: report).padding(.top, Theme.Space.s) }
        }
        .navigationTitle("Trainingsbelastung")
    }

    private var color: Color { kind == .cardio ? Theme.Analysis.cardio : Theme.Analysis.muscular }

    @ViewBuilder private func filled(_ balance: LoadBalance) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            header(balance).opacity(selection == nil ? 1 : 0)
            AuswertungKurve(balance: balance, color: color, name: kind == .cardio ? "Belastung Cardio" : "Belastung muskulär", selection: $selection)
        }
        .fitnessCard()
        AuswertungSatz(balance.sentence).padding(.top, 16)
        if !balance.parts.isEmpty {
            AuswertungTitel("Das steckt drin")
            VStack(spacing: 0) { ForEach(balance.parts) { part in row(part) } }.padding(.vertical, 6).padding(.horizontal, Theme.Space.l).fitnessCard(padding: 0)
            Text.ganz(kind == .cardio ? "Zählt Dauer und Puls aller Trainings. Ältere Trainings zählen jeden Tag etwas weniger."
                                      : "Zählt Sätze, Gewicht und Anstrengung. Ältere Trainings zählen jeden Tag etwas weniger.")
                .massSchrift(13).lineSpacing(2).foregroundStyle(Theme.Fitness.mid).fixedSize(horizontal: false, vertical: true).padding(.top, 12).padding(.horizontal, 6)
        }
    }

    private func header(_ balance: LoadBalance) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.m))
        return layout {
            VStack(alignment: .leading, spacing: 5) {
                Text.ganz(Format.number(balance.value)).massSchrift(40, .semibold).foregroundStyle(Theme.text)
                if let state = balance.state { Text.ganz(state.trainingName).massSchrift(17, .semibold).foregroundStyle(tone(state)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let range = balance.range {
                VStack(alignment: isLarge ? .leading : .trailing, spacing: 0) {
                    Text.ganz("Optimal für dich").massSchrift(13).foregroundStyle(Theme.Fitness.mid)
                    Text.ganz("\(range.lowerBound) bis \(range.upperBound)").massSchrift(16, .semibold).foregroundStyle(Theme.text)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }

    private func tone(_ state: LoadBalance.State) -> Color { switch state { case .low: Theme.text; case .optimal: Theme.Analysis.optimal; case .high: Theme.attention } }

    private func row(_ part: LoadBalance.Part) -> some View {
        ZeichenReihe(alignment: .center, spacing: Theme.Space.m) { AuswertungSportart(kind: part.kind, size: 40) } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Text.ganz(part.title ?? part.kind.name).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
                    Text("+\(part.points)").fixedSize().foregroundStyle(Theme.text)
                }
                .massSchrift(15, .semibold)
                Text.ganz(detail(part)).massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                AuswertungAnteil(share: part.share, color: part.kind.isStrength ? Theme.Analysis.muscular : Theme.Analysis.cardio, height: 5, ground: Theme.Fitness.line).padding(.top, 5)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(part.title ?? part.kind.name)
        .accessibilityValue("\(TrainingText.count(part.points, "Punkt", "Punkte")), \(detail(part))")
    }

    private func detail(_ part: LoadBalance.Part) -> String {
        var parts = [AuswertungText.day(part.start)]
        if kind == .muscular {
            parts.append(part.sets.map { TrainingText.count($0, "Satz", "Sätze") } ?? AuswertungText.duration(part.minutes))
        } else {
            // Bei Krafttraining zählt für die Ausdauer der Puls, die Dauer sagt dort wenig.
            if !part.kind.isStrength || part.pulse == nil { parts.append(AuswertungText.duration(part.minutes)) }
            if let pulse = part.pulse { parts.append("Puls \(Format.number(pulse))") }
        }
        return TrainingText.joined(parts)
    }

    private var empty: some View {
        AuswertungLeer(title: "Noch keine Belastung", text: "Nach dem ersten Training siehst du hier, ob du genug machst oder eine Pause brauchst.",
                       main: ("Training starten", { flow.startFree(model) }), second: ("Früheres Training nachtragen", { flow.entry = TrainingEintragVorgabe(day: model.day) })) {
            AuswertungLeerZeichen(Theme.Fitness.tint) { VerlaufZeichen(size: 43) }
        }
    }
}

extension LoadBalance.State {
    var trainingName: String { switch self { case .low: "Zu wenig"; case .optimal: "Optimal"; case .high: "Zu viel" } }
}

extension TrainingAblauf {
    /// Krafttraining ohne Routine, Übungen kommen unterwegs dazu.
    func startFree(_ model: AppModel) { start(TrainingStart(title: "Freies Training"), model: model) }
}
