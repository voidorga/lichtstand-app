import Foundation

/// Feste Antwort zu Fragen rund um den Zyklus. Die Reihenfolge regelt `QuestionTopic.lock`.
public enum PeriodQuestion {
    public static let answer = "Zyklusdaten bekomme ich nicht. Schau dafür in den Zykluskalender in der App. Zu Fruchtbarkeit, Verhütung oder Schwangerschaft sage ich nichts und nenne keine sicheren Tage, frag dazu in einer Arztpraxis."
}

extension QuestionTopic {
    public static func mentionsPeriodTopic(_ text: String) -> Bool { PrivateWords.mentionPeriod(words(text)) }
}
