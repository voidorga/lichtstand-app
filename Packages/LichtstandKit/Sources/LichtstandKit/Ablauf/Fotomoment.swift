import Foundation

/// Wann im Training ein Foto entstand. Es entsteht jedes Mal neu aus den Satzzeiten und steht in keiner Datei.
public enum PhotoMoment: Equatable, Sendable {
    /// Vor dem Beginn oder nach dem Ende, etwa bei einem ausgewählten Foto.
    case beforeTraining, afterTraining
    case beforeFirstSet, working(exerciseID: String), resting(exerciseID: String), afterLastSet
    /// Den Sätzen fehlen die Zeiten.
    case unknown
}

public extension StrengthSession {
    func photoMoment(at date: Date) -> PhotoMoment {
        if date < start { return .beforeTraining }
        if let end, date > end { return .afterTraining }
        if let running = runningSet, date >= running.start, let block = blocks.first(where: { $0.sets.contains { $0.id == running.setID } }) {
            return .working(exerciseID: block.exerciseID)
        }
        var before: (end: Date, exerciseID: String)?, after: (end: Date, start: Date?, exerciseID: String)?, hasGap = false
        for block in blocks {
            for set in block.sets where set.done {
                guard let finished = set.finishedAt else { hasGap = true; continue }
                if finished <= date { if finished >= before?.end ?? finished { before = (finished, block.exerciseID) } }
                else if finished < after?.end ?? .distantFuture { after = (finished, set.startedAt, block.exerciseID) }
            }
        }
        if let after {
            // Ohne seinen Beginn bliebe offen, ob der nächste Satz schon lief.
            guard let begins = after.start else { return .unknown }
            if begins <= date { return .working(exerciseID: after.exerciseID) }
        }
        if hasGap { return .unknown }
        guard let before else { return .beforeFirstSet }
        let isLast = after == nil && runningSet == nil && (end != nil || !blocks.contains { $0.sets.contains { !$0.done } })
        return isLast ? .afterLastSet : .resting(exerciseID: before.exerciseID)
    }
}
