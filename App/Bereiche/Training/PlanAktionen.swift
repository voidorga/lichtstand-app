import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

// Was sich mit einem Plan machen lässt, für jede Planseite dasselbe Menü mit denselben Rückfragen und Blättern.

extension AppModel {
    /// Der Plan mit Tag, Zustand und Training jeder Einheit.
    func planProgress(_ plan: TrainingPlan) -> PlanProgress {
        // Einmal nach Tagen geordnet: Ein Plan über ein Jahr ginge sonst jede Krafteinheit 364 Mal durch.
        let sessions = Dictionary(grouping: finishedSessions) { DayKey($0.start) }
        return PlanProgress(plan, today: day, minutes: { self.activeMinutes(of: $0) }) { day in trainingActivities(on: day, sessions: sessions[day] ?? []) }
    }

    func setPlan(_ plan: TrainingPlan, to status: TrainingPlan.Status) {
        var next = plan
        next.status = status
        savePlan(next, since: plan)
    }

    /// Startet einen Entwurf, setzt einen angehaltenen fort oder beginnt einen beendeten von vorn. Der bisher laufende pausiert dabei.
    func startPlan(_ plan: TrainingPlan) {
        switch plan.status {
        case .paused: resumePlan(plan)
        case .draft:
            var next = plan
            next.status = .active; next.start = max(plan.start, day.trainingMonday)
            savePlan(next, since: plan)
        case .finished: savePlan(plan.trainingCopy(start: day.trainingMonday, status: .active), since: nil)
        case .active: break
        }
    }

    /// Ändert eine Einheit und sichert ihren Plan.
    func changeUnit(_ id: UUID, in plan: TrainingPlan, _ change: (inout PlannedWorkout) -> Void) {
        var next = plan
        for w in next.weeks.indices { for u in next.weeks[w].indices where next.weeks[w][u].id == id { change(&next.weeks[w][u]) } }
        savePlan(next, since: plan)
    }
}

extension TrainingPlan {
    /// Lässt sich starten oder fortsetzen: ein Entwurf oder ein angehaltener mit Trainings darin.
    var canStart: Bool { (status == .draft || status == .paused) && !trainingUnits.isEmpty }
}

// MARK: Neuer Plan

/// Wie ein neuer Plan entsteht.
enum PlanWeg: String, Identifiable, CaseIterable {
    case assistant, template, own
    var id: String { rawValue }
}

/// Knopf mit den Wegen zu einem neuen Plan. Was davon aufgeht, zeigt `planWeg(_:)` an der Seite.
struct PlanNeuMenue<Title: View>: View {
    @Binding var way: PlanWeg?
    @ViewBuilder let title: () -> Title
    var body: some View {
        Menu {
            Button("Mit KI erstellen", systemImage: "sparkles") { way = .assistant }
            Button("Vorlage nehmen", systemImage: "list.bullet.rectangle") { way = .template }
            Button("Selbst bauen", systemImage: "pencil") { way = .own }
        } label: { title() }
    }
}

/// Beschriftung eines Knopfs mit Zeichen davor.
struct PlanKnopftext: View {
    let title: String
    var symbol: String?
    var body: some View {
        HStack(spacing: Theme.Space.s) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text.ganz(title)
        }
    }
}

extension View {
    /// Öffnet, was in `PlanNeuMenue` gewählt ist.
    func planWeg(_ way: Binding<PlanWeg?>) -> some View { modifier(PlanWegZiel(way: way)) }
}

private struct PlanWegZiel: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Binding var way: PlanWeg?
    @State private var new: TrainingPlan?

    func body(content: Content) -> some View {
        content
            .navigationDestination(isPresented: Binding(get: { way == .template }, set: { if !$0, way == .template { way = nil } })) { PlanVorlagenView { way = nil } }
            .sheet(item: $new) { plan in PlanEditor(plan: plan, isNew: true) }
            .onChange(of: way) { _, chosen in
                switch chosen {
                case .assistant: way = nil; router.ask(PlanFrage.new.question)
                case .own: way = nil; new = PlaeneView.empty()
                case .template, nil: break
                }
            }
    }
}

// MARK: Seite

