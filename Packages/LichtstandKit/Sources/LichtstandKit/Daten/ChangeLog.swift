import Foundation

/// Ein geändertes Objekt mit seinem Stand vorher und nachher.
public enum Edit: Codable, Sendable, Equatable {
    case journal(day: DayKey, tagID: String, before: JournalEntry?, after: JournalEntry?)
    /// Getränke liegen meist in Apple Health. Die Kennung des Werts steht dort am Eintrag.
    case drink(LocalValue, isAdded: Bool)
    case meal(before: MealEntry?, after: MealEntry?)
    case workout(before: Workout?, after: Workout?)
    case routine(before: Routine?, after: Routine?)
    case plan(before: TrainingPlan?, after: TrainingPlan?)
    case memory(before: Memory?, after: Memory?)
    case checkIn(before: CheckIn?, after: CheckIn?)

    public var reversed: Edit {
        switch self {
        case .journal(let day, let tag, let before, let after): .journal(day: day, tagID: tag, before: after, after: before)
        case .drink(let value, let isAdded): .drink(value, isAdded: !isAdded)
        case .meal(let before, let after): .meal(before: after, after: before)
        case .workout(let before, let after): .workout(before: after, after: before)
        case .routine(let before, let after): .routine(before: after, after: before)
        case .plan(let before, let after): .plan(before: after, after: before)
        case .memory(let before, let after): .memory(before: after, after: before)
        case .checkIn(let before, let after): .checkIn(before: after, after: before)
        }
    }

    /// Geht auch nach Apple Health. Dort ist doppeltes Schreiben harmlos, weil der Eintrag die Kennung trägt.
    public var reachesHealth: Bool {
        switch self { case .drink, .meal: true; case .journal, .workout, .routine, .plan, .memory, .checkIn: false }
    }
}

/// Eine Zeile im Verlauf: was der Assistent, eine KI oder der feste Coach geändert hat.
public struct ChangeRecord: Codable, Sendable, Identifiable, Equatable {
    public enum Source: Codable, Sendable, Equatable {
        case assistant, connection(id: UUID, name: String), rules
        /// Steht als Name einer Verbindung, die es nicht mehr gibt, in gespeicherten Einträgen und bleibt deshalb. Angezeigt wird `authorName`.
        public static let unknownName = "Eigene KI"
        /// Eine umbenannte Verbindung bleibt dieselbe Quelle.
        public func isSame(as other: Source) -> Bool {
            switch (self, other) {
            case (.assistant, .assistant), (.rules, .rules): true
            case (.connection(let a, _), .connection(let b, _)): a == b
            default: false
            }
        }
    }
    /// `waiting` wartet auf den Nutzer und läuft nie von selbst. `running`: zugestimmt, die Ausführung ist noch nicht gesichert.
    /// `withdrawn`: Der Vorschlag der eigenen KI gilt nicht mehr, bevor jemand entschieden hat: zurückgezogen, ersetzt oder auf dem Server beendet.
    public enum State: String, Codable, Sendable { case waiting, running, applied, declined, undone, failed, expired, withdrawn }
    /// Was eine verbundene KI über ihre Änderung erfährt. Nur feste Kennungen, nie ein Inhalt.
    public struct Outside: Codable, Sendable, Equatable {
        /// Grund zum jetzigen Zustand, etwa `conflict`.
        public var reason: String?
        /// Zuletzt gemeldeter Zustand. `nil`: Der Server weiß noch von nichts.
        public var reported: String?
        public init(reason: String? = nil, reported: String? = nil) { self.reason = reason; self.reported = reported }
    }

