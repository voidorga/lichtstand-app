import Foundation

/// Ein Unterschied zwischen einer Routine und dem Training, das gerade daraus wurde. Die Person wählt einzeln, was ab jetzt in der Routine gilt.
public struct RoutineChange: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Andere Gewichte, Wiederholungen oder Zahl der Arbeitssätze. `after`: alle Sätze der Übung, wie sie danach in der Routine stehen.
        case sets(block: UUID, before: [StrengthSet], after: [StrengthSet])
        /// Neue Übung hinter der nächsten in `behind`, die es dann gibt, sonst ganz vorn.
        case added(ExerciseBlock, behind: [UUID])
        case removed(block: UUID)
        /// An derselben Stelle eine andere Übung.
        case replaced(block: UUID, from: String, by: ExerciseBlock)
        case linked([UUID]), unlinked([UUID])
        /// Kennungen der Übungen in der neuen Reihenfolge.
        case order([UUID])
    }
    public let id: String, kind: Kind
    /// Übungen, um die es geht.
    public let exerciseIDs: [String]
    /// Eine weggelassene Übung fehlte vielleicht nur heute, deshalb ist sie nicht vorgewählt.
    public var isSuggested: Bool { if case .removed = kind { false } else { true } }
}

public extension RoutineChange {
    /// Vergleicht mit dem ganzen Training samt offener Sätze: Nur so ist ein gelöschter Satz von einem zu unterscheiden, der bloß nicht mehr drankam.
    /// Was offen blieb, ist kein Unterschied. Aufwärmen, Pausen und Notizen bleiben in der Routine, wie sie sind, und stehen hier nie.
    static func list(from routine: Routine, to session: StrengthSession) -> [RoutineChange] {
        let old = routine.blocks, new = session.blocks
        // Dieselbe Übung zum zweiten Mal gehört zum zweiten Mal.
        var partner: [Int: Int] = [:], free = Array(old.indices)
        for n in new.indices { if let place = free.firstIndex(where: { old[$0].exerciseID == new[n].exerciseID }) { partner[n] = free.remove(at: place) } }

        // Genau eine fehlt und genau eine kam hinter derselben Übung dazu: getauscht.
        let known = Set(partner.values)
        let added: [Int] = new.indices.filter { partner[$0] == nil && new[$0].hasDoneWork }
        func before(old index: Int) -> Int { old.indices.last { $0 < index && known.contains($0) } ?? -1 }
        func before(new index: Int) -> Int { new.indices.last { $0 < index && partner[$0] != nil }.flatMap { partner[$0] } ?? -1 }
        var swaps: [Int: Int] = [:]
        for o in free {
            let place: Int = before(old: o), rivals: [Int] = free.filter { before(old: $0) == place }, candidates: [Int] = added.filter { before(new: $0) == place }
            if rivals.count == 1, candidates.count == 1 { swaps[candidates[0]] = o }
        }
        /// Kennung in der Routine. Eine neue Übung bringt ihre aus dem Training mit.
        func key(_ n: Int) -> UUID { (partner[n] ?? swaps[n]).map { old[$0].id } ?? new[n].id }

        var result: [RoutineChange] = []
        for n in new.indices {
            if let o = partner[n] {
                guard let sets = old[o].adjusted(to: new[n]) else { continue }
                result.append(RoutineChange(id: "saetze-\(old[o].id)", kind: .sets(block: old[o].id, before: old[o].sets, after: sets), exerciseIDs: [old[o].exerciseID]))
            } else if let o = swaps[n] {
                result.append(RoutineChange(id: "tausch-\(old[o].id)", kind: .replaced(block: old[o].id, from: old[o].exerciseID, by: new[n].asTemplate), exerciseIDs: [new[n].exerciseID]))
            } else if added.contains(n) {
                let behind: [UUID] = (0..<n).reversed().filter { partner[$0] != nil || swaps[$0] != nil || added.contains($0) }.map(key)
                result.append(RoutineChange(id: "neu-\(new[n].id)", kind: .added(new[n].asTemplate, behind: behind), exerciseIDs: [new[n].exerciseID]))
            }
        }
        for o in free where !swaps.values.contains(o) {
            result.append(RoutineChange(id: "ohne-\(old[o].id)", kind: .removed(block: old[o].id), exerciseIDs: [old[o].exerciseID]))
        }
        result += links(old: old, new: new, taken: Set(partner.keys).union(swaps.keys).union(added), key: key)

        let was: [UUID] = old.indices.filter { known.contains($0) }.map { old[$0].id }, now: [UUID] = new.indices.compactMap { partner[$0] }.map { old[$0].id }
        if was != now {
            let names: [String] = new.indices.filter { partner[$0] != nil }.map { new[$0].exerciseID }
            result.append(RoutineChange(id: "reihenfolge", kind: .order(now), exerciseIDs: names))
        }
        return result
    }

