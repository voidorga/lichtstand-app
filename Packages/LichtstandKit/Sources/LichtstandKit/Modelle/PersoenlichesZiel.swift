import Foundation

/// „Mein Ziel“ aus dem Profil: ein Satz wie eine Bio, ohne Datum. Lesen dürfen ihn nur das Profil und der eigene Assistent, nie eine verbundene KI,
/// Widgets, Uhr oder Mitteilungen.
public struct PersonalGoal: Codable, Sendable, Equatable {
    /// Zählt Codepunkte wie `Memory.longest`.
    public static let longest = 120
    public let text: String
    /// `nil`, wenn nichts dasteht: Dann gibt es kein Ziel.
    public init?(_ typed: String) {
        text = Memory.tidied(Self.cut(Memory.tidied(typed)))
        if text.isEmpty { return nil }
    }
    /// Kürzt beim Tippen, ohne ein Zeichen zu zerteilen.
    public static func cut(_ typed: String) -> String {
        var count = 0
        return String(typed.prefix { count += $0.unicodeScalars.count; return count <= longest })
    }
    /// Nennt etwas Geschütztes wie Zyklus, Laborwerte, Blutdruck oder Wecker. Dann kennt auch der Assistent den Satz nicht.
    /// Bei jeder Ausgabe neu gefragt: Der Satz kann vor einer strengeren Wortliste entstanden sein.
    public var staysHere: Bool { PrivateWords.hide(sentence: text) }
    /// Worum es dann geht, für den Hinweis am Feld und auf der Karte.
    public static let protected = "Laborwerte, Blutdruck, Blutzucker, Zyklus oder Wecker"

    /// Nimmt den Satz aus einer Kopie der Profildatei. Alles andere bleibt Byte für Byte, auch in einer beschädigten oder abgerissenen Datei.
    /// `nil`: Es steht keiner darin.
    static func removed(from copy: Data) -> Data? {
        // Latin-1 bildet jedes Byte auf genau ein Zeichen ab, so geht auch ungültiges UTF-8 nicht verloren.
        guard let text = String(data: copy, encoding: .isoLatin1) else { return nil }
        let pattern = #""personalGoal"\s*:\s*\{\s*"text"\s*:\s*"(?:[^"\\]|\\.)*+(?:"\s*\}?)?"#
        let rest = text.replacingOccurrences(of: pattern, with: #""personalGoal":null"#, options: .regularExpression)
        return rest == text ? nil : rest.data(using: .isoLatin1)
    }
}

public extension Memory {
    /// Das Ziel nimmt in Gesprächen denselben Weg wie Gemerktes. So gilt jede Sperre für Geändertes und Gelöschtes auch dafür. Das Gedächtnis vergibt die Nummer 0 nie.
    static func goal(_ text: String) -> Memory { Memory(number: 0, text: text, date: Date(timeIntervalSince1970: 0), isOwn: true) }
    var isGoal: Bool { number == 0 }
    /// Was davon ein altes Gespräch sperrt.
    enum Outdated: Sendable { case memory, goal }
}

public extension [Memory] {
    /// Was hier nicht mehr genau so unter `allowed` steht. Gemerktes geht vor.
    func outdated(by allowed: [Memory]) -> Memory.Outdated? {
        guard isOutdated(by: allowed) else { return nil }
        return filter { !$0.isGoal }.isOutdated(by: allowed) ? .memory : .goal
    }
    /// Ein Gespräch ohne Gedächtnis kennt nur das Ziel.
    func allowed(usesMemory: Bool) -> [Memory] { usesMemory ? self : filter(\.isGoal) }
}
