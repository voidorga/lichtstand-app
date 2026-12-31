import LichtstandKit
import LichtstandUI
import SwiftUI

/// Name, Umfang und jede Woche eines Plans, den es noch nicht gibt. `open`: Was ein Tipp auf ein Training tut. Ohne: nur zum Ansehen.
struct PlanVorschau<Bar: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let build: PlanBuild, word: String
    var open: ((PlannedWorkout, Int) -> Void)?
    @ViewBuilder let bar: () -> Bar
    @State private var opened: Set<Int> = [0]

    var body: some View {
        ScrollView {
            VStack(spacing: 11) {
                VStack(spacing: Theme.Space.m) {
                    Text.ganz(build.plan.shownName).planSchrift(26, relativeTo: .title).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    facts
                }
                .frame(maxWidth: .infinity).padding(.bottom, 7)
                PlanWartet(plan: build.plan)
                ForEach(build.plan.weeks.indices, id: \.self) { week in card(week) }
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.xs).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden()
        .untenFest(bar(), margins: planRand, spacing: 9) { _ in }
        .planGrund(Theme.Plan.draft, reach: 0.26)
        .toolbar { ToolbarItem(placement: .principal) { Text.ganz(word).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Plan.word) } }
    }

    private var facts: some View {
        let words = [PlanWorte.weeks(build.plan.weeks.count), PlanWorte.days(build.plan), build.usualMinutes.map { "rund \($0) min" }].compactMap { $0 }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.s) { ForEach(words, id: \.self, content: fact) }
            VStack(spacing: Theme.Space.s) { ForEach(words, id: \.self, content: fact) }
        }
    }
    private func fact(_ text: String) -> some View {
        Text.ganz(text).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.center).padding(.horizontal, 13).padding(.vertical, 6).frame(minHeight: 30).background(Theme.Fitness.chip, in: .capsule)
    }

    // MARK: Wochen

    private func card(_ week: Int) -> some View {
        let isOpen = opened.contains(week), name = PlanText.week(week, of: build.plan), detail = summary(week)
        return VStack(spacing: 0) {
            Button { withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { if isOpen { opened.remove(week) } else { opened.insert(week) } } } label: {
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text.ganz(name).font(.headline).foregroundStyle(Theme.text)
                        Text.ganz(detail).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.Fitness.soft).frame(width: 17)
                }
                .padding(Theme.Space.l).contentShape(.rect)
            }
            .buttonStyle(.tap).accessibilityLabel("\(name), \(detail)").accessibilityValue(isOpen ? "Aufgeklappt" : "Zugeklappt")
            if isOpen { ForEach(1...7, id: \.self) { day in rows(day, week) }.transition(.opacity) }
        }
        .planKarte()
    }

    /// „4 Trainings · 3h 30min · 54 Sätze“, gleiche Wochen nur mit einem Verweis.
    private func summary(_ week: Int) -> String {
        let units = build.plan.weeks[week]
        guard !units.isEmpty else { return "Kein Training" }
        if let twin = build.twin(of: week) { return "Wie \(PlanText.week(twin, of: build.plan))" }
        let sets = units.compactMap { build.routine($0.routineID, saved: model.data.routines) }.flatMap(\.blocks).reduce(0) { $0 + $1.sets.count }
        return TrainingText.joined([PlanWorte.trainings(units.count), PlanText.time(Double(units.reduce(0) { $0 + $1.targetMinutes }))] + (sets > 0 ? [TrainingText.count(sets, "Satz", "Sätze")] : []))
    }

    @ViewBuilder private func rows(_ day: Int, _ week: Int) -> some View {
        let units = build.plan.weeks[week].filter { $0.weekday == day }
        if units.isEmpty { PlanRuheZeile(date: TrainingText.weekday(day)) }
        ForEach(units) { unit in
            Group {
                if let open { Button { open(unit, week) } label: { HStack(spacing: Theme.Space.m) { row(unit); FitnessPfeil() } }.buttonStyle(.tap) } else { row(unit).accessibilityElement(children: .combine) }
            }
            .modifier(PlanZeilenRand())
        }
    }

    private func row(_ unit: PlannedWorkout) -> some View {
        PlanZeile { PlanKreis(kind: unit.kind, look: .open) } lines: {
            Text.ganz(TrainingText.weekday(unit.weekday)).font(.footnote).foregroundStyle(Theme.Fitness.soft)
            Text.ganz(unit.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            Text.ganz(build.detail(unit, saved: model.data.routines)).font(.footnote).foregroundStyle(Theme.Fitness.soft)
        }
    }
}

