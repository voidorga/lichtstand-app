import Foundation

/// Was an Claude geht, in den Worten der Zustimmung. Ein Test ordnet jeden Block einer fertigen Anfrage einem dieser Fälle zu.
/// Kommt etwas dazu, braucht es hier einen Satz und in `since` die nächste Nummer. Senden darf man es nur, wenn `ClaudeConsent.covers` ja sagt.
public enum SharedWithClaude: Sendable, CaseIterable {
    private static let period = "in der Regel nach 30 Tagen"
    /// Wie lange Anthropic etwas behält. Die einzige Quelle dafür, damit sich zwei Seiten nie widersprechen.
    public static let deletion = "Anthropic löscht die Nachrichten \(period)."
    /// Für die Zustimmung, mit der Ausnahme.
    public static let deletionInFull = "Anthropic löscht sie \(period), nur bei einem Verstoß gegen die Nutzungsregeln später."

    case talk, day, page, reads, person, goal, memory, photo, food, research, checkIns, cards, plan

    public var text: String {
        switch self {
        case .talk: "Deine Frage und das laufende Gespräch, auch ob du einen Vorschlag übernimmst"
        case .day: "Eine Übersicht deines heutigen Tages mit Uhrzeit, z. B. Schlaf mit Beginn und Ende, Erholung, Training und Journal"
        case .page: "Welche Seite du zuletzt offen hattest"
        case .reads: "Weitere Werte, auch von früheren Tagen, die der Assistent für deine Frage liest, und wie viele Journal-Einträge du nicht freigegeben hast"
        case .person: "Dein Alter und Geschlecht"
        case .goal: "Dein Ziel aus dem Profil, bei jedem Gespräch"
        case .memory: "Was der Assistent sich über dich merkt, und dein Wunsch, wie er mit dir reden soll"
        case .photo: "Fotos, die du im Gespräch anhängst, z. B. von Essen, einer Speisekarte oder einem Trainingsplan"
        case .food: "Beschreibungen und Fotos von Essen, die du schätzen lässt"
        case .research: "Fragen für die Suche im Netz, jede erst, wenn du „Suchen“ antippst"
        case .checkIns: "Die Aufgabe eines Check-ins, bei jedem Öffnen neu, zusammen mit denselben Angaben wie bei einer Frage, und Namen, Zeiten und Aufgaben aller Check-ins, wenn der Assistent sie nachliest"
        case .cards: "Falls du „Karten vom Assistenten“ einschaltest: höchstens zweimal am Tag dein heutiger Tag und Mittelwerte der letzten Wochen, auch ohne dass du etwas fragst"
        case .plan: "Für einen Trainingsplan mit KI: Ziel, Tage, Dauer und Ausrüstung und deine Trainings der letzten Wochen mit Übungen, Sätzen und Gewichten. Lässt du etwas ändern, auch dein Wunsch und der ganze Entwurf: Wochen, Tage, Sportarten, Dauer, Pausen und die Namen von Trainings und Routinen"
        }
    }

    /// Mit welcher Fassung der Zustimmung es dazukam.
    public var since: Int {
        switch self {
        case .talk, .day, .page, .reads, .person, .food: 1
        case .memory: 2
        case .photo, .research, .checkIns, .cards: 3
        case .goal: 4
        case .plan: 5
        }
    }
}

/// Wozu die Person bei Claude ja gesagt hat. Eine ältere Fassung ab `oldestValid` gilt weiter, nur was danach dazukam, wartet auf ein neues Ja.
public struct ClaudeConsent: Sendable, Equatable {
    public static let latest = SharedWithClaude.allCases.map(\.since).max() ?? 1
    static let oldestValid = 3
    /// `nil`: nie zugestimmt oder zurückgezogen.
    public let number: Int?
    /// `given`: alle Fassungen, die auf diesem iPhone gespeichert sind.
    public init(given: [Int] = []) { number = given.max() }

    public static let full = ClaudeConsent(given: [latest])
    /// Reicht, um Claude überhaupt zu fragen.
    public var isValid: Bool { number.map { $0 >= Self.oldestValid } ?? false }
    public func covers(_ block: SharedWithClaude) -> Bool { isValid && block.since <= (number ?? 0) }
    /// Ein Ja, das nur diesen Block nannte. Was danach dazukam, wartet weiter.
    public func adding(_ block: SharedWithClaude) -> ClaudeConsent { ClaudeConsent(given: [number ?? 0, block.since]) }
}
