import Foundation

/// Zwei Änderungen am selben Plan, die spätere noch mit dem Stand von vor der ersten: Übertragen wird je Einheit nur, was sich gegenüber
/// `before` geändert hat. Ändern beide dieselbe Einheit, gewinnt die spätere (`mine`). Haken behalten den Stand von `now`.
enum PlanMerge {
    /// `base` und `mine`: welche Woche es vorher und in der späteren Änderung ist, `nil`: dort gibt es sie nicht.
    private struct Week { let base: Int?; var mine: Int?, units: [PlannedWorkout], wasGone = false }
    private typealias Place = (week: Int, unit: PlannedWorkout)

    static func weeks(_ mine: [[PlannedWorkout]], since before: [[PlannedWorkout]], onto now: [[PlannedWorkout]]) -> [[PlannedWorkout]] {
        let old = places(before), kept = places(mine), current = places(now)
        func keepingTick(_ unit: PlannedWorkout) -> PlannedWorkout {
            guard let was = old[unit.id], let there = current[unit.id], there.unit.isDone != was.unit.isDone else { return unit }
            var next = unit
            next.isDone = there.unit.isDone
            // Der Tag des Trainings gehört zum Haken. Hat die spätere Änderung die Woche verschoben, steht er dort schon.
            next.doneOn = next.isDone ? there.unit.doneOn ?? next.doneOn : nil
            return next
        }
        // Inzwischen kamen höchstens Haken dazu: Dann gilt der Plan genau so, wie er auf der Seite stand, auch in seiner Reihenfolge.
        if withoutTicks(now) == withoutTicks(before) { return mine.map { $0.map(keepingTick) } }

        let mineBase = align(mine, to: before), nowBase = align(now, to: before)
        var result = now.indices.map { Week(base: nowBase[$0], mine: nil, units: now[$0]) }

        for m in mine.indices {
            if let base = mineBase[m], let i = result.firstIndex(where: { $0.base == base }) { result[i].mine = m; continue }
            // Neu, oder inzwischen gelöscht. Dann bleibt sie nur, wenn die spätere Änderung etwas darin will. Neue Wochen der ersten Änderung stehen davor.
            var place = result.lastIndex { week in week.mine.map { $0 < m } ?? false }.map { $0 + 1 } ?? 0
            while place < result.count, result[place].base == nil, result[place].mine == nil { place += 1 }
            result.insert(Week(base: mineBase[m], mine: m, units: [], wasGone: mineBase[m] != nil), at: place)
        }

        func remove(_ id: UUID) { for i in result.indices { result[i].units.removeAll { $0.id == id } } }
        for id in old.keys where kept[id] == nil { remove(id) }
        for m in mine.indices {
            for unit in mine[m] {
                if let was = old[unit.id], unit == was.unit, mineBase[m] == was.week { continue }
                let next = keepingTick(unit)
                guard let i = result.firstIndex(where: { $0.mine == m }) else { continue }
                if let u = result[i].units.firstIndex(where: { $0.id == unit.id }), result[i].units[u].weekday == next.weekday { result[i].units[u] = next; continue }
                remove(unit.id)
                let place = result[i].units.firstIndex { $0.weekday > next.weekday } ?? result[i].units.count
                result[i].units.insert(next, at: place)
            }
        }
        // Eine Woche verschwindet, wenn eine der beiden sie gelöscht hat und die andere nichts Neues hineingelegt hat.
        let merged = result.filter { week in !week.units.isEmpty || !(week.wasGone || (week.base != nil && week.mine == nil)) }.map(\.units)
        // Haben beide zusammen alles gelöscht, unterbleibt die spätere Löschung: Einen Plan ohne Einheiten lässt auch die Seite nicht sichern.
        return merged.allSatisfy { $0.isEmpty } ? now : merged
    }

    private static func withoutTicks(_ weeks: [[PlannedWorkout]]) -> [[PlannedWorkout]] {
        weeks.map { week in week.map { var unit = $0; unit.setDone(false); return unit } }
    }

    private static func places(_ weeks: [[PlannedWorkout]]) -> [UUID: Place] {
        var result: [UUID: Place] = [:]
        for (index, week) in weeks.enumerated() { for unit in week { result[unit.id] = (index, unit) } }
        return result
    }

    /// Wochen haben keine Kennung. Dieselbe ist es, wenn sie Einheiten teilen, sonst zählt die Reihenfolge. Je Woche die von `before`, `nil`: neu.
    private static func align(_ weeks: [[PlannedWorkout]], to before: [[PlannedWorkout]]) -> [Int?] {
        let new = weeks.map { Set($0.map(\.id)) }, old = before.map { Set($0.map(\.id)) }
        func score(_ a: Set<UUID>, _ b: Set<UUID>) -> Int {
            let shared = a.intersection(b).count
            if shared > 0 { return 100 * shared }
            return a.isEmpty && b.isEmpty ? 3 : 1
        }
        var best = Array(repeating: Array(repeating: 0, count: old.count + 1), count: new.count + 1)
        for i in new.indices {
            for j in old.indices {
                let pair = best[i][j] + score(new[i], old[j])
                best[i + 1][j + 1] = max(pair, best[i][j + 1], best[i + 1][j])
            }
        }
        var result = [Int?](repeating: nil, count: new.count), i = new.count, j = old.count
        while i > 0, j > 0 {
            if best[i][j] == best[i - 1][j - 1] + score(new[i - 1], old[j - 1]) { result[i - 1] = j - 1; i -= 1; j -= 1 }
            else if best[i][j] == best[i - 1][j] { i -= 1 } else { j -= 1 }
        }
        return result
    }
}
