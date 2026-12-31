import LichtstandKit
import LichtstandUI
import SwiftUI
import WatchKit

/// Auswahl: die Einheit von heute, die Routinen und ein freies Training. Darunter, nach einer Drehung, jede andere Sportart.
struct TrainingPage: View {
    @Environment(WatchModel.self) private var model
    @Environment(TrainingRunner.self) private var runner
    @State private var list: ChoiceList?

    enum ChoiceList: String, Identifiable { case routines, sports; var id: String { rawValue } }

    private var routines: [Routine] { (model.state?.routines ?? []).filter { !$0.blocks.isEmpty } }
    private var planned: PlannedStrength? { model.state?.plannedToday.flatMap { $0.day == model.today ? $0 : nil } }

    var body: some View {
        NavigationStack {
            UhrRollseite {
                VStack(spacing: 7) {
                    if let planned { today(planned) }
                    row("Routinen", routines.isEmpty ? "Noch keine" : "\(routines.count) gespeichert", "list.bullet") { present(.routines) }
                    row("Freies Training", "Ohne Routine", "plus") { start(.freeStrength) }
                    row("Andere Sportart", "Laufen, Rad, Ball", "figure.run") { present(.sports) }
                }.pageInset()
                #if DEBUG
                .modifier(Textwache())
                #endif
            }
            .containerBackground(for: .navigation) { NightGlow(color: Theme.strength) }
        }
        .overlay { UhrKopf(content: .word("Training", Theme.Fitness.tintText)) }
        .sheet(item: $list) { ChoiceSheet(list: $0, routines: routines, planned: planned) }
    }

    private func present(_ target: ChoiceList) { WKInterfaceDevice.current().play(.click); list = target }
    private func start(_ choice: TrainingChoice) { Task { await runner.start(choice) } }

    /// Der Plan nennt den Namen, die Routine die Übungen. Fehlt sie auf der Uhr, beginnt die Einheit ohne Übungen.
    private func today(_ planned: PlannedStrength) -> some View {
        let routine = planned.routineID.flatMap { id in routines.first { $0.id == id } }
        return Button { start(.strength(routine, title: planned.title, plan: planned)) } label: {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 0) {
                    Text.ganz("Heute dran").font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.Fitness.tintText).lineLimit(1).minimumScaleFactor(0.7)
                    UhrName(planned.title)
                    if let routine { Text.ganz(Self.count(routine)).font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.onAccent)
                    .frame(width: 34, height: 34).background(Theme.strength, in: .circle).accessibilityHidden(true)
            }
            .padding(.horizontal, 11).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.Uhr.today, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.Uhr.todayRim, lineWidth: 1) }
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(UhrPillenStil())
        .accessibilityHint("Startet das Training")
    }

    static func count(_ routine: Routine) -> String { routine.blocks.count == 1 ? "1 Übung" : "\(routine.blocks.count) Übungen" }

    private func row(_ title: String, _ detail: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.strength).frame(width: 20).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text.ganz(title).font(.system(.callout, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Text.ganz(detail).font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.Uhr.field, in: .rect(cornerRadius: 20, style: .continuous))
            .contentShape(.rect(cornerRadius: 20))
        }.buttonStyle(UhrPillenStil())
    }
}

private struct ChoiceSheet: View {
    let list: TrainingPage.ChoiceList, routines: [Routine], planned: PlannedStrength?
    @Environment(TrainingRunner.self) private var runner
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                switch list {
                case .routines: ownRoutines
                case .sports:
                    group("Ausdauer", TrainingChoice.endurance)
                    group("Ballsport", TrainingChoice.ball)
                    group("Weitere", TrainingChoice.more)
                }
            }
            .navigationTitle(list == .routines ? "Routinen" : "Sportart")
        }
    }

    private func start(_ choice: TrainingChoice) {
        dismiss()
        Task { await runner.start(choice) }
    }

    @ViewBuilder private var ownRoutines: some View {
        ForEach(routines) { routine in
            // Steht genau diese Routine heute im Plan, hakt das Training dort ihre Einheit ab.
            row(.strength(routine, title: routine.name, plan: planned.flatMap { $0.routineID == routine.id ? $0 : nil }), detail: TrainingPage.count(routine))
        }
        if routines.isEmpty {
            Text.ganz("Routinen legst du am iPhone unter Fitness an. Sie erscheinen danach hier.")
                .font(.footnote).foregroundStyle(Theme.textSoft).listRowBackground(Color.clear)
        }
    }

    private func group(_ title: String, _ choices: [TrainingChoice]) -> some View {
        Section { ForEach(choices) { row($0) } } header: { Text.ganz(title) }
    }

    private func row(_ choice: TrainingChoice, detail: String? = nil) -> some View {
        Button { start(choice) } label: {
            HStack(spacing: Theme.Space.s) {
                SportIcon(choice.symbol, color: choice.kind.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(choice.title).foregroundStyle(Theme.text)
                    if let detail { Text.ganz(detail).font(.caption2).foregroundStyle(Theme.textSoft) }
                }
            }.frame(minHeight: 44)
        }
    }
}