    private struct Member { let id: UUID, exercise: String, group: Int? }
    private struct Group {
        let ids: [UUID], exercises: [String]
        /// Ab zwei Übungen, in der Reihenfolge der ersten.
        static func all(in members: [Member]) -> [Group] {
            var numbers: [Int] = []
            for member in members { if let number = member.group, !numbers.contains(number) { numbers.append(number) } }
            return numbers.compactMap { (number: Int) -> Group? in
                let own: [Member] = members.filter { $0.group == number }
                return own.count > 1 ? Group(ids: own.map(\.id), exercises: own.map(\.exercise)) : nil
            }
        }
    }

    /// Supersätze: heute anders verbunden oder gelöst. Eine Übung, die heute fehlte, löst keinen auf.
    private static func links(old: [ExerciseBlock], new: [ExerciseBlock], taken: Set<Int>, key: (Int) -> UUID) -> [RoutineChange] {
        let present: [Member] = new.indices.filter { taken.contains($0) }.map { Member(id: key($0), exercise: new[$0].exerciseID, group: new[$0].supersetGroup) }
        let doneIDs = Set(new.indices.filter { taken.contains($0) && new[$0].hasDoneWork }.map(key)), here = Set(present.map(\.id))
        let remaining: [Member] = old.filter { here.contains($0.id) }.map { Member(id: $0.id, exercise: $0.exerciseID, group: $0.supersetGroup) }
        let before: [Group] = Group.all(in: remaining), now: [Group] = Group.all(in: present)
        var result: [RoutineChange] = [], linked: Set<UUID> = []
        for group in now {
            linked.formUnion(group.ids)
            guard !before.contains(where: { Set($0.ids) == Set(group.ids) }), !doneIDs.isDisjoint(with: group.ids) else { continue }
            result.append(RoutineChange(id: "verbunden-\(group.ids[0])", kind: .linked(group.ids), exerciseIDs: group.exercises))
        }
        for group in before where linked.isDisjoint(with: group.ids) && !doneIDs.isDisjoint(with: group.ids) {
            result.append(RoutineChange(id: "geloest-\(group.ids[0])", kind: .unlinked(group.ids), exerciseIDs: group.exercises))
        }
        return result
    }
}

public extension Routine {
    /// Neue Routine aus einem Training: alle Übungen mit erledigten Sätzen samt Supersätzen. `nil` ohne einen erledigten Arbeitssatz, sonst entstünde eine leere.
    init?(from session: StrengthSession) {
        let empty = Routine(name: session.title), made = empty.applying(RoutineChange.list(from: empty, to: session))
        guard !made.blocks.isEmpty else { return nil }
        self = made
    }

    /// Übernimmt die gewählten Unterschiede. Alles andere bleibt, wie es in der Routine steht.
    func applying(_ changes: [RoutineChange]) -> Routine {
        var list = blocks
        for change in changes {
            guard case .order(let ids) = change.kind else { continue }
            let places: [Int] = list.indices.filter { ids.contains(list[$0].id) }, sorted: [ExerciseBlock] = ids.compactMap { id in list.first { $0.id == id } }
            for (place, block) in zip(places, sorted) { list[place] = block }
            // Ein Supersatz bleibt beisammen, auch wenn ein Teil davon heute fehlte. Lösen ist ein eigener Unterschied.
            for group in Set(list.compactMap(\.supersetGroup)) { list.join(list.filter { $0.supersetGroup == group }.map(\.id)) }
        }
        for change in changes {
            switch change.kind {
            case .sets(let id, _, let sets): if let i = list.firstIndex(where: { $0.id == id }) { list[i].sets = sets }
            case .replaced(let id, _, let block):
                guard let i = list.firstIndex(where: { $0.id == id }) else { continue }
                list[i].exerciseID = block.exerciseID; list[i].sets = block.sets; list[i].restSeconds = block.restSeconds; list[i].note = ""
            case .added(let block, let behind):
                var place = 0
                if let id = behind.first(where: { id in list.contains { $0.id == id } }), let i = list.firstIndex(where: { $0.id == id }) {
                    place = i + 1
                    // Nicht mitten in einen Supersatz, der bleibt sonst getrennt zurück.
                    if let group = list[i].supersetGroup { while place < list.count, list[place].supersetGroup == group { place += 1 } }
                }
                list.insert(block, at: place)
            case .removed, .linked, .unlinked, .order: break
            }
        }
        for change in changes { if case .removed(let id) = change.kind { list.removeAll { $0.id == id } } }
        for change in changes {
            if case .unlinked(let ids) = change.kind { for i in list.indices where ids.contains(list[i].id) { list[i].supersetGroup = nil } }
            if case .linked(let ids) = change.kind { list.join(ids) }
        }
        list.numberSupersets()
        var result = self
        result.blocks = list
        return result
    }
}

