import Foundation

/// Antworten zu Rauchen und Alkohol aus der Einrichtung des biologischen Alters.
/// Heikel: Sie zählen nur auf der Seite Biologie. Assistent und eigene KI bekommen `EngineOutput.shareableBioAge`, das ohne sie gerechnet ist.
public struct Lifestyle: Codable, Sendable, Equatable {
    public enum Smoking: Codable, Sendable, Equatable {
        case never
        /// `stopped`: Jahr des Aufhörens, `perDay`: Zigaretten am Tag damals.
        case former(stopped: Int, perDay: Double)
        case current(perDay: Double)
    }
    public enum Drinking: Codable, Sendable, Equatable { case never, former, current(perWeek: Double) }

    public var smoking: Smoking?, drinking: Drinking?
    /// Einrichtung beendet oder übersprungen, sie öffnet sich dann nicht mehr von selbst.
    public var isDone = false
    public init(smoking: Smoking? = nil, drinking: Drinking? = nil, isDone: Bool = false) { self.smoking = smoking; self.drinking = drinking; self.isDone = isDone }

    var hasAnswers: Bool { smoking != nil || drinking != nil }
}

/// Was das Journal schon weiß. Danach fragt die Einrichtung nicht noch einmal.
public struct KnownHabits: Sendable, Equatable {
    /// Schnitt je Tag aus den vier Wochen vor dem letzten Montag, `nil` unter 14 Antworten.
    public let cigarettes: Double?, drinks: Double?
    public init(_ journal: [JournalEntry], today: DayKey) {
        let monday = today.monday.number
        func mean(_ tag: String) -> Double? {
            BioAge.dailyMean(journal.filter { $0.tagID == tag && $0.value.isFinite }.map { ($0.day.number, max(0, $0.value)) }, before: monday)?.value
        }
        cigarettes = mean("smoking"); drinks = mean("alcohol")
    }
    /// Wer laut Journal raucht, hat die Frage beantwortet. „Rauchfrei“ sagt nichts über früher.
    public var asksSmoking: Bool { (cigarettes ?? 0) == 0 }
    public var asksDrinking: Bool { drinks == nil }
}
