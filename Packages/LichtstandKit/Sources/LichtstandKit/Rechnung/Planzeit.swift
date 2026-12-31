import Foundation

// Tage, Wochen und Verschieben eines Plans. Ein Plan beginnt an einem Montag, jede Woche folgt auf die davor.
// Verschiebt sich etwas, kommen leere Wochen dazwischen: So behält alles davor seinen Tag und der Beginn sein Datum.

public extension PlannedWorkout {
    /// Hakt ab oder nimmt den Haken zurück. Ohne Haken gibt es auch keinen festgehaltenen Tag.
    mutating func setDone(_ isDone: Bool) {
        self.isDone = isDone
        if !isDone { doneOn = nil }
    }
}

public extension TrainingPlan {
    /// So viele Wochen kann ein Plan mit seinen Pausen haben.
    static let mostWeeks = 52

    /// Hakt eine Einheit über ein Training ab. Lag es an einem anderen Tag als geplant, gilt der: Sonst stünde es dort als zusätzliches da,
    /// und eine passende Einheit jenes Tages wäre miterledigt.
    mutating func complete(_ id: UUID, on day: DayKey) {
        for w in weeks.indices {
            for u in weeks[w].indices where weeks[w][u].id == id {
                weeks[w][u].setDone(true)
                weeks[w][u].doneOn = day == weekStart(w).adding(weeks[w][u].weekday - 1) ? nil : day
            }
        }
    }

    /// Montag einer Woche.
    func weekStart(_ week: Int) -> DayKey { DayKey(number: start.number + week * 7) }
    var lastDay: DayKey { DayKey(number: start.number + max(1, weeks.count) * 7 - 1) }

    /// Der Tag einer Einheit. Wurde ihre Woche verschoben, nachdem sie erledigt war, bleibt es der alte.
    func day(of unit: PlannedWorkout, week: Int) -> DayKey { unit.doneOn ?? DayKey(number: start.number + week * 7 + unit.weekday - 1) }

    /// Alle Einheiten nach ihrem Tag.
    var unitsByDay: [DayKey: [PlannedWorkout]] {
        var days: [DayKey: [PlannedWorkout]] = [:]
        for (index, week) in weeks.enumerated() { for unit in week { days[day(of: unit, week: index), default: []].append(unit) } }
        return days
    }
    func units(on day: DayKey) -> [PlannedWorkout] { unitsByDay[day] ?? [] }

    /// Nummer einer Woche, wie sie dasteht. Ruhewochen zählen nicht mit, sonst hieße die dritte Woche nach einer Pause plötzlich „Woche 5“.
    func weekNumber(_ week: Int) -> Int? {
        guard weeks.indices.contains(week), !weeks[week].isEmpty else { return nil }
        return weeks[...week].filter { !$0.isEmpty }.count
    }
    /// Wochen mit Einheiten.
    var trainingWeeks: Int { weeks.filter { !$0.isEmpty }.count }

    /// Hält den Tag fest, an dem er pausiert oder endet, und vergisst ihn, sobald er weiterläuft.
    mutating func noteStatus(on today: DayKey) {
        pausedOn = status == .paused ? today : nil
        finishedOn = status == .finished ? today : nil
    }

    // MARK: Was sich ändern lässt

    /// Eine leere Woche, nach der noch Trainings kommen. Bekäme sie eine Einheit, hießen alle Wochen dahinter anders.
    func isRest(_ week: Int) -> Bool { weeks.indices.contains(week) && weeks[week].isEmpty && weeks[week...].contains { !$0.isEmpty } }

    /// Ein laufender Plan richtet sich nach dem Kalender, ein angehaltener danach, wo es weitergeht. Ein Entwurf hat noch keine Vergangenheit.
    func isPast(_ week: Int, on today: DayKey) -> Bool {
        switch status {
        case .active: weekStart(week + 1) <= today
        case .paused, .finished: week < trainingResumeWeek
        case .draft: false
        }
    }

    /// Eine Kopie käme gleich dahinter. Bei einer vergangenen Woche rückte damit Erledigtes und alles Laufende um eine Woche.
    func canDuplicate(week: Int, on today: DayKey) -> Bool { weeks.indices.contains(week) && weeks.count < Self.mostWeeks && !isPast(week, on: today) }

    /// Vergangenes und Wochen mit Erledigtem bleiben, ebenso die letzte. `completed`: auch die nur durch ein Training belegten Einheiten.
    func canRemove(week: Int, on today: DayKey, completed: Set<UUID>) -> Bool {
        weeks.indices.contains(week) && weeks.count > 1 && !isPast(week, on: today) && !weeks[week].contains { $0.isDone || completed.contains($0.id) }
    }

    // MARK: Verschieben

    /// Die Woche, ab der sich ein laufender Plan verschieben lässt: die von `today`, solange darin etwas offen ist, sonst die nächste mit Offenem.
    func movableWeek(on today: DayKey, completed: Set<UUID>) -> Int? {
        let first = max(0, today.days(since: start)) / 7
        return weeks.indices.first { index in index >= first && weeks[index].contains { !completed.contains($0.id) && $0.isSkipped != true } }
    }

    /// Frühester Montag, auf den diese Woche rücken kann: Davor dürfen nur leere Wochen wegfallen, und in die Vergangenheit geht nichts.
    func earliestStart(ofWeek week: Int, on today: DayKey) -> DayKey {
        let free = restWeeks(before: week)
        let limit = free == week ? today.monday : weekStart(week - free)
        return max(limit, today.monday)
    }

