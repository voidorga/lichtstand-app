import Foundation
import Testing
@testable import LichtstandKit

/// Die festen Hinweise der Übersicht in den vier Persönlichkeiten: jeder Fall, jede Stimme, jede Fassung.
@Suite struct HinweisstimmenTests {
    private struct Case: Sendable {
        var name: String, facts: BriefingFacts
        /// Zahlen, die über den neutralen Text hinaus erlaubt sind, weil sie in den Fakten stehen oder daraus gerechnet sind.
        var extra: Set<String> = []
        /// Muss in jeder Fassung stehen.
        var needed: [String] = []
    }

    private static let cases: [Case] = {
        var list: [Case] = []
        func add(_ name: String, _ kind: BriefingFacts.Kind, today: [Bool] = [true, false], extra: Set<String> = [], needed: [String] = []) {
            for isToday in today {
                list.append(Case(name: "\(name), \(isToday ? "heute" : "früher")", facts: BriefingFacts(day: lastDay, isToday: isToday, kind: kind), extra: extra, needed: needed))
            }
        }
        typealias Vital = BriefingFacts.Vital
        let names: [(VitalReport.Kind, String, String)] = [(.restingHeartRate, "Ruhepuls", "64 bpm"), (.hrv, "Herzfrequenzvariabilität", "28 ms"), (.respiratoryRate, "Atemfrequenz", "18,2/min"), (.oxygenSaturation, "Sauerstoffsättigung", "91 %"), (.wristTemperature, "Handgelenktemperatur", "36,9 °C")]
        for (index, name) in names.enumerated() {
            let trend = Vital.Trend.allCases[index % 3], usual: Vital.Usual? = trend == .low ? nil : .init(low: "41", high: "59")
            add("Ein Wert: \(name.1)", .vitals([.init(kind: name.0, name: name.1, value: name.2, usual: usual, trend: trend)]), needed: [name.1, name.2, Briefings.medicalNote])
        }
        for count in 2...5 {
            let all = names.prefix(count).enumerated().map { Vital(kind: $1.0, name: $1.1, value: $1.2, usual: $0 == 3 ? nil : .init(low: "41", high: "59"), trend: Vital.Trend.allCases[$0 % 3]) }
            add("\(count) Werte", .vitals(all), extra: ["\(count)"], needed: all.map(\.name) + [Briefings.medicalNote])
        }
        add("Überlastung", .overreaching(1.62), today: [true], needed: ["Studien", "Verletzungen", "leichter"])
        add("Aufbau", .building(1.21), today: [true], needed: ["prung"])
        for (level, score) in [(BriefingFacts.Recovery.Level.top, 92.0), (.good, 74), (.fair, 66), (.fair, 47), (.low, 28)] {
            // So schreibt es `ScorePart.usual`.
            for (hrv, comparison) in [(nil, nil), ("48 ms", "−12 % gegenüber üblich (55 ms)"), ("62 ms", "+12 % gegenüber üblich (55 ms)"), ("55 ms", "wie üblich (55 ms)")] as [(String?, String?)] {
                func make(_ advice: BriefingFacts.Recovery.Advice?, isUnusual: Bool = false) -> BriefingFacts.Kind {
                    .recovery(.init(score: score, level: level, variability: hrv, comparison: comparison, advice: advice, hasUnusualVitals: isUnusual))
                }
                let title = "Erholung \(level.rawValue) \(Int(score)) \(comparison?.prefix(3) ?? "ohne HRV")"
                add(title, make(nil), needed: ["\(Text.number(score)) %"])
                add("\(title), auffällige Werte", make(nil, isUnusual: true), needed: ["\(Text.number(score)) %"])
                if level != .low { add("\(title), Bereich", make(.range(low: 35, high: 58)), today: [true], needed: ["35 bis 58 %"]) }
                add("\(title), Obergrenze", make(.limit(31), isUnusual: level != .low), today: [true], needed: ["31 %"])
            }
        }
        for standing in [Standing.good, .okay, .attention, .unknown] {
            for (length, asleep) in [("viel unter", 402.0), ("unter", 440), ("knapp unter", 471), ("über", 521), ("genau", 478)] {
                for cause in [nil] + BriefingFacts.Sleep.Cause.allCases.map(Optional.init) where (cause == nil) == (standing == .good || standing == .unknown) {
                    func make(_ tail: BriefingFacts.Sleep.Tail?) -> BriefingFacts.Kind { .sleep(.init(standing: standing, asleep: asleep, need: 480, cause: cause, tail: tail)) }
                    let title = "Schlaf \(standing) \(length) \(cause?.rawValue ?? "")", numbers = digits(Text.duration(480) + Text.duration(abs(480 - asleep)))
                    add(title, make(nil), extra: numbers)
                    add("\(title), Wecker", make(.need(507)), today: [true], extra: numbers, needed: [Text.duration(507)])
                    for clock in ["22:35", "00:30"] { add("\(title), Bettzeit \(clock)", make(.lightsOut(clock, need: 507)), today: [true], extra: numbers, needed: [clock]) }
                    for weak in ["Tiefschlaf", "REM-Schlaf", "Pulsabsenkung", "Schlafeffizienz", "Durchschlafen"] { add("\(title), schwach: \(weak)", make(.weakest(name: weak, value: "9 %")), extra: numbers) }
                }
            }
        }
        add("Anstrengung", .unrated(name: "Bouldern", minutes: 75), needed: ["„Bouldern“", "Puls", "Trag", "nstreng"])
        for (isLimit, isClear) in [(false, false), (false, true), (true, false), (true, true)] {
            let load = BriefingFacts.Load(score: 66, low: 30, high: 57, isLimit: isLimit, isClear: isClear)
            add("Belastung darüber, Grenze \(isLimit), deutlich \(isClear)", .overload(load), extra: ["9", "30"], needed: ["66 %", "57 %"] + (isClear ? ["Erholung"] : []) + (isLimit ? ["renze"] : []))
        }
        for score in [30.0, 44, 57] { add("Belastung im Bereich \(score)", .onTarget(.init(score: score, low: 30, high: 57, isLimit: false, isClear: false)), extra: ["13", "14", "27"], needed: ["\(Text.number(score)) %"]) }
        for isTense in [true, false] { for minutes in [0.0, 135] { add("Stress \(isTense) \(minutes)", .stress(.init(average: 61, highMinutes: minutes, isTense: isTense))) } }
        let insight = JournalInsight(tagID: "a", tagName: "Alkohol", outcome: .hrv, difference: -9, differenceText: "Nach „Alkohol“ war deine Herzfrequenzvariabilität im Schnitt 9 ms niedriger.", daysWith: 14, daysWithout: 41, certainty: 0.9, isHelpful: false)
        add("Journal", .journal(insight), today: [true], extra: ["14", "41"], needed: [insight.differenceText, "Zusammenhang", "Beweis für eine Ursache"])
        return list
    }()

