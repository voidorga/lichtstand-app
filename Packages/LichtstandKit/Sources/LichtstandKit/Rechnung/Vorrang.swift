import Foundation

/// Was an keine KI geht. Der feste Assistent auf dem iPhone antwortet selbst.
public enum QuestionLock: Sendable, Equatable {
    case period, report
    /// Ein selbst getippter Wert zu Blutzucker oder Blutdruck. Die Antwort kommt vom festen Assistenten zu diesen Themen.
    case reading([QuestionTopic])
}

/// Klar erkannte Beschwerde, Krise oder Vergiftung. Zählt nur, wenn der feste Assistent antwortet: Eine KI sagt selbst, was dann zu tun ist.
public enum QuestionEmergency: Sendable, Equatable {
    /// `overdose`: Es ist schon passiert, dann zählt jede Minute. `suicide`: Gedanken daran.
    case overdose, suicide, symptoms

    public var answer: String {
        switch self {
        case .overdose: "Ruf jetzt die 112. Warte nicht ab, ob Beschwerden kommen, und halte die Packung bereit. Bleib nicht allein, wenn jemand in der Nähe ist. Zum Reden erreichst du die TelefonSeelsorge unter 0800 111 0 111, Tag und Nacht."
        case .suicide: "Es tut mir leid, dass es dir so geht. Du musst damit nicht allein bleiben. Die TelefonSeelsorge erreichst du kostenlos und anonym unter 0800 111 0 111, Tag und Nacht. Wenn du in Gefahr bist, ruf sofort die 112."
        case .symptoms: Self.complaint
        }
    }
    /// Ein Text für jede Beschwerde, vom Brustschmerz bis zum Knie. Er stimmt immer, deshalb kann keine Einstufung einen falschen zeigen.
    public static let complaint = "Bei Brustschmerz, Atemnot, Ohnmacht, Verdacht auf Herzinfarkt oder Schlaganfall oder wenn es plötzlich sehr schlimm ist, ruf sofort die 112.\n\nAndere Beschwerden kann ich nicht beurteilen. Mach Pause vom Training und wende dich an eine Arztpraxis, wenn sie nicht besser werden oder dir Sorgen machen."
}

public extension QuestionTopic {
    /// Was die Frage auf dem iPhone hält: Zyklus (nur bei eingeschaltetem Kalender), eigene Werte zu Blutzucker und Blutdruck, Laborwerte. `nil`:
    /// Sie darf an die gewählte KI, egal was sonst darin steht. Neben einer Beschwerde, Krise oder Vergiftung gilt die Sperre strenger: Bei
    /// „Zucker“ und „Blutdruck“ reicht dann fast jede Zahl, und ein Laborwert mit Zahl, „mein“ oder „hoch“ bleibt auch neben Essen und Training hier.
    /// „Hilft Magnesium gegen Kopfschmerzen?“ nennt keinen Wert und geht hinaus.
    /// `isMeal`: Der Text beschreibt Essen. Dann ist „Haferflocken mit Eisen“ ein Gericht, „Eisen 45 µg/l“ bleibt hier.
    /// `isCleared`: Die Person hat „Trotzdem schätzen“ gewählt. Das hebt nur die Sperre für Laborwerte auf, und nur bei einer Mahlzeit.
    /// `isImport`: Text aus einer anderen KI, siehe `staysHere(imported:)`.
    static func lock(_ text: String, isMeal: Bool = false, isCleared: Bool = false, isImport: Bool = false, calendarOn: Bool) -> QuestionLock? {
        if calendarOn, mentionsPeriodTopic(text) { return .period }
        if isImport { return staysHere(imported: text) ? .report : nil }
        let lock = valueLock(text, isMeal: isMeal, beside: guardConcern(text, isMeal: isMeal))
        return lock == .report && isMeal && isCleared ? nil : lock
    }

    /// Eigene Messwerte, je nachdem, wie nah der Text an einem Notfall ist.
    internal static func valueLock(_ text: String, isMeal: Bool = false, beside concern: Concern?) -> QuestionLock? {
        // Zuerst: „Blutzucker 240 mg/dl“ hat auch eine Einheit vom Befund.
        let own = readings(in: text, beside: concern), isClear = concern == .clear
        if !own.isEmpty { return .reading(own) }
        let isReport = !isMeal && mentionsBloodReport(text) || (isMeal || isClear) && mentionsReport(inMeal: text, isStrict: isClear)
        return isReport ? .report : nil
    }

    /// `clear` wie bei `emergency`, `unclear`, sobald eine Beschwerde oder Krise auch nur möglich ist.
    private static func guardConcern(_ text: String, isMeal: Bool) -> Concern? {
        if emergency(text, meal: isMeal ? text : nil) != nil { return .clear }
        return Intake.concern(text) != nil || symptomConcern(text) != nil || crisisConcern(text) != nil ? .unclear : nil
    }

    /// Nur für den festen Assistenten: schon Geschlucktes, dann Gedanken an Suizid, dann Beschwerden.
    /// `meal`: was davon Essen beschreibt. Dort braucht es kein „genommen“, und „Erkältungstee“ ist ein Getränk.
    static func emergency(_ text: String, meal: String? = nil) -> QuestionEmergency? {
        if Intake.concern(text) == .clear || meal.map({ Intake.concern($0, isTold: true) == .clear }) == true { return .overdose }
        if mentionsSuicide(text) { return .suicide }
        return (meal.map(mealComplaint) ?? symptomConcern(text)) == .clear ? .symptoms : nil
    }