    public var id: UUID, date: Date, source: Source, actionID: String, summary: String, edits: [Edit], state: State, note: String?
    /// Argumente einer wartenden Änderung. Beim Übernehmen wird damit gegen den dann gültigen Stand neu gerechnet.
    public var arguments: JSONValue?
    /// Bei einer Rücknahme: die zurückgenommene Änderung.
    public var target: UUID?
    /// Was die KI als Antwort bekam. Wiederholt sie denselben Aufruf, bekommt sie es noch einmal.
    public var reply: JSONValue?
    /// Angelegte Mahlzeiten, die in Apple Health liegen oder dort liegen könnten. `nil`: nicht bekannt.
    public var mealsInHealth: [UUID]?
    /// Der Nutzer hat selbst auf „Rückgängig“ getippt. `source` bleibt dann die Quelle der ursprünglichen Änderung, daran hängt, was eine KI sieht.
    public var isByUser: Bool?
    /// Nur bei Änderungen, die vom Server kamen.
    public var outside: Outside?
    /// Nur bei einer Mahlzeit aus einem Gespräch: In dessen Korb liegt sie, bis die Person sie einträgt.
    public var chat: UUID?
    /// Das Gespräch dazu ist vertraulich.
    public var isConfidential: Bool?
    /// Die Zeilen einer ausgeführten Planänderung, wie sie auf der Karte standen („60 → 30 Min.“). Nur für den Verlauf auf diesem iPhone:
    /// Dort dürfen auch geschützte Namen stehen, an eine KI gehen sie nie. `nil` bei allem anderen und bei älteren Einträgen.
    public var shownLines: [String]?
    /// Lief, ohne dass jemand gefragt wurde, obwohl die App sonst fragt. Nur für den Verlauf auf diesem iPhone. `nil` auch bei älteren Einträgen.
    public var ranUnasked: Bool?

    public init(id: UUID, date: Date, source: Source, actionID: String, summary: String, edits: [Edit] = [], state: State, note: String? = nil,
                arguments: JSONValue? = nil, target: UUID? = nil) {
        self.id = id; self.date = date; self.source = source; self.actionID = actionID; self.summary = summary; self.edits = edits
        self.state = state; self.note = note; self.arguments = arguments; self.target = target
    }

    /// Wer das getan hat, für die Zeile im Verlauf.
    public var authorName: String {
        if isByUser == true { return "Von dir" }
        return switch source { case .assistant, .rules: "Assistent"; case .connection(_, let name): name == Source.unknownName ? "Eine verbundene KI" : name }
    }
    /// Derselbe Name nach „von“.
    public var authorAfterVon: String {
        if isByUser != true, case .connection(_, let name) = source, name == Source.unknownName { return "einer verbundenen KI" }
        return authorName
    }

    /// Diese Rücknahme bringt einen laufenden Check-in nur pausiert zurück, siehe `CheckIn.restored`.
    fileprivate func pauses(insteadOf old: ChangeRecord) -> Bool {
        edits.contains { edit in
            guard case .checkIn(_, let back?) = edit, back.isPaused else { return false }
            return old.edits.contains { if case .checkIn(let before?, _) = $0 { before.id == back.id && !before.isPaused } else { false } }
        }
    }

    public static let undoDays = 30, waitingDays = 7, keptDays = 180, keptRows = 500
    public func isOlder(than days: Int, at now: Date) -> Bool { now.timeIntervalSince(date) > Double(days) * 86_400 }
    public func created(meal id: UUID) -> Bool { edits.contains { if case .meal(nil, let meal?) = $0 { meal.id == id } else { false } } }
    public var isOpen: Bool { state == .waiting || state == .running }
    /// Gehört zu einem vertraulichen Gespräch, und niemand hat zugestimmt. Liegt nur bei den vertraulichen Dateien und verschwindet mit dem Gespräch.
    public var staysInTalk: Bool { isConfidential == true && [.waiting, .declined, .expired].contains(state) }
    /// Liegt im Korb eines Gesprächs oder lag darin, ohne dass etwas eingetragen wurde.
    var isBasket: Bool { chat != nil && (state == .waiting || staysInTalk) }
    /// Ob die Zeile einen Knopf „Rückgängig“ bekommt.
    public func canUndo(at now: Date) -> Bool { state == .applied && target == nil && !edits.isEmpty && !isOlder(than: Self.undoDays, at: now) }
}