extension PlanBuild {
    /// „4 Übungen · 13 Sätze“, ohne Routine die Dauer.
    func detail(_ unit: PlannedWorkout, saved: [Routine]) -> String {
        routine(unit.routineID, saved: saved).map { TrainingText.joined(PlanWorte.amount($0)) } ?? PlanText.time(Double(unit.targetMinutes))
    }
}

extension TrainingPlan {
    /// Wer beim Bauen keinen Namen vergibt, bekommt einen.
    var shownName: String { let clean = name.trimmingCharacters(in: .whitespacesAndNewlines); return clean.isEmpty ? "Mein Plan" : clean }
}

// MARK: Vorschlag

/// Antwort auf „Mit KI ändern“. Der Entwurf bleibt, bis jemand sie übernimmt.
struct PlanVorschlagSeite: View {
    let build: PlanBuild, take: () -> Void, keep: () -> Void
    var body: some View {
        PlanVorschau(build: build, word: "Vorschlag") {
            Button(ganz: "Übernehmen", action: take).buttonStyle(.fitness)
            Button(ganz: "Entwurf behalten", action: keep).buttonStyle(.fitness(.second))
        }
        .planAbbruch("Entwurf behalten", action: keep)
    }
}

// MARK: Entwurf

/// Was sich an einem Training öffnen lässt.
enum PlanBearbeitung: Identifiable {
    case routine(Routine, isSaved: Bool), unit(PlanEinheitEntwurf)
    var id: UUID { switch self { case .routine(let routine, _): routine.id; case .unit(let item): item.id } }
}

/// Die Vorschau mit allem, was sich noch ändern lässt, und dem Start.
struct PlanEntwurfSeite: View {
    @Environment(AppModel.self) private var model
    /// Führt die Handlung aus, sobald Claude antworten kann.
    let withAI: (@escaping () -> Void) -> Void
    let ask: () -> Void, edit: () -> Void
    /// Zurück zu den Vorlagen.
    let leave: () -> Void
    /// Schließt alles. Mit Kennung: Dieser Plan ist gestartet.
    let close: (UUID?) -> Void
    /// Der letzte Stand. Nach dem Start ist der Zwischenstand leer, die Seite aber noch zu sehen.
    @State private var last: PlanBuild?
    @State private var asksStart = false
    @State private var asksWish = false
    @State private var isWished = false
    @State private var asksLeave = false
    @State private var editing: PlanBearbeitung?
    @State private var hasLeft = false

    private var draft: PlanDraft { model.data.planDraft }
    /// Gesichert ist der Plan, sobald er in der Liste steht. Solange Apple Health liest, dauert das, auch über ein Schließen hinweg.
    private var isSaved: Bool { last.map { build in model.data.plans.contains { $0.id == build.plan.id } } ?? false }
    private var isWaiting: Bool { last.map { model.isWaiting($0.plan) } ?? false }

