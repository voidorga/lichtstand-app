import LichtstandKit
import LichtstandUI
import SwiftUI

// Die vier Fragen vor einem Plan mit KI. Jede Antwort ist sofort gesichert.

/// Rahmen einer Frage: vier Balken oben, die Frage, die Antworten und unten der Knopf.
private struct PlanFrageSeite<Content: View>: View {
    let number: Int, title: String, detail: String, isReady: Bool, next: () -> Void
    var button = "Weiter"
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                PlanTitel(title, detail)
                content()
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xxl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .unterLeisteAusblenden()
        .untenFest(ground: Theme.Plan.build) { Button(ganz: button, action: next).buttonStyle(.fitness).disabled(!isReady).planLeiste() }
        .planGrund(Theme.Plan.build, to: Theme.Plan.build)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 5) { ForEach(1...4, id: \.self) { index in Capsule().fill(index <= number ? Theme.selected : Theme.Fitness.open).frame(width: 46, height: 5) } }
                    .accessibilityElement().accessibilityLabel("Schritt \(number) von 4")
            }
        }
    }
}

struct PlanZielFrage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    var body: some View {
        let chosen = model.data.planDraft.answers.aim
        PlanFrageSeite(number: 1, title: "Was ist dein Ziel?", detail: "Danach richten sich Gewicht, Wiederholungen und Pausen.", isReady: chosen != nil, next: next) {
            ForEach(PlanAim.allCases) { aim in row(aim, isOn: aim == chosen) }
        }
    }

    private func row(_ aim: PlanAim, isOn: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 25, style: .continuous)
        return Button { model.changePlanDraft { $0.answers.aim = aim } } label: {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center, spacing: 14) { sign(aim).frame(width: 44, height: 44).background(Theme.Fitness.tint.opacity(0.15), in: .circle) } content: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text.ganz(aim.title).font(.headline).foregroundStyle(Theme.text)
                        Text.ganz(aim.detail).font(.subheadline).foregroundStyle(Theme.Fitness.mid)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                PlanPunkt(isOn: isOn)
            }
            .padding(.horizontal, 14).padding(.vertical, Theme.Space.m).tapArea(maxWidth: .infinity).frame(minHeight: 78)
            .background(isOn ? Theme.Plan.chosen : Theme.card, in: shape)
            .overlay { shape.strokeBorder(isOn ? Theme.selected : Theme.Fitness.rimSoft, lineWidth: isOn ? 2 : 1) }.contentShape(shape)
        }
        .buttonStyle(.card(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder private func sign(_ aim: PlanAim) -> some View {
        switch aim {
        case .muscle: GeraetZeichen(.barbell, size: 26).foregroundStyle(Theme.Fitness.tint)
        case .strength: symbol("chart.line.uptrend.xyaxis")
        case .fatLoss: symbol("flame.fill")
        case .fitness: symbol("heart.fill")
        }
    }
    private func symbol(_ name: String) -> some View { Image(systemName: name).font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.Fitness.tint).accessibilityHidden(true) }
}

/// Runder Punkt einer Möglichkeit: gewählt hell mit Haken, sonst leer.
private struct PlanPunkt: View {
    let isOn: Bool
    var body: some View {
        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(isOn ? Theme.onAccent : .clear)
            .frame(width: 26, height: 26).background(isOn ? Theme.selected : .clear, in: .circle)
            .overlay { if !isOn { Circle().strokeBorder(Theme.Plan.unchosen, lineWidth: 2) } }
            .accessibilityHidden(true)
    }
}

/// Zahlen zum Antippen nebeneinander, die gewählte hell. In sehr großer Schrift je zwei in einer Reihe.
private struct PlanZahlen: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let values: [Int], unit: String, chosen: Int, choose: (Int) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous), columns = typeSize.isAccessibilitySize ? 2 : values.count
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: columns), spacing: 9) {
            ForEach(values, id: \.self) { value in
                let isOn = value == chosen
                Button { choose(value) } label: {
                    VStack(spacing: 0) {
                        Text(verbatim: "\(value)").planSchrift(21).foregroundStyle(isOn ? Theme.onAccent : Theme.text)
                        Text.ganz(unit).font(.footnote).foregroundStyle(isOn ? Theme.Plan.onLight : Theme.Fitness.soft)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 4).padding(.vertical, Theme.Space.s).tapArea(maxWidth: .infinity).frame(minHeight: 72)
                    .background(isOn ? Theme.selected : Theme.card, in: shape).contentShape(shape)
                }
                .buttonStyle(.card(.select)).accessibilityLabel("\(value) \(unit)").accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// Zwischentitel über einer Reihe.
private struct PlanZwischentitel: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text.ganz(title).font(.headline).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.top, 18).padding(.bottom, 2)
    }
}