public extension [ChangeRecord] {
    /// Wartende Zeilen verfallen nach 7 Tagen, alte fallen weg. Offene bleiben immer.
    mutating func tidy(now: Date) {
        for i in indices where self[i].state == .waiting && self[i].isOlder(than: ChangeRecord.waitingDays, at: now) {
            self[i].state = .expired; self[i].arguments = nil
            // Was niemand übernommen hat, soll auch hier nicht stehen bleiben.
            if self[i].actionID == "remember" { self[i].summary = "Vorschlag für das Gedächtnis" }
        }
        let kept = filter { $0.isOpen || !$0.isOlder(than: ChangeRecord.keptDays, at: now) }.sorted { $0.date > $1.date }
        var closed = 0
        self = kept.filter { row in
            if row.isOpen { return true }
            closed += 1
            return closed <= ChangeRecord.keptRows
        }
    }
    /// Die Person hat Gemerktes selbst gelöscht. Dann steht es auch hier nicht mehr, und „Rückgängig“ holt es nicht zurück.
    mutating func forget(memories numbers: Set<Int>) {
        for i in indices {
            let left = self[i].edits.filter { if case .memory(let before, let after) = $0 { !numbers.contains((after ?? before)?.number ?? 0) } else { true } }
            guard left.count < self[i].edits.count else { continue }
            self[i].edits = left
            self[i].summary = left.isEmpty ? "Gemerktes, das du gelöscht hast" : "Gemerktes, zum Teil von dir gelöscht"
        }
    }
    /// Die Person hat einen Check-in selbst gelöscht. Seine Aufgabe ist selbst geschriebener Text, der bleibt dann auch hier nicht stehen.
    mutating func forget(checkIn id: UUID) {
        let full = id.uuidString.lowercased()
        func names(_ row: ChangeRecord) -> Bool { row.edits.contains { if case .checkIn(let before, let after) = $0 { (after ?? before)?.id == id } else { false } } }
        let touched = Set(filter(names).map(\.id))
        for i in indices {
            // Ein wartender Vorschlag hat noch keine Änderungen, er nennt nur die Kennung oder die Zeile, die er zurücknähme.
            let isNamed = self[i].arguments?["check_in_id"]?.text.map { full.hasPrefix($0.lowercased()) } ?? false
            let isTarget = self[i].target.map { touched.contains($0) } ?? false
            guard names(self[i]) || self[i].isOpen && (isNamed || isTarget) else { continue }
            if self[i].isOpen { self[i].state = .declined }
            self[i].edits.removeAll { if case .checkIn(let before, let after) = $0 { (after ?? before)?.id == id } else { false } }
            self[i].arguments = nil; self[i].reply = nil; self[i].note = nil; self[i].summary = "Check-in, den du gelöscht hast"
        }
    }
    /// „Alles löschen“: auch, was der Assistent schon vergessen hat, was zurückgenommen wurde und was noch als Vorschlag wartet.
    mutating func forgetAllMemories() {
        for i in indices {
            let isAboutMemory = ["remember", "forget"].contains(self[i].actionID) || self[i].edits.contains { if case .memory = $0 { true } else { false } }
            guard isAboutMemory else { continue }
            if self[i].isOpen { self[i].state = .declined }
            self[i].edits = []; self[i].arguments = nil; self[i].reply = nil; self[i].note = nil; self[i].summary = "Gemerktes, das du gelöscht hast"
        }
    }
    mutating func put(_ record: ChangeRecord) {
        if let i = firstIndex(where: { $0.id == record.id }) { self[i] = record } else { insert(record, at: 0) }
    }
    /// Schreibt eine Änderung als ausgeführt fest, bei einer Rücknahme zusammen mit der ursprünglichen Zeile.
    mutating func finish(_ record: ChangeRecord) {
        var done = record
        done.state = .applied; done.arguments = nil
        let old = record.target.flatMap { target in firstIndex { $0.id == target } }
        if let old {
            let isPaused = done.pauses(insteadOf: self[old]), note = "Der Check-in ist pausiert, weil schon \(CheckIn.most) andere laufen."
            if isPaused { done.note = note }
            self[old].state = .undone; self[old].note = isPaused ? note : nil
        }
        put(done)
    }
}