    private func restWeeks(before week: Int) -> Int { weeks.prefix(week).reversed().prefix(while: { $0.isEmpty }).count }

    /// Rückt `week` und alles danach auf den Montag `monday`. Was davor liegt, bleibt, und Erledigtes behält seinen Tag.
    /// `completed`: erledigte Einheiten, auch die nur durch ein Training belegten. Sie werden abgehakt, nach dem Verschieben fände sie der Abgleich nicht mehr.
    func moving(week: Int, to monday: DayKey, completed: Set<UUID>) -> TrainingPlan {
        guard weeks.indices.contains(week) else { return self }
        let steps = (monday.monday.number - weekStart(week).number) / 7
        guard steps != 0 else { return self }
        var next = self
        func keepDays(from first: Int) {
            for w in first..<weeks.count {
                for u in weeks[w].indices where completed.contains(weeks[w][u].id) || weeks[w][u].isDone {
                    next.weeks[w][u].doneOn = day(of: weeks[w][u], week: w); next.weeks[w][u].isDone = true
                }
            }
        }
        let hasPast = weeks[...week].contains { units in units.contains { completed.contains($0.id) || $0.isDone } } || restWeeks(before: week) < week
        if steps > 0 {
            if !hasPast {
                next.start = weekStart(steps)
            } else if weeks.count + steps <= Self.mostWeeks {
                keepDays(from: week)
                next.weeks.insert(contentsOf: Array(repeating: [], count: steps), at: week)
            } else {
                // Nach sehr langer Pause wüchse der Plan ins Endlose. Dann rückt er ganz, nur Erledigtes behält seinen Tag.
                keepDays(from: 0)
                next.start = weekStart(steps)
            }
        } else {
            let removed = min(-steps, restWeeks(before: week))
            keepDays(from: week)
            next.weeks.removeSubrange((week - removed)..<week)
            if !hasPast { next.start = weekStart(steps + removed) }
        }
        // Liegt eine Einheit wieder dort, wo sie erledigt wurde, braucht es das Datum nicht mehr.
        for w in next.weeks.indices {
            for u in next.weeks[w].indices where next.weeks[w][u].doneOn == DayKey(number: next.start.number + w * 7 + next.weeks[w][u].weekday - 1) { next.weeks[w][u].doneOn = nil }
        }
        return next
    }

    /// Tage, auf die sich eine offene Einheit legen lässt: ab heute bis zum Ende des Plans. `nil`: gar nicht.
    /// Die einzige einer Woche bleibt in ihrer Woche, und in oder über eine Ruhewoche geht es nicht: Sonst verschöben sich alle Nummern dahinter.
    func movableDays(for id: UUID, on today: DayKey) -> ClosedRange<DayKey>? {
        guard status == .active, let week = weeks.firstIndex(where: { units in units.contains { $0.id == id && !$0.isDone } }) else { return nil }
        var from = week, to = week
        if weeks[week].count > 1 {
            while from > 0, !isRest(from - 1) { from -= 1 }
            while to + 1 < weeks.count, !isRest(to + 1) { to += 1 }
        }
        let first = max(today, weekStart(from)), last = weekStart(to).adding(6)
        return first <= last ? first...last : nil
    }

    /// Legt eine offene Einheit auf einen anderen Tag des Plans. War sie ausgelassen, ist sie dort wieder dran.
    func moving(unit id: UUID, to day: DayKey) -> TrainingPlan {
        let target = day.number - start.number
        guard target >= 0, weeks.indices.contains(target / 7), let week = weeks.firstIndex(where: { units in units.contains { $0.id == id } }),
              let index = weeks[week].firstIndex(where: { $0.id == id }), !weeks[week][index].isDone, !isRest(target / 7) else { return self }
        var next = self, unit = next.weeks[week].remove(at: index)
        unit.weekday = target % 7 + 1; unit.isSkipped = nil; unit.doneOn = nil
        next.weeks[target / 7].append(unit)
        next.weeks[target / 7].sort { $0.weekday < $1.weekday }
        return next
    }

    /// Woche, ab der es nach einer Pause weitergeht: die, in der sie begann, oder die nächste mit Offenem. Davor Verpasstes bleibt verpasst.
    /// Ältere Dateien kennen den Tag nicht. Dann ist es die letzte mit erledigten Einheiten, oder die nächste, wenn dort nichts mehr offen ist.
    var trainingResumeWeek: Int {
        if let pausedOn {
            let first = max(0, pausedOn.days(since: start)) / 7
            if let week = weeks.indices.first(where: { index in index >= first && weeks[index].contains { !$0.isDone && $0.isSkipped != true } }) { return week }
        }
        guard let last = weeks.lastIndex(where: { week in week.contains { $0.isDone } }) else { return 0 }
        guard weeks[last].allSatisfy({ $0.isDone || $0.isSkipped == true }) else { return last }
        return weeks.indices.first { $0 > last && !weeks[$0].isEmpty } ?? last
    }

    /// Ein angehaltener Plan, der weitergeht. Verpasste Wochen werden Ruhewochen, die Woche, in der er stehen blieb, ist dann diese.
    func resumed(on today: DayKey) -> TrainingPlan {
        var plan = self
        plan.status = .active; plan.noteStatus(on: today)
        let week = trainingResumeWeek, isOpen = weeks.indices.contains(week) && weeks[week].contains { !$0.isDone && $0.isSkipped != true }
        return isOpen && weekStart(week) < today.monday ? plan.moving(week: week, to: today.monday, completed: doneUnits) : plan
    }
}
