import LichtstandKit
import LichtstandUI
import SwiftUI

/// Muskeln: wie erholt sie sind und wie viele Sätze sie in 30 Tagen bekommen haben.
struct TrainingMuskelnView: View {
    enum Ansicht: Hashable { case recovery, sets }

    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page: Ansicht

    init(page: Ansicht = .recovery) { _page = State(initialValue: page) }

    var body: some View {
        AuswertungSeite {
            AuswertungSchalter(name: "Ansicht", options: [(.recovery, "Erholung"), (.sets, "Sätze")], selection: $page).padding(.bottom, 14)
            if let status = model.output.analysis?.muscles {
                switch page { case .recovery: recovery(status); case .sets: sets(status) }
            } else { empty }
        }
        .navigationTitle("Muskeln")
    }

    private func percent(_ value: Double) -> String { Format.percent(value) }

    // MARK: Erholung

    @ViewBuilder private func recovery(_ status: MuscleStatus) -> some View {
        let byGroup = Dictionary(uniqueKeysWithValues: status.recovery.map { ($0.group, $0) })
        VStack(spacing: 10) {
            AuswertungKoerper(name: "Muskelerholung") { group in byGroup[group].map { $0.isReady ? Theme.Analysis.ready : Theme.Analysis.waiting } }
                spoken: { group in byGroup[group].map { "\(percent($0.freshness)), \($0.isReady ? "bereit" : "braucht noch Zeit")" } }
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 20))
            layout { legend("Bereit", Theme.Analysis.ready); legend("Braucht noch Zeit", Theme.Analysis.waiting) }.frame(maxWidth: .infinity).accessibilityHidden(true)
        }
        .padding(.vertical, 14).padding(.horizontal, 12).fitnessCard(padding: 0)
        AuswertungSatz(status.recoveryText(planned: planned, now: model.clock)).padding(.top, 12).padding(.bottom, 10)
        list {
            let waiting = status.recovery.filter { !$0.isReady }
            group("Braucht noch Zeit", waiting, Theme.Analysis.waiting, top: 4)
            group("Bereit", status.recovery.filter { $0.isReady }, Theme.Analysis.ready, top: waiting.isEmpty ? 4 : 12)
        }
    }

    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 7) { Circle().fill(color).frame(width: 10, height: 10); Text.ganz(name).massSchrift(13).foregroundStyle(Theme.Fitness.bright) }
    }

    @ViewBuilder private func group(_ title: String, _ items: [MuscleStatus.Recovery], _ color: Color, top: CGFloat) -> some View {
        if !items.isEmpty {
            Text.ganz(title).massSchrift(13, .semibold).foregroundStyle(Theme.Fitness.soft).accessibilityAddTraits(.isHeader).padding(.top, top).padding(.bottom, 2)
            ForEach(items) { item in row(item.group, share: item.freshness, value: percent(item.freshness), color: color, tint: color) }
        }
    }

    /// Das Krafttraining, das heute im Plan noch offen ist, mit den Übungen seiner Routine.
    private var planned: (name: String, exercises: [Exercise])? {
        let done = model.completedUnits(on: model.day)
        guard let unit = model.plannedUnits(on: model.day).first(where: { $0.kind.isStrength && !done.contains($0.id) }),
              let routine = model.data.routines.first(where: { $0.id == unit.routineID }) else { return nil }
        return (unit.title, routine.blocks.compactMap { model.exercise($0.exerciseID) })
    }

    // MARK: Sätze

    @ViewBuilder private func sets(_ status: MuscleStatus) -> some View {
        let byGroup = Dictionary(uniqueKeysWithValues: status.sets.map { ($0.group, $0) })
        VStack(spacing: 8) {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 5))
            layout {
                Text.ganz(Format.number(Double(status.totalSets))).massSchrift(26, .semibold).foregroundStyle(Theme.text)
                Text.ganz(status.totalSets == 1 ? "Satz" : "Sätze").massSchrift(15).foregroundStyle(Theme.Fitness.mid)
                Text.ganz("\(MuscleStatus.setDays) Tage").massSchrift(13).foregroundStyle(Theme.Fitness.soft).frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
            }
            .padding(.horizontal, 6).accessibilityElement(children: .combine)
            AuswertungKoerper(name: "Sätze je Muskel") { group in byGroup[group].flatMap { tone($0.amount) } } spoken: { group in byGroup[group].map { TrainingText.count($0.count, "Satz", "Sätze") } }
        }
        .padding(.vertical, 14).padding(.horizontal, 12).fitnessCard(padding: 0)
        AuswertungSatz(status.setsText).padding(.top, 12).padding(.bottom, 10)
        list {
            ForEach(status.sets) { item in
                row(item.group, share: item.share, value: TrainingText.count(item.count, "Satz", "Sätze"), color: tone(item.amount) ?? Theme.Analysis.low, tint: tone(item.amount))
            }
        }
    }

    /// Mehr Sätze, kräftigere Farbe. Ohne Sätze bleibt der Muskel grau.
    private func tone(_ amount: MuscleStatus.Amount) -> Color? {
        switch amount { case .none: nil; case .low: Theme.Analysis.low; case .middle: Theme.Analysis.middle; case .high: Theme.Analysis.high }
    }

    // MARK: Liste

    private func list<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) { rows() }.padding(.vertical, page == .sets ? 8 : 12).padding(.horizontal, Theme.Space.l).fitnessCard(padding: 0)
    }

    @ViewBuilder private func row(_ group: MuscleGroup, share: Double, value: String, color: Color, tint: Color?) -> some View {
        let picture = AuswertungMuskelbild(group: group, color: tint), bar = AuswertungAnteil(share: share, color: color, height: 6, ground: Theme.Fitness.line)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    picture
                    Text.ganz(group.name).foregroundStyle(Theme.text)
                    bar
                    Text.ganz(value).foregroundStyle(Theme.text)
                }
                .padding(.vertical, Theme.Space.s)
            } else {
                HStack(spacing: Theme.Space.m) {
                    picture
                    Text.ganz(group.name).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
                    bar.frame(width: 86)
                    Text(value).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.text).frame(width: 66, alignment: .trailing)
                }
            }
        }
        .massSchrift(15, .semibold).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(group.name).accessibilityValue(value)
    }

    // MARK: Leer

    private var empty: some View {
        VStack(spacing: 24) {
            AuswertungKoerper(name: "Noch ohne Werte").padding(.vertical, 14).padding(.horizontal, 12).fitnessCard(padding: 0)
            AuswertungLeer(title: "Noch keine Muskeln trainiert", text: "Nach dem ersten Krafttraining färben sich hier die Muskeln, die noch Zeit brauchen.",
                           main: ("Training starten", { flow.startFree(model) }),
                           second: ("Früheres Training nachtragen", { flow.entry = TrainingEintragVorgabe(kind: .strength, day: model.day) })) { EmptyView() }
        }
    }
}