/// Die eigenen Daten, die Aktionen ändern dürfen, und die Regeln dafür. Andere Daten kommen hier nicht vor.
public struct EditableData: Sendable, Equatable {
    public var journal: [JournalEntry], meals: [MealEntry], workouts: [Workout], routines: [Routine], plans: [TrainingPlan], values: [LocalValue], memories: MemoryBook, checkIns: [CheckIn]
    public init(journal: [JournalEntry] = [], meals: [MealEntry] = [], workouts: [Workout] = [], routines: [Routine] = [], plans: [TrainingPlan] = [], values: [LocalValue] = [], memories: MemoryBook = MemoryBook(), checkIns: [CheckIn] = []) {
        self.journal = journal; self.meals = meals; self.workouts = workouts; self.routines = routines; self.plans = plans; self.values = values; self.memories = memories; self.checkIns = checkIns
    }

    // MARK: Ändern

    /// Bringt ein Objekt auf den Stand `after`. Zweimal ausgeführt ergibt dasselbe wie einmal.
    public mutating func apply(_ edit: Edit) {
        switch edit {
        case .journal(let day, let tag, _, let after): Self.put(after, in: &journal) { $0.day == day && $0.tagID == tag }
        case .drink(let value, let isAdded): Self.put(isAdded ? value : nil, in: &values) { $0.id == value.id }
        case .meal(let before, let after): Self.put(after, in: &meals) { $0.id == (after ?? before)?.id }
        case .workout(let before, let after): Self.put(after, in: &workouts) { $0.id == (after ?? before)?.id }
        case .routine(let before, let after): Self.put(after, in: &routines) { $0.id == (after ?? before)?.id }
        case .plan(let before, let after): Self.put(after, in: &plans, atStart: true) { $0.id == (after ?? before)?.id }
        case .memory(let before, let after): if let number = (after ?? before)?.number { memories.put(after, for: number) }
        case .checkIn(let before, let after): Self.put(after, in: &checkIns) { $0.id == (after ?? before)?.id }
        }
    }

    private static func put<Item>(_ item: Item?, in list: inout [Item], atStart: Bool = false, where matches: (Item) -> Bool) {
        guard let index = list.firstIndex(where: matches) else {
            if let item { atStart ? list.insert(item, at: 0) : list.append(item) }
            return
        }
        if let item { list[index] = item } else { list.remove(at: index) }
    }

    /// Steht das Objekt noch so da, wie `edit` es hinterlassen hat? Seitdem erledigte Einheiten zählen nicht als eigene Änderung.
    public func isApplied(_ edit: Edit) -> Bool {
        switch edit {
        case .journal(let day, let tag, _, let after): return journal.first { $0.day == day && $0.tagID == tag } == after
        case .drink(let value, let isAdded): return values.contains { $0.id == value.id } == isAdded
        case .meal(let before, let after): return meals.first { $0.id == (after ?? before)?.id } == after
        case .workout(let before, let after): return workouts.first { $0.id == (after ?? before)?.id } == after
        case .routine(let before, let after): return routines.first { $0.id == (after ?? before)?.id } == after
        case .memory(let before, let after): return (after ?? before).flatMap { memories[$0.number] } == after
        // Ein Lauf dazwischen ist keine Änderung der Person.
        case .checkIn(let before, let after): return checkIns.first { $0.id == (after ?? before)?.id }?.settings == after?.settings
        case .plan(let before, let after):
            let now = plans.first { $0.id == (after ?? before)?.id }
            guard let now, let after else { return now == nil && after == nil }
            return now.undoing(doneUnits: now.doneUnits.subtracting(after.doneUnits)) == after
        }
    }