    var body: some View {
        Group { if let build = draft.result ?? last { page(build) } }
            // Wartet das Sichern, führt das X nur hinaus: „Verwerfen“ und „Behalten“ widersprächen dem, was gleich von selbst geschieht.
            .planAbbruch("Schließen") { if isWaiting { close(nil) } else if draft.way == .template, !draft.isChanged { leave() } else { asksLeave = true } }
            .onAppear { last = draft.result ?? last }
            .onChange(of: draft.result) { _, new in if let new { last = new } }
            .onChange(of: isSaved) { finish() }
            .rueckfrage("Entwurf behalten?", isPresented: $asksLeave) {
                Button("Behalten") { Haptic.tap.play(); if let build = draft.result { save(build, isRunning: false) } }
                Button("Verwerfen", role: .destructive) { Haptic.tap.play(); model.changePlanDraft { $0.finish() }; close(nil) }
                Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksLeave = false }
            } message: { Text("Du findest ihn dann unter deinen Plänen.") }
            .sheet(isPresented: $asksStart, onDismiss: finish) {
                if let build = last { PlanLosBlatt(build: build) { save($0, isRunning: true) } }
            }
            .sheet(isPresented: $asksWish, onDismiss: { if isWished { isWished = false; ask() } }) { PlanWunsch { isWished = true } }
            .sheet(item: $editing) { item in PlanBearbeiter(item: item) { change in model.changePlanDraft { $0.change(change) } } }
    }

    private func page(_ build: PlanBuild) -> some View {
        let isLocked = model.isWaiting(build.plan)
        return PlanVorschau(build: build, word: "Entwurf", open: { unit, week in if !isLocked { open(unit, week, build) } }) {
            Button(ganz: "Plan starten") { asksStart = true }.buttonStyle(.fitness).disabled(!build.hasUnits || isLocked)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) { changes(isLocked) }
                VStack(spacing: 9) { changes(isLocked) }
            }
        }
    }

    @ViewBuilder private func changes(_ isLocked: Bool) -> some View {
        Button(action: edit) { small("Selbst ändern", "pencil") }.buttonStyle(.fitness(.second)).disabled(isLocked)
        if ServerZugang.shared.isConfigured || model.isServerBlocked {
            Button { withAI { asksWish = true } } label: { small("Mit KI ändern", "sparkles") }.buttonStyle(.fitness(.second)).disabled(isLocked)
        }
    }
    private func small(_ title: String, _ symbol: String) -> some View { PlanKnopftext(title: title, symbol: symbol).font(.subheadline.weight(.semibold)) }

    private func open(_ unit: PlannedWorkout, _ week: Int, _ build: PlanBuild) {
        if let routine = build.routine(unit.routineID, saved: model.data.routines) {
            editing = .routine(routine, isSaved: !build.routines.contains { $0.id == routine.id })
        } else { editing = .unit(PlanEinheitEntwurf(week: week, unit: unit, isNew: false)) }
    }

    // MARK: Sichern

    private func save(_ build: PlanBuild, isRunning: Bool) {
        // Ein zweiter Tipp sicherte ihn sonst doppelt.
        guard !isSaved, !model.isWaiting(build.plan) else { return }
        var build = build
        build.plan.name = build.plan.shownName
        model.savePlan(build, isRunning: isRunning)
    }

    /// Erst wenn das Blatt darüber zu ist, sonst nähme iOS nur eines von beiden weg.
    private func finish() {
        guard isSaved, !asksStart, !hasLeft, let id = last?.plan.id else { return }
        hasLeft = true
        close(model.activePlan?.id == id ? id : nil)
    }
}

/// Öffnet den passenden Editor und reicht die Änderung an den Entwurf weiter.
struct PlanBearbeiter: View {
    let item: PlanBearbeitung, change: (@escaping (inout PlanBuild) -> Void) -> Void

    var body: some View {
        switch item {
        case .routine(let routine, let isSaved):
            RoutineEditor(routine: routine) { new in
                change { $0.update(new, was: isSaved ? routine : nil) }
            }
        case .unit(let entry):
            PlanEinheitEditor(entwurf: entry, save: { new in change { $0.replace(entry.unit.id, with: new) } }, remove: { change { $0.replace(entry.unit.id, with: nil) } })
        }
    }
}

// MARK: Start

/// „Wann geht es los?“ Gestartet wird erst hier.
private struct PlanLosBlatt: View {
    private enum Wahl { case today, tomorrow, other }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let build: PlanBuild, start: (PlanBuild) -> Void
    @State private var choice: Wahl?
    @State private var picked: DayKey?
    @State private var asksReplace = false
    @State private var isStarted = false
    /// `nil`: noch nicht angefasst.
    @State private var wantsCalendar: Bool?
    @State private var question: KalenderFrage?
    @State private var isAsking = false
    @State private var calendar = KalenderZugang.shared

    private var tomorrow: DayKey { model.day.adding(1) }
    /// Vorgeschlagen ist morgen nur, wenn heute nicht mehr die ganze erste Woche hineinpasst.
    private var chosen: Wahl { choice ?? (!build.plan.beginsFull(on: model.day) && build.plan.beginsFull(on: tomorrow) ? .tomorrow : .today) }
    private var day: DayKey { switch chosen { case .today: model.day; case .tomorrow: tomorrow; case .other: max(picked ?? tomorrow, model.day) } }
    private var isOn: Bool { wantsCalendar ?? (calendar.state == .on) }

