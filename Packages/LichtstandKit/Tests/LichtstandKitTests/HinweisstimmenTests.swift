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
        for (level, score) in [(BriefingFacts.Recovery.Level.top, 92.0), (.good, 74), (.fair, 55), (.low, 28)] {
            for hrv in [nil, "48 ms"] as [String?] {
                func make(_ advice: BriefingFacts.Recovery.Advice?) -> BriefingFacts.Kind {
                    .recovery(.init(score: score, level: level, variability: hrv, comparison: hrv == nil ? nil : "12 % unter deinem Schnitt", advice: advice))
                }
                let title = "Erholung \(level.rawValue)\(hrv == nil ? "" : " mit HRV")"
                add(title, make(nil), needed: ["\(Text.number(score)) %"])
                if level != .low { add("\(title), Bereich", make(.range(low: 35, high: 58)), today: [true], needed: ["35 bis 58 %"]) }
                add("\(title), Obergrenze", make(.limit(31)), today: [true], needed: ["31 %"])
            }
        }
        for standing in [Standing.good, .okay, .attention] {
            for (length, asleep) in [("unter", 402.0), ("über", 521), ("genau", 478)] {
                for cause in [nil] + BriefingFacts.Sleep.Cause.allCases.map(Optional.init) where (cause == nil) == (standing == .good) {
                    func make(_ tail: BriefingFacts.Sleep.Tail?) -> BriefingFacts.Kind { .sleep(.init(standing: standing, asleep: asleep, need: 480, cause: cause, tail: tail)) }
                    let title = "Schlaf \(standing) \(length) \(cause?.rawValue ?? "")", numbers = digits(Text.duration(480) + Text.duration(abs(480 - asleep)))
                    add(title, make(nil), extra: numbers)
                    add("\(title), Wecker", make(.need(507)), today: [true], extra: numbers, needed: [Text.duration(507)])
                    add("\(title), Bettzeit", make(.lightsOut("22:35", need: 507)), today: [true], extra: numbers, needed: ["22:35"])
                    for weak in ["Tiefschlaf", "REM-Schlaf", "Pulsabsenkung", "Schlafeffizienz", "Durchschlafen"] { add("\(title), schwach: \(weak)", make(.weakest(name: weak, value: "9 %")), extra: numbers) }
                }
            }
        }
        add("Anstrengung", .unrated(name: "Bouldern", minutes: 75), needed: ["„Bouldern“", "Puls", "Trag", "nstreng"])
        for (isLimit, isClear) in [(false, false), (false, true), (true, false), (true, true)] {
            let load = BriefingFacts.Load(score: 66, low: 30, high: 57, isLimit: isLimit, isClear: isClear)
            add("Belastung darüber, Grenze \(isLimit), deutlich \(isClear)", .overload(load), extra: ["9", "30"], needed: ["66 %", "57 %"] + (isClear ? ["Erholung"] : []) + (isLimit ? ["renze"] : []))
        }
        for score in [44.0, 57] { add("Belastung im Bereich \(score)", .onTarget(.init(score: score, low: 30, high: 57, isLimit: false, isClear: false)), extra: ["13"], needed: ["\(Text.number(score)) %"]) }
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