    /// Unterschied bei Plänen und Routinen zu einem früheren Stand, je Objekt eine Änderung.
    public func edits(since old: EditableData) -> [Edit] {
        func changed<Item: Identifiable & Equatable>(_ before: [Item], _ after: [Item]) -> [(Item?, Item?)] {
            let ids = after.map(\.id) + before.map(\.id).filter { id in !after.contains { $0.id == id } }
            return ids.compactMap { id in
                let a = before.first { $0.id == id }, b = after.first { $0.id == id }
                return a == b ? nil : (a, b)
            }
        }
        return changed(old.routines, routines).map { Edit.routine(before: $0.0, after: $0.1) }
            + changed(old.plans, plans).map { Edit.plan(before: $0.0, after: $0.1) }
    }

    // MARK: Pläne

    /// Sichert, was jemand auf einer Seite geändert hat. `before`: Stand des Plans, als diese Änderung begann, bei einem neuen Plan `nil`.
    /// Seitdem kann eine andere Änderung dazugekommen sein: Übertragen wird nur, was sich gegenüber `before` geändert hat. Ein inzwischen
    /// gelöschter Plan kommt nicht zurück, und für ihn hält auch kein anderer an.
    public mutating func save(_ plan: TrainingPlan, since before: TrainingPlan?, completed: Set<UUID>, on today: DayKey = .today) {
        guard let next = plan.merged(since: before, now: plans.first { $0.id == plan.id }) else { return }
        save(next, completed: completed, on: today)
    }

    /// Sichert einen Plan. Wird er aktiv, pausiert der bisher aktive. `completed`: erledigte Einheiten des aktiven Plans,
    /// auch die nur durch ein Training belegten. `today`: Tag, an dem ein Plan dadurch pausiert oder endet.
    public mutating func save(_ plan: TrainingPlan, completed: Set<UUID>, on today: DayKey = .today) {
        var plan = plan
        if plans.first(where: { $0.id == plan.id })?.status != plan.status { plan.noteStatus(on: today) }
        // Hält ein Plan an, werden erkannte Einheiten fest abgehakt: Beim Fortsetzen verschieben sich seine Tage.
        let running = plans.first { $0.status == .active }
        let stops = running?.id == plan.id ? plan.status != .active : plan.status == .active
        if plan.status == .active { pauseOthers(than: [plan.id], on: today) }
        if let i = plans.firstIndex(where: { $0.id == plan.id }) { plans[i] = plan } else { plans.insert(plan, at: 0) }
        // Mitgelieferte Routinen kommen erst, wenn ein Plan startet, der sie braucht.
        if plan.status == .active { routines += StarterRoutines.missing(plan.trainingUnits.compactMap(\.routineID), in: routines) }
        if stops, let i = plans.firstIndex(where: { $0.id == running?.id }) { plans[i].takeTicks(completed, from: running) }
    }

    /// Der vorher laufende Plan, wenn diese Änderung ihm einen Haken gekostet haben kann, weil Trainings aus Apple Health gerade fehlen:
    /// Er hält an, oder eine Einheit bis heute, die offen aussah, ist verschoben, anders oder weg. `nil`: Es kann nichts fehlen.
    public func planMissingTicks(since old: EditableData, today: DayKey) -> TrainingPlan? {
        guard let before = old.plans.first(where: { $0.status == .active }), let now = plans.first(where: { $0.id == before.id }) else { return nil }
        let kept = now.status == .active ? now.openSlots(until: today) : [:], done = now.doneUnits
        return before.openSlots(until: today).contains { !done.contains($0.key) && kept[$0.key] != $0.value } ? now : nil
    }

    private mutating func pauseOthers(than kept: Set<UUID>, on today: DayKey) {
        for i in plans.indices where plans[i].status == .active && !kept.contains(plans[i].id) { plans[i].status = .paused; plans[i].noteStatus(on: today) }
    }