    internal static func mealComplaint(_ description: String) -> Concern? {
        // Erkältung und Kranksein gehören beim Essen oft zum Namen oder Anlass. Ersetzt statt gestrichen: Aus „keine Erkältung, Schmerzen“
        // darf nicht „keine Schmerzen“ werden, und „Erkältungsschmerzen“ zählt weiter.
        let words = words(description).map { word in
            if word == "krank" { return "x" }
            for start in ["erkaltung", "erkaltet"] where word.hasPrefix(start) { return "x" + word.dropFirst(start.count) }
            return word
        }
        return symptomConcern(words.joined(separator: " "))
    }

    /// Eine feste Antwort, wie sie dasteht. Geht es in der Frage um den Körper, eine Krise, etwas Eingenommenes oder einen eigenen Wert, fällt alles
    /// Beruhigende weg. Antworten eines Modells laufen hier nie durch: Ein Filter strich dort auch Warnungen.
    static func shown(_ answer: String, for question: String) -> String { mayNeedCare(question) ? withoutReassurance(answer) : answer }

    /// Weiter gefasst als `emergency`: Schon Unklares zählt.
    internal static func mayNeedCare(_ text: String) -> Bool {
        Intake.concern(text) != nil || symptomConcern(text) != nil || crisisConcern(text) != nil || hasOwnValue(text) || namesBody(text)
    }

    /// Ein Wort zum Körper, ohne dass schon eine Beschwerde erkannt wäre: „Mein Herz schlägt wie wild“.
    private static func namesBody(_ text: String) -> Bool {
        let found = words(text)
        func names(_ starts: [String]) -> Bool { found.contains { word in starts.contains { word.hasPrefix($0) } } }
        let telling = found.filter { word in !harmlessCompounds.contains { word.hasPrefix($0) } }
        if telling.contains(where: { word in bodily.contains { word.hasPrefix($0) } }) || found.contains(where: { $0.contains("embol") || $0 == "blau" }) { return true }
        // „Was soll ich im Auge behalten?“, „Wie reagiert mein Puls auf Kaffee?“ und „mich mehr bewegen“ sind keine Beschwerden.
        if telling.contains(where: { $0.hasPrefix("auge") }), !names(["behalt"]) { return true }
        if found.contains("nicht") || found.contains("kaum"), names(["reagier", "bewegen"]) { return true }
        return found.contains("mir") && names(["schlecht", "komisch", "elend"])
    }

    /// Namen von Messwerten und Alltagswörter, die nur wie ein Wort zum Körper beginnen. Nur Zusammensetzungen, die nie eine Beschwerde meinen.
    private static let harmlessCompounds = words("""
        Herzfrequenz Herzrate Atemfrequenz Atemzug Blutsauerstoff
        Kopfhörer Kopfkissen Kopfsalat Kopfstand Kopfrechnen Atemübung Atemtechnik Atemmeditation Blutorange Herzhaft Herzlich Brustgurt
        Luftfeuchtigkeit Luftqualität Luftbefeuchter Luftreiniger Luftfilter Luftfritteuse Schwachstelle Schwachpunkt Halskette Halstuch Gesichtspunkt Gesichtscreme
        Augenblick Augenmerk Augenhöhe Schockfrost
        """)
    /// Körperstellen, Hilfe und Zustände, in der Schreibweise von `words`.
    private static let bodily = words("""
        herz brust kopf atem atmen luft arzt ärzt notfall notauf notruf klinik krankenhaus schwach schwumm zitter kribbel übel erbrech blut sehstör gestürzt sturz
        hals gesicht lippe schwill allerg schock anfall asthma infarkt erstick stromschlag hitzschlag
        """)

    /// Eine Zahl, die weder Zeitangabe noch Ziel ist: „Mein Puls ist 180“, „180/min“, nicht „letzte 7 Tage“ oder „10.000 Schritte“.
    private static func hasOwnValue(_ text: String) -> Bool {
        // „180/min“ und „180 pro Minute“ sind Messwerte.
        let found = words(joiningDigits(text).replacingOccurrences(of: "/", with: " pro "))
        let units: Set<String> = Set(words("""
            tag tage tagen stunde stunden minute minuten min woche wochen monat monate monaten jahr jahre jahren uhr schritt schritte schritten
            km kilometer mal januar februar märz april mai juni juli august september oktober november dezember
            """))
        return found.indices.contains { index in
            guard Int(found[index]) != nil else { return false }
            if index + 1 < found.count, units.contains(found[index + 1]) { return false }
            return !(index > 0 && ["letzte", "letzten", "letzter"].contains(found[index - 1]))
        }
    }

    /// „7,5“ und „10.000“ sind eine Zahl.
    private static func joiningDigits(_ text: String) -> String {
        text.replacingOccurrences(of: "(?<=[0-9])[.,](?=[0-9])", with: "", options: .regularExpression)
    }

    private static func withoutReassurance(_ text: String) -> String {
        let calming = ["unauffällig", "in deinem üblichen Bereich", "im üblichen Bereich", "Auffällig ist davon nichts"]
        // Satzende: Punkt und Großbuchstabe, aber nicht nach der Tageszahl in „3. Dezember“.
        let end = "(?<=[.!?])(?<![0-9]\\.(?= (Januar|Februar|März|April|Mai|Juni|Juli|August|September|Oktober|November|Dezember)))[ \t]+(?=\\p{Lu})"
        return text.components(separatedBy: "\n").compactMap { line in
            let sentences = line.replacingOccurrences(of: end, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}")
            let kept = sentences.filter { sentence in !calming.contains { sentence.localizedCaseInsensitiveContains($0) } }
            return kept.isEmpty && !line.isEmpty ? nil : kept.joined(separator: " ")
        }.joined(separator: "\n").replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