    var body: some View {
        let target = build.plan.beginning(on: day)
        CompactSheet("Wann geht es los?", look: .fitness) {
            choices
            // Mit den Beispieldaten der Bedientests fasst Lichtstand den Kalender nicht an.
            if !model.isServerBlocked, calendar.state != .unknown { calendarSwitch }
            Text.ganz("Endet am \(TrainingText.fullDate(target.lastDay.start())).").font(.subheadline).foregroundStyle(Theme.Fitness.mid)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            Button(ganz: "Plan starten") { if model.activePlan == nil { begin() } else { asksReplace = true } }.buttonStyle(.fitness).disabled(isStarted || isAsking)
        }
        .rueckfrage("Plan wechseln?", isPresented: $asksReplace) {
            Button("Wechseln") { Haptic.tap.play(); begin() }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksReplace = false }
        } message: { Text("„\(model.activePlan?.name ?? "")“ wird pausiert. Du kannst später dort weitermachen.") }
        .kalenderFragen($question, turnOn: { wantsCalendar = true }, turnOff: { calendar.turnOff(deletes: $0); wantsCalendar = false })
        .onAppear { calendar.countsContents = true }.onDisappear { calendar.countsContents = false }
    }

    private var choices: some View {
        VStack(spacing: 9) {
            PlanWahl("Heute", detail: detail(model.day), isOn: chosen == .today) { choice = .today }
            PlanWahl("Morgen", detail: detail(tomorrow), isOn: chosen == .tomorrow) { choice = .tomorrow }
            PlanWahl("Anderer Tag", detail: chosen == .other ? detail(day) : "Im Kalender aussuchen", isOn: chosen == .other, leadsOn: true) { choice = .other }
            if chosen == .other { PlanKalender(day: Binding(get: { day }, set: { picked = $0 }), range: model.day...model.day.adding(26 * 7)) }
        }
    }

    private var calendarSwitch: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Toggle(isOn: Binding(get: { isOn }, set: { $0 ? turnOn() : turnOff() })) { FitnessText(title: "In Apple Kalender eintragen", detail: "Nur Tag, Name und Dauer") }
                .toggleStyle(SchalterStil()).tint(Theme.Fitness.doneMark).disabled(isAsking)
            if calendar.access == .denied {
                Text.ganz("iOS erlaubt es gerade nicht. Ändern kannst du das in den iPhone-Einstellungen unter „Kalender“.").font(.footnote).foregroundStyle(Theme.Fitness.mid).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 4).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Fragt gleich nach dem Zugriff, trägt aber erst mit dem Start etwas ein.
    private func turnOn() {
        guard calendar.state != .on else { wantsCalendar = true; return }
        isAsking = true
        Task {
            defer { isAsking = false }
            question = await calendar.questionBeforeStart()
            if question == nil { wantsCalendar = calendar.access == .granted }
        }
    }
    /// Läuft das Eintragen schon, gilt es für alle Pläne. Dann fragt es wie in den Einstellungen.
    private func turnOff() { if calendar.state != .on { wantsCalendar = false } else if calendar.contents == nil { calendar.turnOff(deletes: false); wantsCalendar = false } else { question = .end } }

    private func detail(_ day: DayKey) -> String {
        let plan = build.plan.beginning(on: day), name = "\(TrainingText.weekdaysShort[day.trainingWeekday - 1]). \(PlanWorte.longDay(day))", week = PlanText.week(0, of: build.plan)
        if build.plan.weeks.first?.isEmpty == true, plan.start == day { return TrainingText.joined([name, "Beginnt mit einer Ruhewoche"]) }
        if plan.start > day { return TrainingText.joined([name, "\(week) beginnt am Montag"]) }
        return build.plan.beginsFull(on: day) ? TrainingText.joined([name, "\(week) beginnt voll"]) : TrainingText.joined([name, "\(week) wird kürzer"])
    }

    private func begin() {
        guard !isStarted else { return }
        isStarted = true
        var next = build
        next.plan = build.plan.beginning(on: day)
        start(next)
        if isOn, calendar.state != .on { calendar.turnOn() }
        dismiss()
    }
}