    // MARK: Rückgängig

    /// Ist eines der Objekte danach geändert worden, egal von wem? Getränke kann er nur löschen, das stört nicht.
    public func isChanged(since record: ChangeRecord) -> Bool {
        if record.edits.contains(where: { edit in if case .drink = edit { return false } else { return !isApplied(edit) || losesDoneUnits(edit) } }) { return true }
        // Ein anderer Plan läuft inzwischen: Zwei aktive Pläne gibt es nicht.
        return !otherActivePlans(than: record).isEmpty
    }

    /// Seitdem abgehakte Einheiten, die es vorher nicht gab: Mit der Rücknahme verschwänden auch die Haken.
    private func losesDoneUnits(_ edit: Edit) -> Bool {
        guard case .plan(let before, let after?) = edit, let now = plans.first(where: { $0.id == after.id }) else { return false }
        return !now.doneUnits.subtracting(after.doneUnits).isSubset(of: (before?.trainingUnits ?? []).map(\.id))
    }

    private func otherActivePlans(than record: ChangeRecord) -> [TrainingPlan] {
        let plansBefore = record.edits.compactMap { edit -> TrainingPlan? in if case .plan(let before, _) = edit { return before } else { return nil } }
        guard plansBefore.contains(where: { $0.status == .active }) else { return [] }
        let touched = record.edits.compactMap { edit -> UUID? in if case .plan(let before, let after) = edit { return (after ?? before)?.id } else { return nil } }
        return plans.filter { $0.status == .active && !touched.contains($0.id) }
    }

    /// Die Änderungen, die jedes Objekt auf seinen Stand vor `record` bringen. Seitdem erledigte Einheiten bleiben erledigt.
    /// `completed`: wie bei `save`, für einen Plan, der dadurch anhält.
    public func undoing(_ record: ChangeRecord, completed: Set<UUID> = [], at now: Date = Date()) -> [Edit] {
        let others = otherActivePlans(than: record).map { plan -> Edit in
            var paused = plan
            paused.status = .paused; paused.noteStatus(on: DayKey(now)); paused.markDone(completed)
            return .plan(before: plan, after: paused)
        }
        return others + record.edits.compactMap { edit -> Edit? in
            let reversed = edit.reversed
            switch reversed {
            case .drink: return reversed
            case .journal(let day, let tag, _, let after): return .journal(day: day, tagID: tag, before: journal.first { $0.day == day && $0.tagID == tag }, after: after)
            case .meal(let before, let after): return .meal(before: meals.first { $0.id == (after ?? before)?.id }, after: after)
            case .workout(let before, let after): return .workout(before: workouts.first { $0.id == (after ?? before)?.id }, after: after)
            case .routine(let before, let after): return .routine(before: routines.first { $0.id == (after ?? before)?.id }, after: after)
            case .memory(let before, let after): return .memory(before: (after ?? before).flatMap { memories[$0.number] }, after: after)
            case .checkIn(let before, let after):
                let current = checkIns.first { $0.id == (after ?? before)?.id }
                return .checkIn(before: current, after: after?.restored(over: current, among: checkIns, at: now))
            case .plan(let before, let after):
                let now = plans.first { $0.id == (after ?? before)?.id }
                var target = after
                if let now { target?.takeTicks(now.doneUnits.subtracting(before?.doneUnits ?? []), from: now) }
                // Hält der Plan dadurch selbst an, gilt dasselbe wie bei `save`.
                if now?.status == .active, target?.status != .active { target?.takeTicks(completed, from: now) }
                return .plan(before: now, after: target)
            }
        }
    }

    // MARK: Neustart

    public enum Recovery: Sendable, Equatable { case applied, execute, ask }