/// Hält den Plan einer Seite. Wird er gelöscht, schließt sie genau einmal: gleich, wenn sie zu sehen ist, sonst beim Zurückkommen.
/// Bis sie zu ist, steht noch der letzte Stand da.
struct PlanHalter<Content: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let planID: UUID
    @ViewBuilder let content: (TrainingPlan) -> Content
    @State private var last: TrainingPlan?
    @State private var isVisible = false

    var body: some View {
        let plan = model.data.plans.first { $0.id == planID }
        Group {
            if let shown = plan ?? last { content(shown) } else {
                TrainingSeite { EmptyNote(symbol: "calendar", title: "Plan nicht gefunden", text: "Er wurde gelöscht.", actionTitle: "Zurück") { dismiss() } }.planGrund()
            }
        }
        .onAppear { isVisible = true; if let plan { last = plan } else { dismiss() } }
        .onDisappear { isVisible = false }
        .onChange(of: plan) { _, new in if let new { last = new } else if isVisible { dismiss() } }
    }
}

// MARK: Menü

enum PlanAktion { case edit, askAI, move, pause, change, finish, delete }

/// „…“ oben rechts auf den Planseiten.
struct PlanMenue: View {
    @Environment(AppModel.self) private var model
    let plan: TrainingPlan, progress: PlanProgress
    @Binding var action: PlanAktion?

    var body: some View {
        let isLocked = model.isWaiting(plan), isRunning = plan.status == .active
        Menu {
            Section {
                Button("Plan bearbeiten", systemImage: "pencil") { action = .edit }
                if isRunning { Button("Mit KI ändern", systemImage: "sparkles") { action = .askAI } }
                if plan.movableStart(progress, today: model.day) != nil { Button("Startdatum ändern", systemImage: "calendar") { action = .move }.disabled(isLocked) }
            }
            if isRunning || plan.status == .paused {
                Section {
                    if isRunning { Button("Pausieren", systemImage: "pause") { action = .pause }.disabled(isLocked) }
                    if isRunning { Button("Plan wechseln", systemImage: "arrow.left.arrow.right") { action = .change }.disabled(isLocked) }
                    Button("Plan beenden", systemImage: "flag") { action = .finish }.disabled(isLocked)
                }
            }
            Section { Button("Plan löschen", systemImage: "trash", role: .destructive) { action = .delete } }
        } label: { Image(systemName: "ellipsis") }
        .accessibilityLabel("Plan ändern")
    }
}

extension TrainingPlan {
    /// Die Woche, ab der „Startdatum ändern“ verschiebt. `nil`: Es gibt nichts zu verschieben.
    func movableStart(_ progress: PlanProgress, today: DayKey) -> Int? {
        switch status {
        case .draft: trainingUnits.isEmpty ? nil : 0
        case .active: movableWeek(on: today, completed: progress.completed)
        case .paused, .finished: nil
        }
    }
}

extension View {
    /// Rückfragen und Blätter zu `PlanMenue`. Ist der Plan gelöscht, schließt `PlanHalter` die Seite.
    func planAktionen(_ plan: TrainingPlan, _ progress: PlanProgress, action: Binding<PlanAktion?>, way: Binding<PlanWeg?>) -> some View {
        modifier(PlanAktionen(plan: plan, progress: progress, action: action, way: way))
    }
}

private struct PlanAktionen: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    let plan: TrainingPlan, progress: PlanProgress
    @Binding var action: PlanAktion?
    @Binding var way: PlanWeg?
    /// Im Blatt „Plan wechseln“ gewählt. Öffnet erst, wenn es zu ist.
    @State private var wantedWay: PlanWeg?

    private func shows(_ wanted: PlanAktion) -> Binding<Bool> { Binding(get: { action == wanted }, set: { if !$0, action == wanted { action = nil } }) }

    func body(content: Content) -> some View {
        content
            .onChange(of: action) { _, chosen in
                switch chosen {
                case .pause: action = nil; model.setPlan(plan, to: .paused)
                case .askAI: action = nil; router.ask(PlanFrage.change.question)
                case .edit, .move, .change, .finish, .delete, nil: break
                }
            }
            .sheet(isPresented: shows(.edit)) { PlanEditor(plan: plan, isNew: false) }
            .sheet(isPresented: shows(.move)) { PlanStartBlatt(plan: plan, progress: progress) }
            .sheet(isPresented: shows(.change), onDismiss: { way = wantedWay; wantedWay = nil }) { PlanWechselBlatt(current: plan, way: $wantedWay) }
            .rueckfrage("Plan beenden?", isPresented: shows(.finish)) {
                Button("Plan beenden", role: .destructive) { model.setPlan(plan, to: .finished) }
                if plan.status == .active { Button("Lieber pausieren") { model.setPlan(plan, to: .paused) } }
                Button("Abbrechen", role: .cancel) { action = nil }
            } message: { Text(["Die geplanten Trainings verschwinden aus dem Kalender.", kept].compactMap { $0 }.joined(separator: " ")) }
            .rueckfrage("Plan löschen?", isPresented: shows(.delete)) {
                Button("Plan löschen", role: .destructive) { model.update(\.plans, recompute: false) { $0.removeAll { $0.id == plan.id } } }
                Button("Abbrechen", role: .cancel) { action = nil }
            } message: { Text("Der Plan und seine geplanten Trainings verschwinden ganz. Deine erledigten Trainings bleiben im Verlauf.") }
    }

    private var kept: String? {
        switch progress.done {
        case 0: nil
        case 1: "Dein erledigtes Training bleibt im Verlauf."
        case let n: "Deine \(PlanText.number(n)) erledigten Trainings bleiben im Verlauf."
        }
    }
}