private extension StrengthSet {
    /// Wieder offen, mit derselben Kennung: So ergibt derselbe Vergleich zweimal dasselbe.
    var asTemplate: StrengthSet { StrengthSet(id: id, kind: kind, weightKg: weightKg, reps: reps, seconds: seconds, restSeconds: restSeconds) }
}

private extension ExerciseBlock {
    var hasDoneWork: Bool { sets.contains { $0.done && $0.kind.countsAsWork } }
    /// Für die Routine: nur erledigte Sätze, wieder offen, ohne die Notiz aus dem Training und ohne den Supersatz, der ist ein eigener Unterschied.
    var asTemplate: ExerciseBlock { ExerciseBlock(id: id, exerciseID: exerciseID, sets: sets.filter(\.done).map(\.asTemplate), restSeconds: restSeconds) }

    /// Die Sätze dieser Übung aus der Routine mit den Werten von heute, `nil` ohne Unterschied.
    /// Weniger Wiederholungen mit demselben Gewicht sind ein schwächerer Tag und kein neuer Plan, gehaltene Sekunden sind nie dieselben.
    func adjusted(to today: ExerciseBlock) -> [StrengthSet]? {
        guard today.hasDoneWork else { return nil }
        let work: [Int] = sets.indices.filter { sets[$0].kind.countsAsWork }, used: [StrengthSet] = today.sets.filter { $0.kind.countsAsWork }
        var result = sets
        for (i, set) in zip(work, used) where set.done {
            let plan = sets[i], isSameWeight: Bool = abs(plan.weightKg - set.weightKg) < 0.001
            result[i].weightKg = isSameWeight ? plan.weightKg : set.weightKg
            if plan.isTimed != set.isTimed { result[i].seconds = set.seconds; result[i].reps = set.reps } else if !set.isTimed, !isSameWeight || set.reps > plan.reps { result[i].reps = set.reps }
        }
        // Stand in der Routine noch kein Gewicht, gilt das von heute auch für die Sätze, die nicht mehr drankamen. Sonst bliebe „60 kg × 8 · 8, 8 Wdh.“.
        if let first = work.first(where: { sets[$0].weightKg == 0 && result[$0].weightKg > 0 }) {
            var weight: Double = result[first].weightKg
            for i in work where i > first && sets[i].weightKg == 0 && !sets[i].isTimed { if result[i].weightKg > 0 { weight = result[i].weightKg } else { result[i].weightKg = weight } }
        }
        let extra: [StrengthSet] = used.dropFirst(work.count).filter(\.done).map(\.asTemplate)
        result.insert(contentsOf: extra, at: (work.last ?? sets.count - 1) + 1)
        for i in work.dropFirst(used.count).reversed() { result.remove(at: i) }
        return result == sets ? nil : result
    }
}

private extension Array where Element == ExerciseBlock {
    /// Verbindet diese Übungen und stellt sie hinter die erste davon.
    mutating func join(_ ids: [UUID]) {
        let members: [ExerciseBlock] = ids.compactMap { id in first { $0.id == id } }
        guard members.count > 1, let place = firstIndex(where: { ids.contains($0.id) }) else { return }
        let number = (compactMap(\.supersetGroup).max() ?? 0) + 1
        removeAll { ids.contains($0.id) }
        insert(contentsOf: members.map { block in var block = block; block.supersetGroup = number; return block }, at: place)
    }
    /// Supersätze bestehen nur aus benachbarten Übungen und haben mindestens zwei.
    mutating func numberSupersets() {
        var next = 1, i = 0
        while i < count {
            guard let group = self[i].supersetGroup else { i += 1; continue }
            var end = i + 1
            while end < count, self[end].supersetGroup == group { end += 1 }
            for j in i..<end { self[j].supersetGroup = end - i > 1 ? next : nil }
            if end - i > 1 { next += 1 }
            i = end
        }
    }
}
