import Foundation

/// Einträge zu Krafttrainings, die in Apple Health noch stehen, für die Person aber nicht mehr gelten. Löschen darf jeden nur das Gerät, das ihn geschrieben hat,
/// und manchmal geht es erst später. Bis dahin zählt er hier trotzdem nicht.
public struct HiddenEntries: Sendable, Equatable {
    /// Kennungen der Krafttrainings, deren Eintrag von der Uhr oder von diesem iPhone nicht mehr gilt.
    let watch: Set<UUID>, phone: Set<UUID>

    /// `closed`: hier gelöscht oder verworfen. `sessions`: Nach dem Verschieben gilt nur der Eintrag des iPhones. `deletions`: was noch gelöscht werden muss.
    public init(closed: ClosedTrainings, deletions: OpenDeletions, sessions: [StrengthSession]) {
        let open = deletions.orders.filter { $0.applies(to: sessions) }
        watch = closed.removed.union(sessions.filter(\.keepsOwnEntry).map(\.id)).union(open.filter { $0.scope == .training }.map(\.id))
        phone = Set(open.map(\.id))
    }

    /// Ohne bekannte Quelle bleibt ein Eintrag stehen.
    public func hides(sessionID: UUID?, isFromThisPhone: Bool?) -> Bool {
        guard let sessionID, let isFromThisPhone else { return false }
        return (isFromThisPhone ? phone : watch).contains(sessionID)
    }
}

/// Ein einzelnes Training aus Apple Health, soweit das Aussortieren es braucht.
public struct RawWorkout: Sendable {
    public let id: UUID, start: Date, end: Date
    public let source: String, isWatch: Bool, sessionID: UUID?, isFromThisPhone: Bool
    public init(id: UUID, start: Date, end: Date, source: String, isWatch: Bool, sessionID: UUID?, isFromThisPhone: Bool) {
        self.id = id; self.start = start; self.end = end; self.source = source; self.isWatch = isWatch; self.sessionID = sessionID; self.isFromThisPhone = isFromThisPhone
    }
}

/// Dasselbe Training aus zwei Quellen (Uhr und importierende App) darf nur einmal belasten. Reine Rechnung ohne HealthKit.
public enum WorkoutMerge {
    /// Welche Trainings bleiben. Was nicht mehr gilt, fällt vor dem Vergleich weg: Sonst verdrängte der Eintrag der Uhr den gültigen des iPhones,
    /// verschwände danach selbst, und das Training wäre ganz weg.
    public static func kept(_ all: [RawWorkout], hidden: HiddenEntries) -> Set<UUID> {
        func rank(_ workout: RawWorkout) -> Int { (workout.isWatch ? 2 : 0) + (workout.sessionID != nil ? 1 : 0) }
        var kept: [RawWorkout] = []
        for workout in all.filter({ !hidden.hides(sessionID: $0.sessionID, isFromThisPhone: $0.isFromThisPhone) }).sorted(by: { rank($0) > rank($1) }) {
            let isCopy = kept.contains { $0.source != workout.source && overlapShare((workout.start, workout.end), ($0.start, $0.end)) > 0.7 }
            if !isCopy { kept.append(workout) }
        }
        return Set(kept.map(\.id))
    }

    /// Anteil der Überlappung am kürzeren der beiden Zeiträume, 0…1.
    public static func overlapShare(_ a: (Date, Date), _ b: (Date, Date)) -> Double {
        let shared = min(a.1, b.1).timeIntervalSince(max(a.0, b.0))
        let shorter = min(a.1.timeIntervalSince(a.0), b.1.timeIntervalSince(b.0))
        return shorter > 0 ? max(0, shared) / shorter : 0
    }
}

public extension [DayKey: DayRecord] {
    /// Noch einmal auf dem gelesenen Stand: Seit dem Lesen kann die Person etwas gelöscht oder verschoben haben.
    mutating func hide(_ hidden: HiddenEntries) {
        func isGone(_ workout: Workout) -> Bool { hidden.hides(sessionID: workout.strengthSessionID, isFromThisPhone: workout.isFromThisPhone) }
        for (day, record) in self where record.workouts.contains(where: isGone) { self[day]?.workouts.removeAll(where: isGone) }
    }
}
