import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alle Trainings nach Wochen, das neueste zuerst. Mit `only` nur diese, etwa die mit Fotos.
struct TrainingVerlauf: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow
    /// Dann steht die Seite in einem Blatt: Nachtragen und Kalender gehören zur Startseite dahinter.
    var only: Set<UUID>?
    @State private var chosen = TrainingFilter.all
    /// Tag, mit dem der Kalender von hier aufgeht.
    @State private var day = DayKey.today
    @State private var page: StartZiel?

    var body: some View {
        let history = self.history, options = self.options(history), filter = options.contains { $0.value == chosen } ? chosen : .all
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text.ganz(only == nil ? "Trainings" : "Trainings mit Fotos").massSchrift(30, .semibold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader).padding(.horizontal, 2).padding(.bottom, options.isEmpty ? 0 : Theme.Space.s)
                if history.isEmpty {
                    if only == nil { empty } else { Text.ganz("Hier gibt es keine Fotos mehr.").massSchrift(15).foregroundStyle(Theme.Fitness.mid).padding(.horizontal, 2).padding(.top, Theme.Space.s) }
                } else {
                    if !options.isEmpty { AuswertungFilter(name: "Sportart", options: options, selection: Binding(get: { filter }, set: { chosen = $0 })) }
                    ForEach(TrainingWeek.make(history, filter: filter) { model.activeMinutes(of: $0) }) { week in section(week) }
                }
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden().trainingScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if only == nil {
                ToolbarItem(placement: .topBarTrailing) { Button("Training nachtragen", systemImage: "plus") { Haptic.tap.play(); backfill() } }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) { Button("Kalender", systemImage: "calendar") { Haptic.tap.play(); page = .calendar } }
            }
        }
        .navigationDestination(item: $page) { page in
            if only != nil, case .workout(let workout) = page { TrainingDetailView(workout: workout, isAfterTraining: true) } else { StartZielSeite(target: page, day: $day) }
        }
        .onChange(of: model.day) { old, new in day = day.following(from: old, to: new) }
    }

    private var history: [Workout] {
        guard let only else { return model.trainingHistory }
        return model.trainingHistory.filter { workout in model.strengthSession(for: workout).map { only.contains($0.id) } ?? false }
    }

    private func backfill() { flow.entry = TrainingEintragVorgabe(day: model.day) }

    /// Nur wo beides vorkommt, gibt es etwas zu filtern.
    private func options(_ history: [Workout]) -> [(value: TrainingFilter, name: String)] {
        guard history.contains(where: { TrainingFilter.strength.includes($0.kind) }), history.contains(where: { TrainingFilter.endurance.includes($0.kind) }) else { return [] }
        return [(value: .all, name: "Alle"), (value: .strength, name: "Kraft"), (value: .endurance, name: "Ausdauer")]
    }

    private func section(_ week: TrainingWeek) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text.ganz(week.title(today: model.day)).massSchrift(17, .semibold).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                Text.ganz(TrainingText.joined([PlanWorte.trainings(week.workouts.count), AuswertungText.duration(week.minutes)])).massSchrift(13).foregroundStyle(Theme.Fitness.soft).multilineTextAlignment(.trailing)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 2).padding(.top, 20).padding(.bottom, 1)
            ForEach(week.workouts) { workout in
                Button { page = .workout(workout) } label: { row(workout) }.buttonStyle(.card).accessibilityIdentifier("training-eintrag")
            }
        }
    }

    private func row(_ workout: Workout) -> some View {
        let isToday = DayKey(workout.start) == model.day
        return HStack(spacing: Theme.Space.s) {
            ZeichenReihe(alignment: .center, spacing: 13) { PlanKreis(kind: workout.kind, look: .done, size: 44) } content: {
                VStack(alignment: .leading, spacing: 0) {
                    Text.ganz(TrainingText.joined([isToday ? "Heute" : AuswertungText.day(workout.start), Format.time(workout.start)])).massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                    Text.ganz(workout.title ?? workout.kind.name).massSchrift(16, .semibold).foregroundStyle(Theme.text)
                    Text.ganz(TrainingText.joined(model.trainingLine(workout))).massSchrift(13).foregroundStyle(Theme.Fitness.mid)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            FitnessPfeil()
        }
        .frame(minHeight: 58).fitnessKarte(vertical: 11).accessibilityElement(children: .combine)
    }

    private var empty: some View {
        FitnessLeer("Noch kein Training", "Nach dem ersten steht es hier, mit Sätzen und Puls.", isDashed: true) {
            GeraetZeichen(.barbell, size: 43)
        } actions: {
            FitnessKnopf("Training starten") { flow.startFree(model) }.frame(maxWidth: 260)
            FitnessLink("Früheres Training nachtragen") { backfill() }
        }
        .padding(.top, 72)
    }
}
