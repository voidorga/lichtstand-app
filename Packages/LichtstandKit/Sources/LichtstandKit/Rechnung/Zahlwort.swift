import Foundation

/// Zahlwörter wie „fünfundachtzig“. Eine Quelle für die Karten vom Assistenten und für eigene Messwerte in einer Frage. Erwartet Kleinbuchstaben mit Umlauten.
public enum NumberWord {
    private static let part = "(?:eins|ein|zwei|zwo|drei|vier|fünf|fuenf|sechs|sech|sieben|sieb|acht|neun|zehn|elf|zwölf|zwoelf|zwanzig|drei(?:ß|ss)ig|vierzig|fünfzig|sechzig|siebzig|achtzig|neunzig|hundert|tausend|million(?:en)?)"
    /// Aus Zahlwörtern gebaut, etwa „fünfundachtzig“, „dreizehn“, „dritte“, „zweimal“ und „Dreitagesschnitt“.
    private static let spoken: String = {
        let ending = #"(?:s?te[nmrs]?|e[nrs]?|mal|malig\p{L}*|fach\p{L}*|tel\p{L}*|drittel\p{L}*|prozent\p{L}*|(?:tag|täg|nacht|nächt|woche|wöch|stund|stünd|minut|minüt|jahr|jähr)\p{L}*)"#
        return "^(?:dritt(?:e[nmrs]?|el\\p{L}*)|dutzend\\p{L}*|halb(?:(?:stund|stünd|tag|täg|jahr|jähr|ier)\\p{L}*)?|\(part)(?:(?:und)?\(part))*(?:einhalb)?\(ending)?)$"
    }()
    /// „einmal“ und „einfach“ sind keine Zahlen.
    private static let harmless = #"^ein(?:mal|malig\p{L}*|fach\p{L}*|e[nmrs]?|te[nr]?)?$"#

    /// Alles, was aus einem Zahlwort gebaut ist, auch „dritte“ und „zweimal“.
    public static func isBuilt(_ word: String) -> Bool { matches(word, spoken) && !matches(word, harmless) }
    /// Nur die Zahl selbst: „fünfundvierzig“, nicht „dritte“ oder „achte“.
    static func isPlain(_ word: String) -> Bool { matches(word, "^\(part)(?:(?:und)?\(part))*$") && !matches(word, harmless) }
    /// Unter zehn, meist eine Anzahl: „zwei Zucker“.
    static func isSmall(_ word: String) -> Bool { matches(word, "^(?:eins|zwei|zwo|drei|vier|fünf|fuenf|sechs|sieben|acht|neun)$") }

    private static func matches(_ word: String, _ pattern: String) -> Bool { word.precomposedStringWithCanonicalMapping.range(of: pattern, options: .regularExpression) != nil }
}