    private static func digits(_ text: String) -> Set<String> {
        Set(text.split { !($0.isNumber || $0 == "," || $0 == ":") }.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",:")) }.filter { !$0.isEmpty })
    }
    private func each(_ check: (_ item: Case, _ persona: Persona, _ wording: Briefing.Wording, _ place: String) -> Void) {
        for item in Self.cases { for persona in Persona.allCases { for (index, wording) in BriefingVoice.wordings(item.facts, persona).enumerated() { check(item, persona, wording, "\(item.name), \(persona) \(index + 1): „\(wording.title)“ „\(wording.text)“") } } }
    }

    /// Der Titel steht auf der Karte in einer Zeile, der Text soll dort möglichst ganz stehen.
    @Test func laengeUndZeichen() {
        #expect(Self.cases.count > 200)
        each { _, persona, wording, place in
            let own = wording.text.replacingOccurrences(of: Briefings.medicalNote, with: "")
            #expect(!wording.title.isEmpty && wording.title.count <= 30 && (!wording.title.hasSuffix(".") || wording.title.hasSuffix("Min.") || wording.title.hasSuffix("Std.")), "\(place)")
            #expect(own.count >= 8 && own.count <= (persona == .analytic ? 270 : 220), "\(own.count) Zeichen: \(place)")
            #expect(wording.text.hasSuffix(".") && !wording.text.contains("..") && !wording.text.contains("  ") && !wording.text.contains(" ."), "\(place)")
            for sign in ["–", "—", " - ", "!", "nil", "Optional"] { #expect(!(wording.title + wording.text).contains(sign), "\(place)") }
        }
    }

    /// Keine erfundene Zahl: Jede steht im neutralen Hinweis oder in seinen Fakten.
    @Test func zahlenNurAusDenFakten() {
        each { item, _, wording, place in
            let unknown = Self.digits("\(wording.title) \(wording.text)").subtracting(Self.digits(Briefings.neutral(item.facts))).subtracting(item.extra).subtracting(["7"])
            #expect(unknown.isEmpty, "\(unknown.sorted()) in \(place)")
        }
    }

    /// Obergrenzen, die Bitte um einen Eintrag, Studien, der Satz zur Ursache und `medicalNote` stehen in jeder Fassung.
    @Test func wichtigesFehltNie() {
        each { item, _, wording, place in
            let whole = "\(wording.title) \(wording.text)"
            for word in item.needed { #expect(whole.contains(word), "„\(word)“ fehlt: \(place)") }
            if case .vitals(let all) = item.facts.kind, all.count > 1 { #expect(whole.range(of: #"\bRuhe\b|\bruhig"#, options: .regularExpression) != nil, "\(place)") }
            if case .recovery(let recovery) = item.facts.kind, case .limit? = recovery.advice {
                #expect(whole.contains("höchstens") || whole.contains("Höchstens") || whole.contains("Obergrenze") || whole.contains("ehr als"), "\(place)")
                #expect(recovery.level == .low ? whole.contains("schlafen") || whole.contains("ins Bett") : whole.contains("ungewöhnlich"), "\(place)")
            }
        }
    }

    /// Mit Wecker steht nirgends eine Uhrzeit, aus der er sich ableiten ließe.
    @Test func keineUhrzeitMitWecker() {
        each { item, _, wording, place in
            if case .sleep(let sleep) = item.facts.kind, case .lightsOut? = sleep.tail { return }
            #expect((wording.title + wording.text).range(of: #"\d:\d|Uhr"#, options: .regularExpression) == nil, "\(place)")
        }
    }

    @Test func frueherOhneHeute() {
        each { item, _, wording, place in
            guard !item.facts.isToday else { return }
            #expect((wording.title + " " + wording.text).range(of: #"(?i)\bheute|\bjetzt\b|\bnun\b"#, options: .regularExpression) == nil, "\(place)")
        }
    }

    /// Was ein Hinweis in seinem Zustand nicht sagen darf, weil es ihm selbst oder dem Hinweis darunter widerspricht.
    private static func contradictions(_ facts: BriefingFacts, _ wording: Briefing.Wording) -> [String] {
        let title = wording.title, text = wording.text.replacingOccurrences(of: Briefings.medicalNote, with: "").replacingOccurrences(of: "Üblich sind bei dir", with: ""), whole = "\(title). \(text)"
        var found: [String] = []
        func never(_ rule: String, _ pattern: String, in place: String? = nil) {
            let place = place ?? whole
            if let hit = place.range(of: "(?i)" + pattern, options: .regularExpression) { found.append("\(rule): „\(place[hit])“") }
        }
        func always(_ rule: String, _ pattern: String, in place: String? = nil) {
            if (place ?? whole).range(of: "(?i)" + pattern, options: .regularExpression) == nil { found.append(rule) }
        }
        // Der Hinweis steht den ganzen Tag da, auch nach dem Training und neben einer Warnung.
        never("Aufforderung zum Training", #"\bleg los|nutz den tag|geht (heute )?viel|du kannst (heute )?trainieren|training passt|darf (heute )?fordern|zutrauen|\bpeil|nimm dir .*\bvor\b|beweg dich|gib gas|weiter so"#)
        var asksForEntry = false
        if case .unrated = facts.kind { asksForEntry = true }
        if !facts.isToday, !asksForEntry {
            never("Früher in der Gegenwart", #"\b(heute|jetzt|nun|gerade|bist|liegst|liegt|fehlt|fehlen|weicht|weichen|fällt|fallen|sind|endet|reicht|gönn|plane|mach|geh|bleib|belaste|achte|behalte|beobachte|schau)\b"#)
        }
        switch facts.kind {
        case .recovery(let r):
            // In den ersten Tagen ersetzt ein fester Startwert die Gewohnheit.
            never("Herkunft des Ziels", #"üblicher belastung|\bgewohn|\bgewöhn"#)
            if r.level == .fair { never("Mittlere Erholung kleingeredet", #"gemütlich|locker|halb erholt|sehr gut|bestens"#) }
            if r.hasUnusualVitals, r.level != .low {
                always("Auffällige Werte fehlen", #"ungewöhnlich|auffällig|wichen .*ab|weichen .*ab|fallen auf|fielen auf"#)
                if r.advice == nil { always("Prozentwert ohne Bezug", "erhol") }
                never("Freude trotz auffälliger Werte", #"schön|freuen|bestens|starker"#)
            }
        case .sleep(let s):
            never("Bettzeit am Abend vermutet", #"\bheute um|\bfrüh|abend"#)
            // Die Dauer kann zusätzlich schwach sein, und ein schwacher Teil ist selten der einzige.
            never("„Nur“ bei mehreren Schwächen", #"\bnur\b|\bsonst\b|\ballein"#)
            if s.gap >= 30 { always("Zu wenig Schlaf fehlt im Text", #"fehl|zu wenig|unter deinem|weniger|kürzer|hättest"#, in: text); never("Lob trotz zu wenig Schlaf", "richtig gut|stark|gedeckt") }
            if s.gap < 15 { never("Lange Nacht als kurz", #"kurz|zu wenig|knapp"#, in: title); never("Wenige Minuten als Mangel", "gereicht hat es nicht|dir fehlten|zu wenig") }
            if s.gap < 15 { never("Gute Dauer als Schwäche", "neben der dauer") }
            never("Klingt wie ein Gruß", #"^gute nacht( in zahlen)?[:.]"#, in: title + (title.contains(":") ? "" : "."))
            if s.standing == .attention, s.gap < 15 { never("Schwache Nacht beginnt mit der guten Dauer", "allerdings") }
            never("Titel und Satz gleich", #"^(die nacht war)\b.*\. die nacht war"#)
        case .onTarget: never("Ziel erreicht, trotzdem mehr", #"üblicher belastung|noch \d|leg nach|nur noch"#)
        case .overload: never("Über dem Ziel, trotzdem Lob", #"schön|gut gemacht|ziel erreicht"#)
        case .stress: if facts.isToday { never("Tag vorzeitig beendet", "dein tag war|den tag über war") }
        case .vitals, .overreaching: never("Lob bei einer Warnung", #"schön|gut erholt|super"#)
        case .building, .unrated, .journal: break
        }
        return found
    }

    @Test func keinWiderspruchZumZustand() {
        each { item, _, wording, place in
            let found = Self.contradictions(item.facts, wording)
            #expect(found.isEmpty, "\(found.joined(separator: ", ")) in \(place)")
        }
    }

    /// Gegenprobe mit Sätzen aus dem ersten Entwurf: Jeder muss auffallen.
    @Test func widerspruecheFallenAuf() {
        func recovery(_ level: BriefingFacts.Recovery.Level, _ score: Double, _ isUnusual: Bool = false) -> BriefingFacts.Kind { .recovery(.init(score: score, level: level, advice: nil, hasUnusualVitals: isUnusual)) }
        func sleep(_ asleep: Double, _ tail: BriefingFacts.Sleep.Tail? = nil) -> BriefingFacts.Kind { .sleep(.init(standing: .good, asleep: asleep, need: 480, cause: nil, tail: tail)) }
        let load = BriefingFacts.Load(score: 44, low: 30, high: 57, isLimit: false, isClear: false)
        let bad: [(BriefingFacts.Kind, Bool, String, String)] = [
            (recovery(.top, 92), true, "Bestens erholt", "Leg los."),
            (recovery(.good, 74), true, "Gut erholt", "Heute geht viel. Nutz den Tag."),
            (recovery(.top, 92, true), false, "Das war ein starker Stand", "Schön, deine Erholung lag bei 92 %."),
            (recovery(.fair, 66), true, "Halb erholt", "Heute eher gemütlich."),
            (recovery(.good, 74), true, "Gut erholt", "Das Ziel folgt aus Erholung und üblicher Belastung."),
            (recovery(.good, 74), false, "Du bist gut erholt", "Der Wert lag bei 74 %."),
            (sleep(435), true, "Richtig gut geschlafen", "Ganz gereicht hat es nicht, es fehlten 45 Min."),
            (sleep(435, .weakest(name: "Tiefschlaf", value: "9 %")), true, "Gut geschlafen", "Es fehlten 45 Min. Nur der Tiefschlaf kam zu kurz."),
            (sleep(435), false, "Dir fehlt Schlaf", "Es fehlten 45 Min."),
            (sleep(435, .lightsOut("00:30", need: 507)), true, "Etwas kurz", "Dir fehlten 45 Min. Mach heute um 00:30 Uhr das Licht aus."),
            (sleep(471), true, "Richtig gut geschlafen", "Ganz gereicht hat es nicht, es fehlten 9 Min."),
            (sleep(480, .weakest(name: "Tiefschlaf", value: "9 %")), true, "Gut geschlafen", "Das passt genau. Neben der Dauer am schwächsten: Tiefschlaf mit 9 %."),
            (sleep(480), true, "Gute Nacht: 8 Std.", "Dein Bedarf lag bei 8 Std."),
            (recovery(.good, 82, true), true, "82 % und auffällige Werte", "Mehrere Werte sind zugleich ungewöhnlich."),
            (.onTarget(load), true, "Ziel erreicht", "Der Bereich folgt aus Erholung und üblicher Belastung."),
            (.stress(.init(average: 61, highMinutes: 95, isTense: true)), true, "Dein Tag war angespannt", "95 Min. lagen im hohen Bereich."),
        ]
        for (kind, isToday, title, text) in bad {
            #expect(!Self.contradictions(BriefingFacts(day: lastDay, isToday: isToday, kind: kind), .init(title: title, text: text)).isEmpty, "Fällt nicht auf: \(title). \(text)")
        }
    }

    /// Das Beispiel bei der Auswahl zeigt je Persönlichkeit einen eigenen Text mit denselben Werten.
    @Test func beispieleZurAuswahl() {
        let all = Persona.allCases.map(Briefing.voiceSample)
        #expect(Set(all.map(\.text)).count == 4 && all.allSatisfy { $0.text.contains("35 bis 55 %") })
    }

    /// Je Persönlichkeit zwei bis drei Fassungen, keine doppelt, keine gleich dem neutralen Text und keine wie bei einer anderen Persönlichkeit.
    @Test func stimmenUnterscheidenSich() {
        for item in Self.cases {
            var seen: [String: Persona] = [:]
            for persona in Persona.allCases {
                let all = BriefingVoice.wordings(item.facts, persona)
                #expect((2...3).contains(all.count) && Set(all.map(\.title)).count == all.count && Set(all.map(\.text)).count == all.count, "\(item.name), \(persona): \(all)")
                for text in all.map(\.text) {
                    #expect(text != Briefings.neutral(item.facts), "\(item.name), \(persona): wie neutral")
                    if let other = seen.updateValue(persona, forKey: text), other != persona { Issue.record("\(item.name): \(persona) und \(other) sagen beide „\(text)“") }
                }
            }
        }
    }

    /// Am selben Tag bleibt die Fassung, über mehrere Tage kommt jede vor.
    @Test func fassungNachTag() throws {
        let hint = try #require(World.shared.output.days[lastDay]?.briefings.first), facts = try #require(hint.facts)
        for persona in Persona.allCases {
            let all = BriefingVoice.wordings(facts, persona)
            var seen: Set<Briefing.Wording> = []
            for offset in 0..<6 {
                var copy = hint
                copy.facts?.day = lastDay.adding(offset)
                #expect(copy.wording(persona) == copy.wording(persona) && all.contains(copy.wording(persona)))
                seen.insert(copy.wording(persona))
            }
            #expect(seen == Set(all))
        }
    }

    /// Jeder Hinweis aus der Rechnung trägt seine Fakten, sonst fiele er auf der Übersicht in den neutralen Ton zurück.
    @Test func jederHinweisHatFakten() {
        let all = World.shared.output.days.values.flatMap(\.briefings)
        #expect(Set(all.map(\.topic)).count >= 5)
        for hint in all { #expect(hint.facts.map(Briefings.neutral) == hint.text && Persona.allCases.allSatisfy { hint.wording($0).text != hint.text }, "\(hint.id)") }
    }
}