/// Karte mit einem Zeichen und einem Satz, was aus der Wahl folgt.
private struct PlanSatzkarte: View {
    let symbol: String, sign: Color, text: String
    var body: some View {
        ZeichenReihe(alignment: .center, spacing: Theme.Space.m) { Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(sign).frame(width: 22).accessibilityHidden(true) } content: {
            Text.ganz(text).font(.subheadline).foregroundStyle(Theme.Fitness.bright).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 2).fitnessCard(padding: 14).padding(.top, 10).accessibilityElement(children: .combine)
    }
}

struct PlanTageFrage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void

    var body: some View {
        let answers = model.data.planDraft.answers
        PlanFrageSeite(number: 2, title: "Wie oft willst du trainieren?", detail: "Die Tage kannst du jede Woche verschieben.", isReady: answers.hasDays, next: next) {
            PlanZahlen(values: Array(PlanAnswers.dayCounts), unit: "Tage", chosen: answers.days.count) { count in model.changePlanDraft { $0.answers.setCount(count) } }
            PlanZwischentitel("An welchen Tagen?")
            HStack(spacing: 4) { ForEach(1...7, id: \.self) { day in tile(day, isOn: answers.days.contains(day)) } }
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            PlanSatzkarte(symbol: "moon.fill", sign: Theme.Fitness.restSign, text: answers.daysNote)
        }
    }

    private func tile(_ day: Int, isOn: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return Button { model.changePlanDraft { $0.answers.toggle(day: day) } } label: {
            Text.ganz(TrainingText.weekdaysShort[day - 1], spoken: TrainingText.weekday(day)).font(.callout.weight(.semibold)).foregroundStyle(isOn ? Theme.onAccent : Theme.Fitness.bright)
                .tapArea(maxWidth: .infinity).frame(minHeight: 58).background(isOn ? Theme.selected : Theme.card, in: shape).contentShape(shape)
        }
        .buttonStyle(.card(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct PlanZeitFrage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    var body: some View {
        let answers = model.data.planDraft.answers
        PlanFrageSeite(number: 3, title: "Wie viel Zeit hast du?", detail: "Der Plan passt die Zahl der Übungen daran an.", isReady: true, next: next) {
            PlanZwischentitel("Je Training")
            PlanZahlen(values: PlanAnswers.minutes, unit: "min", chosen: answers.minutes) { value in model.changePlanDraft { $0.answers.minutes = value } }
            PlanZwischentitel("Länge des Plans")
            PlanZahlen(values: PlanAnswers.weeks, unit: "Wochen", chosen: answers.weeks) { value in model.changePlanDraft { $0.answers.weeks = value } }
            PlanSatzkarte(symbol: "calendar", sign: Theme.Plan.sign, text: "Nach \(PlanText.number(answers.weeks)) Wochen schlägt dir die App den nächsten Plan vor.")
        }
    }
}

struct PlanGeraeteFrage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let next: () -> Void

    var body: some View {
        let answers = model.data.planDraft.answers, isLarge = typeSize.isAccessibilitySize
        PlanFrageSeite(number: 4, title: "Was hast du zur Hand?", detail: "Der Plan nimmt nur Übungen, die damit gehen.", isReady: answers.isComplete, next: next, button: "Plan erstellen") {
            places(answers.place, isLarge)
            if answers.place != .bodyOnly {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: isLarge ? 1 : 2), spacing: 10) {
                    ForEach(PlanAnswers.gear, id: \.self) { item in tile(item, isOn: answers.gear.contains(item)) }
                }
                .padding(.top, 6)
            }
        }
    }

    private func places(_ chosen: PlanPlace, _ isLarge: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            ForEach(PlanPlace.allCases) { place in
                let isOn = place == chosen
                Button { model.changePlanDraft { $0.answers.setPlace(place) } } label: {
                    Text.ganz(place.title, isNarrow: true).font(.subheadline.weight(.semibold)).foregroundStyle(isOn ? Theme.text : Theme.Fitness.soft)
                        .multilineTextAlignment(.center).padding(.horizontal, 6).tapArea(maxWidth: .infinity)
                        .background(isOn ? Theme.Fitness.button : .clear, in: .capsule).contentShape(.capsule)
                }
                .buttonStyle(.tap(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4).background(Theme.Plan.switchGround, in: shape)
    }

    private func tile(_ item: Equipment, isOn: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return Button { model.changePlanDraft { $0.answers.toggle(gear: item) } } label: {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(alignment: .top) {
                    GeraetZeichen(item, size: 28).foregroundStyle(isOn ? Theme.Fitness.tint : Theme.Fitness.mid)
                    Spacer(minLength: 0)
                    PlanPunkt(isOn: isOn)
                }
                Spacer(minLength: 0)
                Text.ganz(item.planName).font(.callout.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(isOn ? Theme.Plan.chosen : Theme.card, in: shape)
            .overlay { shape.strokeBorder(isOn ? Theme.selected : Theme.Fitness.rimSoft, lineWidth: isOn ? 2 : 1) }.contentShape(shape)
        }
        .buttonStyle(.card(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private extension Equipment {
    /// In der Mehrzahl, wo man davon mehrere hat.
    var planName: String { switch self { case .machine: "Maschinen"; case .band: "Bänder"; default: fitnessName } }
}
