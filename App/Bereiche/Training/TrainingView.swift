import LichtstandKit
import LichtstandUI
import SwiftUI

/// Startseite des Bereichs Fitness. Welche Abschnitte in welcher Reihenfolge stehen, wählt die Person unter „Fitness bearbeiten“.
struct TrainingView: View {
    @Environment(AppModel.self) private var model
    private let flow = TrainingAblauf.shared
    @State private var day = DayKey.today
    @State private var page: StartZiel?
    @State private var way: PlanWeg?
    @State private var isEditing = false

    var body: some View {
        @Bindable var flow = flow
        return NavigationStack {
            TrainingSeite { content }
                .refreshable { await model.refresh(); Kartenvorrat.shared.refresh(model, isPulled: true) }
                .trainingScreen()
                .shownPage(.training)
                .navigationBarTitleDisplayMode(.inline)
                .modifier(TitelNachDemRollen(title: "Fitness", distance: 40))
                .toolbar { bar }
                .navigationDestination(item: $page) { page in StartZielSeite(target: page, day: $day) }
                .planWeg($way)
        }
        .environment(flow)
        .sheet(item: $flow.entry) { preset in TrainingEintragenView(vorgabe: preset) }
        .sheet(isPresented: $isEditing) { FitnessBearbeiten(home: model.data.settings.fitness) }
        .onChange(of: model.day) { old, new in day = day.following(from: old, to: new) }
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { Button("Kalender", systemImage: "calendar") { Haptic.tap.play(); page = .calendar } }
        ToolbarItem(placement: .topBarTrailing) {
            MehrMenu {
                Button("Alle Trainings", systemImage: "list.bullet") { Haptic.tap.play(); page = .history }
                Button("Trainingspläne", systemImage: "flag") { Haptic.tap.play(); page = .allPlans }
                Button("Routinen", systemImage: "dumbbell") { Haptic.tap.play(); page = .routines }
                Button("Übungen", systemImage: "magnifyingglass") { Haptic.tap.play(); page = .exercises }
                Divider()
                Button("Fitness bearbeiten", systemImage: "line.3.horizontal.decrease") { Haptic.tap.play(); isEditing = true }
            }
        }
    }

    // MARK: Inhalt

    @ViewBuilder private var content: some View {
        let sections = model.data.settings.fitness.shown, showsDay = self.showsDay
        VStack(spacing: Theme.Space.s) {
            Text.ganz("Fitness").massSchrift(24, .semibold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            StartTage(day: $day)
        }
        .frame(maxWidth: .infinity)
        LoadFailureNote()
        if model.needsHealthAccess, !model.hasFailed { StartHealthHinweis() }
        FremdeKarten(areas: [.training])
        HinweisStapel(items: Kartenvorrat.shared.items(model.trainingBriefings(on: day), on: .fitness, day: day, model), isPlain: true).id(day)
        // Der Tag steht gleich nach dem Plan, solange der oben steht, sonst vor allem anderen.
        if showsDay, sections.first != .plans { StartAktivitaet(day: day) { page = $0 } }
        if !showsDay, !sections.contains(.routines), !model.trainingHistory.isEmpty { StartLetzte { page = $0 } }
        ForEach(sections) { section in
            part(section, after: previous(of: section, in: sections))
            if section == .plans, showsDay, sections.first == .plans { StartAktivitaet(day: day) { page = $0 } }
            if section == .routines, !showsDay, !model.trainingHistory.isEmpty { StartLetzte { page = $0 } }
        }
        VStack(spacing: 20) {
            Rectangle().fill(Theme.Plan.tick).frame(height: 1).padding(.horizontal, 4).accessibilityHidden(true)
            Button { isEditing = true } label: { Text.ganz("Fitness bearbeiten") }.buttonStyle(.fitness(.second))
        }
        .padding(.top, 6)
    }

    private func previous(of section: FitnessSection, in sections: [FitnessSection]) -> FitnessSection? {
        guard let place = sections.firstIndex(of: section), place > 0 else { return nil }
        return sections[place - 1]
    }

    @ViewBuilder private func part(_ section: FitnessSection, after previous: FitnessSection?) -> some View {
        switch section {
        case .plans: StartPlan(day: day, way: $way) { page = $0 }
        case .routines: StartRoutinen { page = $0 }
        case .load: StartBelastung { page = $0 }
        case .endurance: StartAusdauer(open: { page = $0 }, edit: { isEditing = true })
        case .strength: StartKraft(open: { page = $0 }, edit: { isEditing = true })
        // Unter dem Krafttraining gehört die Karte dazu und rückt an die Kacheln heran.
        case .muscles: StartMuskeln { page = $0 }.padding(.top, previous == .strength ? -7 : 8)
        }
    }

    /// Ohne Plan und ohne Training sagt der heutige Tag nichts, dann stehen die letzten Trainings da.
    private var showsDay: Bool {
        day != .today || model.activePlan != nil || !model.trainingActivities(on: day).isEmpty || StartTagesliste.running(on: day, model, flow) != nil
    }
}

/// Eigene Trainings gehen auch ohne Apple Health, die der Uhr nicht.
private struct StartHealthHinweis: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Button { Task { await model.requestHealthAccess() } } label: {
            TrainingZeile(symbol: "heart.fill", title: "Zugriff erlauben", detail: "Dann erscheinen hier auch die Trainings deiner Uhr.") { TrainingPfeil() }.glassCard()
        }
        .buttonStyle(.card)
    }
}