// MARK: Blätter

/// Ein anderer Plan übernimmt, der laufende pausiert.
struct PlanWechselBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let current: TrainingPlan
    @Binding var way: PlanWeg?
    @State private var chosen: UUID?

    private var others: [TrainingPlan] { model.data.plans.filter { $0.id != current.id && $0.canStart } }
    private var target: TrainingPlan? { others.first { $0.id == chosen } ?? others.first }

    var body: some View {
        CompactSheet("Plan wechseln", look: .fitness) {
            Text.ganz("„\(current.name)“ wird pausiert. Du kannst später dort weitermachen.").font(.subheadline).foregroundStyle(Theme.Fitness.mid)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xs).frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 9) {
                ForEach(others) { plan in
                    PlanWahl(plan.name, detail: detail(plan), isOn: plan.id == target?.id) { chosen = plan.id } sign: {
                        if plan.status == .paused { PlanMarke(symbol: "pause.fill", sign: Theme.Fitness.bright, fill: Theme.Fitness.knob, size: 40) } else {
                            PlanZeichen(kind: plan.trainingMainKind, size: 24).foregroundStyle(Theme.Plan.sign).frame(width: 40, height: 40).background(Theme.Plan.sign.opacity(0.15), in: .circle)
                        }
                    }
                }
                PlanNeuMenue(way: Binding(get: { way }, set: { way = $0; dismiss() })) {
                    HStack(spacing: Theme.Space.m) {
                        Image(systemName: "plus").frame(width: 40).accessibilityHidden(true)
                        Text.ganz("Neuen Plan erstellen").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.Space.l).tapArea(maxWidth: .infinity, alignment: .leading).frame(minHeight: 58)
                    .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.Plan.dashed, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
                    .contentShape(.rect)
                }
                .buttonStyle(.tap)
            }
        } actions: {
            if let target {
                Button(ganz: "Zu „\(target.name)“ wechseln") { model.startPlan(target); dismiss() }.buttonStyle(.fitness).disabled(model.isWaiting(target))
            }
        }
    }

    private func detail(_ plan: TrainingPlan) -> String {
        guard plan.status == .paused, let number = plan.weekNumber(plan.trainingResumeWeek) else { return PlanWorte.size(plan) }
        return "Pausiert in Woche \(number) von \(plan.trainingWeeks)"
    }
}

/// Verschiebt alles, was noch offen ist. Ein Plan beginnt immer an einem Montag, ein anderer Tag meint deshalb dessen Woche.
struct PlanStartBlatt: View {
    private enum Wahl { case now, later, other }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: TrainingPlan, progress: PlanProgress
    @State private var choice = Wahl.later
    @State private var picked: DayKey?

    private var week: Int { plan.movableStart(progress, today: model.day) ?? 0 }
    private var monday: DayKey { plan.start.adding(week * 7) }
    /// Eine Woche später als geplant. Liegt der Beginn eines Entwurfs schon zurück, ist es die nächste Woche.
    private var later: DayKey { max(monday, model.day.trainingMonday).adding(7) }
    private var chosen: DayKey { max(picked ?? monday, earliest) }
    private var target: DayKey {
        switch choice { case .now: monday; case .later: later; case .other: chosen.trainingMonday }
    }
    private func moved(to day: DayKey) -> TrainingPlan { plan.moving(week: week, to: day, completed: progress.completed) }