    /// Was mit einer Zeile `running` passiert, die der Start vorfindet: Die App wurde zwischen „läuft“ und „fertig“ beendet.
    public func recovery(of record: ChangeRecord) -> Recovery {
        var isOpen = false
        for edit in record.edits {
            if edit.reachesHealth { isOpen = true } else if isApplied(edit) { continue } else if isApplied(edit.reversed) { isOpen = true } else { return .ask }
        }
        return isOpen ? .execute : .applied
    }
}

public extension TrainingPlan {
    var trainingUnits: [PlannedWorkout] { weeks.flatMap { $0 } }
    var doneUnits: Set<UUID> { Set(trainingUnits.filter(\.isDone).map(\.id)) }

    mutating func markDone(_ units: Set<UUID>) { setDone(units, true) }

    /// Hakt `units` ab wie in `other` und behält den Tag, an dem sie dort erledigt sind. Hier kann ihre Woche oder ihr Wochentag ein anderer sein.
    internal mutating func takeTicks(_ units: Set<UUID>, from other: TrainingPlan?) {
        markDone(units)
        guard let other else { return }
        for (index, week) in other.weeks.enumerated() { for unit in week where units.contains(unit.id) { complete(unit.id, on: other.day(of: unit, week: index)) } }
    }

    /// Derselbe Plan mit neuen Kennungen, wie ihn „Plan starten“ und „Von vorn beginnen“ anlegen. Start, Status und Haken zählen nicht.
    func isCopy(of other: TrainingPlan) -> Bool {
        func bare(_ plan: TrainingPlan) -> [[PlannedWorkout]] {
            plan.weeks.map { week in week.map { PlannedWorkout(id: plan.id, weekday: $0.weekday, title: $0.title, kind: $0.kind, routineID: $0.routineID, targetMinutes: $0.targetMinutes) } }
        }
        guard id != other.id, name == other.name, goal == other.goal else { return false }
        var same = other
        same.id = id
        return bare(self) == bare(same)
    }

    /// `before` ist der Stand, mit dem diese Änderung begann, `now` der von jetzt. Übernommen wird nur, was der Nutzer
    /// damit ändern wollte, je Einheit (`PlanMerge`). Alles andere bleibt, wie es inzwischen ist, auch jeder Haken. `nil`: Der Plan wurde inzwischen gelöscht.
    func merged(since before: TrainingPlan?, now: TrainingPlan?) -> TrainingPlan? {
        guard let before else { return self }
        guard var next = now else { return nil }
        if name != before.name { next.name = name }
        if goal != before.goal { next.goal = goal }
        if start != before.start { next.start = start }
        if status != before.status { next.status = status; next.pausedOn = pausedOn; next.finishedOn = finishedOn }
        if weeks != before.weeks { next.weeks = PlanMerge.weeks(weeks, since: before.weeks, onto: next.weeks) }
        // Inzwischen Erledigtes behält seinen Tag, auch wenn diese Änderung es verschiebt.
        if let now { next.takeTicks(now.doneUnits.subtracting(before.doneUnits), from: now) }
        return next
    }

    /// Womit `PlanMatching` ein Training zuordnet.
    internal struct Slot: Equatable { let day: DayKey, kind: WorkoutKind }
    /// Nicht abgehakte Einheiten bis `today`.
    internal func openSlots(until today: DayKey) -> [UUID: Slot] {
        var slots: [UUID: Slot] = [:]
        for (index, week) in weeks.enumerated() {
            for unit in week where !unit.isDone { slots[unit.id] = Slot(day: day(of: unit, week: index), kind: unit.kind) }
        }
        return slots.filter { $0.value.day <= today }
    }
    func undoing(doneUnits units: Set<UUID>) -> TrainingPlan { var copy = self; copy.setDone(units, false); return copy }
    private mutating func setDone(_ units: Set<UUID>, _ isDone: Bool) {
        guard !units.isEmpty else { return }
        for w in weeks.indices { for u in weeks[w].indices where units.contains(weeks[w][u].id) { weeks[w][u].setDone(isDone) } }
    }
}