    var body: some View {
        CompactSheet("Startdatum ändern", look: .fitness) {
            Text.ganz("Erledigte Trainings behalten ihren Tag. Alle offenen Wochen rücken mit.").font(.subheadline).foregroundStyle(Theme.Fitness.mid)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xs).frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 9) {
                PlanWahl("Mo. \(TrainingText.longDate(plan.start.start()))", detail: "So läuft der Plan jetzt", isOn: choice == .now) { choice = .now }
                PlanWahl(monday < model.day.trainingMonday ? "Nächste Woche" : "Eine Woche später", detail: detail(later), isOn: choice == .later) { choice = .later }
                PlanWahl("Anderer Tag", detail: picked.map { detail($0.trainingMonday) } ?? "Im Kalender aussuchen", isOn: choice == .other) { choice = .other }
                if choice == .other { PlanKalender(day: Binding(get: { chosen }, set: { picked = $0 }), range: earliest...max(monday, earliest).adding(26 * 7)) }
            }
        } actions: {
            Button(ganz: "Plan verschieben") { model.savePlan(moved(to: target), since: plan); dismiss() }.buttonStyle(.fitness).disabled(target == monday || model.isWaiting(plan))
        }
    }

    private var earliest: DayKey { plan.earliestStart(ofWeek: week, on: model.day) }

    /// „Woche 3 ab 4. Januar, Ende 14. Februar“
    private func detail(_ day: DayKey) -> String {
        "Woche \(plan.weekNumber(week) ?? 1) ab \(PlanWorte.longDay(day)), Ende \(PlanWorte.longDay(moved(to: day).lastDay))"
    }
}

/// Kalender zum Aussuchen eines Tages.
struct PlanKalender: View {
    @Binding var day: DayKey
    let range: ClosedRange<DayKey>
    var body: some View {
        DatePicker("Tag", selection: Binding(get: { min(max(day, range.lowerBound), range.upperBound).start() }, set: { day = DayKey($0) }), in: range.lowerBound.start()...range.upperBound.start(), displayedComponents: .date)
            .datePickerStyle(.graphical).labelsHidden().environment(\.locale, TrainingText.german).tint(Theme.Plan.sign)
            .padding(.horizontal, Theme.Space.s).background(Theme.Fitness.card, in: .rect(cornerRadius: 22, style: .continuous))
    }
}

/// Legt eine Einheit auf einen anderen Tag des Plans.
struct PlanTagBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: TrainingPlan, unit: PlannedWorkout, day: DayKey, range: ClosedRange<DayKey>
    @State private var picked: DayKey?
    /// Verpasstes liegt vor dem Bereich, dafür ist heute schon gewählt.
    private var chosen: DayKey { min(max(picked ?? day, range.lowerBound), range.upperBound) }

    var body: some View {
        CompactSheet("Tag verschieben", subtitle: unit.title, look: .fitness) {
            PlanKalender(day: Binding(get: { chosen }, set: { picked = $0 }), range: range)
        } actions: {
            Button(ganz: "Verschieben") { model.savePlan(plan.moving(unit: unit.id, to: chosen), since: plan); dismiss() }
                .buttonStyle(.fitness).disabled(chosen == day || model.isWaiting(plan))
        }
    }
}

/// Eine andere Routine nur für diese Einheit.
struct PlanRoutineBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: TrainingPlan, unit: PlannedWorkout

    var body: some View {
        CompactSheet("Routine nehmen", subtitle: unit.title, look: .fitness) {
            VStack(spacing: 9) {
                ForEach(model.data.routines) { routine in
                    PlanWahl(routine.name, detail: TrainingText.joined(PlanWorte.amount(routine)), isOn: routine.id == unit.routineID) { take(routine) }
                }
            }
        }
    }

    /// Hieß die Einheit wie ihre alte Routine, heißt sie jetzt wie die neue.
    private func take(_ routine: Routine) {
        let old = model.data.routines.first { $0.id == unit.routineID }?.name
        model.changeUnit(unit.id, in: plan) { unit in
            if unit.title == old || unit.title.isEmpty { unit.title = routine.name; unit.textsFromAI = routine.textsFromAI }
            unit.routineID = routine.id
        }
        dismiss()
    }
}
