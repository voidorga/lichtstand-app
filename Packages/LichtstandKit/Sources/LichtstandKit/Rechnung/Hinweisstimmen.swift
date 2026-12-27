import Foundation

public extension Briefing {
    struct Wording: Sendable, Hashable {
        public let title: String, text: String
        public init(title: String, text: String) { self.title = title; self.text = text }
    }

    /// Fassung für die Übersicht in der eingestellten Persönlichkeit, am selben Tag immer dieselbe.
    /// Nur zum Anzeigen: Was an den Assistenten oder ein anderes Gerät geht, nimmt `title` und `text`.
    func wording(_ persona: Persona) -> Wording {
        guard let facts else { return Wording(title: title, text: text) }
        let all = BriefingVoice.wordings(facts, persona)
        return all[abs(facts.day.number) % all.count]
    }
}

/// Die vier Stimmen. Jede bekommt dieselben Fakten und liefert je Fall mehrere Fassungen.
/// Freundlich ist warm, Direkt kurz, Ruhig ordnet ein. Nur der Zahlenmensch nennt mehr als zwei Zahlen, dazu Vergleich und Grund.
/// Warnungen bleiben in jeder Stimme Warnungen: Obergrenze, Bitte um einen Eintrag, Studien und `medicalNote` fehlen nie.
enum BriefingVoice {
    typealias Wording = Briefing.Wording

    static func wordings(_ facts: BriefingFacts, _ persona: Persona) -> [Wording] {
        let isToday = facts.isToday
        switch facts.kind {
        case .vitals(let all): return all.count == 1 ? vital(all[0], persona) : vitals(all, persona, isToday)
        case .overreaching(let ratio): return overreaching(Text.number(ratio, 1), persona)
        case .building(let ratio): return building(Text.number(ratio, 1), persona)
        case .recovery(let recovery): return self.recovery(recovery, persona, isToday)
        case .sleep(let sleep): return self.sleep(sleep, persona)
        case .unrated(let name, let minutes): return unrated("„\(name)“", Text.duration(minutes), persona)
        case .overload(let load): return overload(load, persona, isToday)
        case .onTarget(let load): return onTarget(load, persona, isToday)
        case .stress(let stress): return self.stress(stress, persona, isToday)
        case .journal(let insight): return journal(insight, persona)
        }
    }

    private static func say(_ title: String, _ sentences: String?...) -> Wording {
        Wording(title: title, text: sentences.compactMap { $0 }.map(Text.sentence).joined(separator: " "))
    }

    // MARK: Vitalwerte

    private static func vital(_ v: BriefingFacts.Vital, _ persona: Persona) -> [Wording] {
        let own = v.kind == .restingHeartRate ? "dein \(v.name)" : "deine \(v.name)", start = "D\(own.dropFirst())"
        let note = Briefings.medicalNote, usual = v.usual.map { "Üblich sind bei dir \($0.low) bis \($0.high)" }
        switch persona {
        case .friendly: return [
            say("Ein Wert fällt auf", "\(start) lag mit \(v.value) \(v.trend.text)", "Eine einzelne Nacht sagt noch wenig, behalte es aber im Blick", note),
            say("Schau auf einen Wert", "In dieser Nacht lag \(own) mit \(v.value) \(v.trend.text)", "Eine Nacht allein sagt noch wenig, also achte gut auf dich", note),
        ]
        case .direct: return [
            say("Auffälliger Wert", "\(v.name): \(v.value), \(v.trend.text)", "Eine Nacht allein sagt wenig", note),
            say("Ein Wert ist auffällig", "\(start) war \(v.trend.text): \(v.value)", "Eine einzelne Nacht sagt noch wenig", note),
        ]
        case .calm: return [
            say("Ein Wert weicht ab", "\(start) lag bei \(v.value), das ist \(v.trend.text)", "Eine einzelne Nacht sagt noch wenig, beobachte es in Ruhe", note),
            say("Ein ungewohnter Wert", "\(start) war in dieser Nacht mit \(v.value) \(v.trend.text)", "Für sich genommen sagt das noch wenig", note),
        ]
        case .analytic: return [
            say("Ein Messwert weicht ab", "\(v.name): \(v.value) und damit \(v.trend.text)", usual, "Eine einzelne Nacht sagt noch wenig", note),
            say("Ein Wert ist ungewöhnlich", "\(v.name) \(v.value), \(v.trend.text)", usual, "Ein Messwert allein sagt noch wenig", note),
        ]
        }
    }

    private static func vitals(_ all: [BriefingFacts.Vital], _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let note = Briefings.medicalNote
        let groups = BriefingFacts.Vital.Trend.allCases.compactMap { trend -> String? in
            let names = all.filter { $0.trend == trend }.map(\.name)
            guard let last = names.last else { return nil }
            let text = names.count > 1 ? "\(names.dropLast().joined(separator: ", ")) und \(last)" : last
            return "\(trend.text.prefix(1).uppercased())\(trend.text.dropFirst()): \(text)."
        }.joined(separator: " ")
        let list = all.map { v in "\(v.name) \(v.value)\(v.usual.map { " (üblich \($0.low) bis \($0.high))" } ?? "")" }.joined(separator: ", ")
        switch persona {
        case .friendly: return [
            say("Mehrere Werte fallen auf", groups, isToday ? "Zusammen spricht das für einen ruhigen Tag, also schon dich heute" : "Zusammen sprach das für einen ruhigen Tag", note),
            say(isToday ? "Gib heute gut auf dich acht" : "Da fiel einiges auf", groups, isToday ? "Kommt so viel zusammen, tut ein ruhiger Tag gut" : "Kam so viel zusammen, war ein ruhiger Tag angebracht", note),
        ]
        case .direct: return [
            say("\(all.count) Werte sind auffällig", groups, isToday ? "Mach es heute ruhig" : "Das sprach für Ruhe", note),
            say("Mehrere Werte weichen ab", groups, isToday ? "Das spricht für einen ruhigen Tag" : "Das sprach für einen ruhigen Tag", note),
        ]
        case .calm: return [
            say("Einige Werte weichen ab", groups, isToday ? "Wenn mehreres zugleich abweicht, ist ein ruhiger Tag sinnvoll" : "Weil mehreres zugleich abwich, war ein ruhiger Tag sinnvoll", note),
            say(isToday ? "Heute ist Ruhe sinnvoll" : "Mehrere ungewohnte Werte", groups, isToday ? "Mehrere Abweichungen zugleich sind ein Grund, es langsam anzugehen" : "Mehrere Abweichungen zugleich waren ein Grund für einen ruhigen Tag", note),
        ]
        case .analytic: return [
            say("\(all.count) Werte weichen ab", list, "Mehreres weicht zugleich ab, das \(isToday ? "spricht" : "sprach") für einen ruhigen Tag", note),
            say("\(all.count) ungewöhnliche Werte", list, "So viele zugleich \(isToday ? "sprechen" : "sprachen") für einen ruhigen Tag", note),
        ]
        }
    }

    // MARK: Erholung

    private static func recovery(_ r: BriefingFacts.Recovery, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        guard persona != .analytic else { return analyticRecovery(r, isToday) }
        let score = "\(Text.number(r.score)) %"
        guard isToday else { return pastRecovery(r.level, score, persona) }
        switch r.advice {
        case .limit(let high)?: return limitedRecovery(r.level, "\(Text.number(high)) %", persona)
        case .range(let low, let high)?:
            let range = "\(Text.number(low)) bis \(Text.number(high)) %", isFair = r.level == .fair
            let advice: [String] = switch persona {
            case .friendly where isFair: ["Ein mittlerer Tag mit \(range) Belastung passt gut", "Gut passen heute \(range) Belastung", "Mit \(range) Belastung machst du es dir gerade recht"]
            case .friendly: ["Ein Training passt gut, dein Ziel liegt bei \(range) Belastung", "Nimm dir ruhig etwas vor, gut passen \(range) Belastung", "Beweg dich gern, dein Ziel liegt heute bei \(range) Belastung"]
            case .direct: ["Ziel: \(range) Belastung", "\(range) Belastung passen", "Peil \(range) Belastung an"]
            default: isFair ? ["Ein mittlerer Tag mit \(range) Belastung passt gut", "Eine Belastung von \(range) ist ein gutes Maß", "Mit \(range) Belastung bleibst du im passenden Rahmen"]
                : ["Eine Belastung von \(range) passt gut", "Als Ziel eignen sich \(range) Belastung", "Du kannst dich heute mit \(range) belasten"]
            }
            return zip(openings(r.level, persona), advice).map { say($0.title, $0.lead, $1) }
        case nil: return openings(r.level, persona).map { say($0.title, $0.lead, persona == .direct ? "\(score) Erholung" : "Der Wert liegt bei \(score)") }
        }
    }

    /// Anfang des Hinweises für heute, noch ohne Rat.
    private static func openings(_ level: BriefingFacts.Recovery.Level, _ persona: Persona) -> [(title: String, lead: String)] {
        switch (persona, level) {
        case (.friendly, .top): [("Du bist richtig gut erholt", "Schön, dein Körper ist bereit für einen starken Tag"), ("Viel Kraft für heute", "So gut erholt kannst du dir heute etwas zutrauen"), ("Das sieht richtig gut aus", "Du bist bestens erholt")]
        case (.friendly, .good): [("Du bist gut erholt", "Schön, dein Körper hat neue Kraft gesammelt"), ("Das sieht gut aus", "Du bist gut erholt, darauf kannst du heute bauen"), ("Guter Stand für heute", "Dein Körper ist wieder gut bei Kräften")]
        case (.friendly, .fair): [("Noch nicht ganz erholt", "Ein Stück fehlt dir noch, das kommt vor"), ("Heute eher gemütlich", "Dein Körper ist noch nicht ganz wieder da, sei nett zu ihm"), ("Lass es locker angehen", "Ganz erholt bist du noch nicht, und das darf auch mal sein")]
        case (.friendly, .low): [("Dein Körper braucht Ruhe", "Deine Erholung ist niedrig, sei heute gut zu dir"), ("Gönn dir heute Ruhe", "Dein Körper hat noch nicht genug Kraft gesammelt"), ("Heute ist Ausruhen dran", "Deine Erholung ist niedrig, eine Pause tut dir gut")]
        case (.direct, .top): [("Bestens erholt", "Dein Körper ist bereit"), ("Heute geht viel", "Du bist sehr gut erholt"), ("Starke Erholung", "Nutz den Tag")]
        case (.direct, .good): [("Gut erholt", "Training passt"), ("Erholung passt", "Du kannst trainieren"), ("Du bist erholt", "Leg los, wenn du willst")]
        case (.direct, .fair): [("Nicht ganz erholt", "Übertreib es nicht"), ("Halb erholt", "Mittleres Programm reicht"), ("Erholung ist mittel", "Kein Tag für Rekorde")]
        case (.direct, .low): [("Heute Ruhe", "Deine Erholung ist niedrig"), ("Zu wenig erholt", "Dein Körper braucht Ruhe"), ("Mach heute langsam", "Dein Körper ist noch nicht so weit")]
        case (_, .top): [("Sehr gut erholt", "Du gehst mit viel Reserve in den Tag"), ("Dein Körper ist ausgeruht", "Die Erholung ist sehr gut, der Tag darf fordern"), ("Bereit für einen vollen Tag", "Dein Körper hat sich sehr gut erholt")]
        case (_, .good): [("In guter Verfassung", "Dein Körper ist erholt und hat heute Spielraum"), ("Eine gute Grundlage", "Deine Erholung ist gut, du kannst den Tag frei gestalten"), ("Ausgeruht in den Tag", "Dein Körper hat sich gut erholt")]
        case (_, .fair): [("Teilweise erholt", "Dein Körper ist noch dabei, sich zu erholen"), ("Ein mittlerer Tag", "Deine Erholung ist noch nicht vollständig, das gehört dazu"), ("Lass dir heute Zeit", "Ein Teil der Erholung steht noch aus")]
        case (_, .low): [("Heute ist Ruhe wichtig", "Deine Erholung ist niedrig"), ("Ein Tag zum Ausruhen", "Dein Körper hat sich noch nicht genug erholt"), ("Dein Körper braucht Pause", "Deine Erholung ist niedrig, nimm dir Zeit")]
        }
    }

    /// Obergrenze statt Ziel: niedrige Erholung oder mehrere ungewöhnliche Werte.
    private static func limitedRecovery(_ level: BriefingFacts.Recovery.Level, _ limit: String, _ persona: Persona) -> [Wording] {
        if level == .low {
            let advice: [String] = switch persona {
            case .friendly: ["Belaste dich höchstens bis \(limit) und geh früh schlafen", "Bleib bei höchstens \(limit) Belastung und geh früh schlafen", "Mehr als \(limit) Belastung sollten es nicht werden, und geh früh schlafen"]
            case .direct: ["Höchstens \(limit) Belastung, früh schlafen", "Bleib bei höchstens \(limit) Belastung und geh früh ins Bett", "Nicht mehr als \(limit) Belastung, früh ins Bett"]
            default: ["Belaste dich höchstens bis \(limit) und geh früh schlafen", "Mehr als \(limit) Belastung sollten es heute nicht werden, geh früh schlafen", "Bleib bei höchstens \(limit) Belastung und geh zeitig schlafen"]
            }
            return zip(openings(level, persona), advice).map { say($0.title, $0.lead, $1) }
        }
        let isFair = level == .fair
        switch persona {
        case .friendly: return [
            say(isFair ? "Mach es dir heute ruhig" : "Gut erholt, aber Vorsicht", isFair ? "Ganz erholt bist du noch nicht, und mehrere Werte sind ungewöhnlich" : "Du bist gut erholt, trotzdem sind mehrere Werte ungewöhnlich", "Belaste dich heute höchstens bis \(limit)"),
            say("Heute lieber etwas sanfter", "Mehrere Werte sind ungewöhnlich, deshalb ist Vorsicht gut", "Bleib bei höchstens \(limit) Belastung"),
        ]
        case .direct: return [
            say("Heute bremsen", "Mehrere Werte sind ungewöhnlich", "Höchstens \(limit) Belastung"),
            say(isFair ? "Vorsicht heute" : "Erholt, aber Vorsicht", "Höchstens \(limit) Belastung, weil mehrere Werte ungewöhnlich sind"),
        ]
        default: return [
            say("Ein ruhiger Tag passt", isFair ? "Deine Erholung ist noch nicht vollständig, und mehrere Werte sind ungewöhnlich" : "Deine Erholung ist gut, aber mehrere Werte sind ungewöhnlich", "Bleib deshalb bei höchstens \(limit) Belastung"),
            say("Heute mit etwas Vorsicht", "Mehrere Werte sind ungewöhnlich", "Eine Belastung von höchstens \(limit) ist heute das passende Maß"),
        ]
        }
    }

    private static func pastRecovery(_ level: BriefingFacts.Recovery.Level, _ score: String, _ persona: Persona) -> [Wording] {
        switch (persona, level) {
        case (.friendly, .top): [say("Du warst bestens erholt", "Mit \(score) Erholung hattest du richtig viel Kraft"), say("Das war ein starker Stand", "Schön, deine Erholung lag bei \(score)")]
        case (.friendly, .good): [say("Du warst gut erholt", "Mit \(score) Erholung bist du gut in den Tag gestartet"), say("Das sah gut aus", "Schön, dein Körper war mit \(score) gut erholt")]
        case (.friendly, .fair): [say("Du warst nicht ganz erholt", "Deine Erholung lag bei \(score), solche Tage gehören dazu"), say("Da fehlte noch ein Stück", "Mit \(score) Erholung durfte es etwas gemütlicher sein")]
        case (.friendly, .low): [say("Dein Körper brauchte Ruhe", "Deine Erholung lag nur bei \(score), da war eine Pause angebracht"), say("Das war wenig Erholung", "Mit \(score) hatte dein Körper eine Pause nötig")]
        case (.direct, .top): [say("Bestens erholt", "\(score) Erholung"), say("Starke Erholung", "Deine Erholung lag bei \(score)")]
        case (.direct, .good): [say("Gut erholt", "\(score) Erholung"), say("Erholung passte", "Sie lag bei \(score)")]
        case (.direct, .fair): [say("Nicht ganz erholt", "\(score) Erholung"), say("Erholung war mittel", "Sie lag bei \(score)")]
        case (.direct, .low): [say("Zu wenig erholt", "Nur \(score) Erholung, dein Körper brauchte Ruhe"), say("Erholung war niedrig", "Sie lag nur bei \(score)")]
        case (_, .top): [say("Sehr gut erholt", "Deine Erholung lag an diesem Tag bei \(score)"), say("Ein ausgeruhter Tag", "Mit \(score) Erholung hattest du viel Reserve")]
        case (_, .good): [say("In guter Verfassung", "Deine Erholung lag an diesem Tag bei \(score)"), say("Eine gute Grundlage", "Mit \(score) war dein Körper gut erholt")]
        case (_, .fair): [say("Teilweise erholt", "Deine Erholung lag an diesem Tag bei \(score), das ist ein mittlerer Wert"), say("Ein mittlerer Tag", "Mit \(score) war die Erholung noch nicht vollständig")]
        case (_, .low): [say("Ein Tag mit wenig Reserve", "Deine Erholung lag nur bei \(score), Ruhe war da sinnvoll"), say("Die Erholung war niedrig", "Bei \(score) brauchte dein Körper Ruhe")]
        }
    }

    private static func analyticRecovery(_ r: BriefingFacts.Recovery, _ isToday: Bool) -> [Wording] {
        let score = "\(Text.number(r.score)) %"
        let rank = switch r.level { case .top: "sehr gut"; case .good: "gut"; case .fair: "mittel"; case .low: "niedrig" }
        let compared = r.variability.map { value in "\(value)\(r.comparison.map { ", \($0)" } ?? "")" }
        let advice: [String?] = switch r.advice {
        case .range(let low, let high)?: ["Aus Erholung und üblicher Belastung folgt ein Ziel von \(Text.number(low)) bis \(Text.number(high)) %", "Dein Ziel sind \(Text.number(low)) bis \(Text.number(high)) % Belastung, berechnet aus Erholung und Gewohnheit",
                                          "Dazu passen \(Text.number(low)) bis \(Text.number(high)) % Belastung"]
        case .limit(let high)? where r.level == .low: ["Weil die Erholung niedrig ist, gilt heute eine Obergrenze von \(Text.number(high)) % Belastung. Geh früh schlafen", "Obergrenze heute: höchstens \(Text.number(high)) % Belastung, Grund ist die niedrige Erholung. Geh früh schlafen",
                                                       "Belaste dich deshalb höchstens bis \(Text.number(high)) % und geh früh schlafen"]
        case .limit(let high)?: ["Weil mehrere Werte ungewöhnlich sind, gilt heute eine Obergrenze von \(Text.number(high)) % Belastung", "Obergrenze heute: höchstens \(Text.number(high)) % Belastung, Grund sind mehrere ungewöhnliche Werte",
                                 "Mehrere Werte sind ungewöhnlich, belaste dich deshalb höchstens bis \(Text.number(high)) %"]
        case nil: [nil, nil, nil]
        }
        let isBare = compared == nil && r.advice == nil
        return [
            say("Erholung \(score), \(rank)", compared.map { "Deine Variabilität (HRV) lag bei \($0)" }, advice[0], isBare ? "Das ist als \(rank) eingestuft" : nil),
            say("\(r.level == .low ? "Nur " : "")\(score) Erholung", compared.map { "Variabilität (HRV): \($0)" }, advice[1], isBare ? "Einstufung: \(rank)" : nil),
            say("Erholung \(isToday ? "liegt" : "lag") bei \(score)", "Eingestuft als \(rank)", compared.map { "HRV \($0)" }, advice[2]),
        ]
    }

    // MARK: Schlaf

    private static func sleep(_ s: BriefingFacts.Sleep, _ persona: Persona) -> [Wording] {
        guard persona != .analytic else { return analyticSleep(s) }
        let titles = sleepTitles(s, persona), gap = Text.duration(abs(s.gap)), isShort = s.gap > 0
        // Die Ursache steht nur da, wenn die Dauer sie nicht schon nennt. Dann braucht es den schwächsten Teil nicht auch noch.
        let hasCause = s.cause != nil && s.cause != .duration
        let lengths: [String], cause: String?, tails: [String?]
        switch persona {
        case .friendly:
            lengths = s.isExact ? ["Du hast genau so viel geschlafen, wie du brauchst", "Dein Schlaf hat genau gereicht", "Du hast deinen Bedarf genau getroffen"]
                : isShort ? ["Dir fehlten \(gap) bis zu deinem Bedarf", "Für deinen Bedarf hättest du \(gap) mehr gebraucht", "Ganz gereicht hat es nicht, es fehlten \(gap)"]
                : ["Du hast \(gap) mehr geschlafen, als du brauchst", "Du hattest \(gap) mehr Schlaf als nötig", "Dein Bedarf ist gedeckt, sogar mit \(gap) obendrauf"]
            cause = switch s.cause {
            case .deep: "Vor allem der Tiefschlaf kam zu kurz"
            case .rem: "Vor allem der REM-Schlaf kam zu kurz"
            case .dip: "Dein Puls blieb dabei eher hoch"
            case .restless: "Du warst zwischendurch oft wach"
            default: nil
            }
            tails = switch s.tail {
            case .need(let need)?: ["Gönn dir heute Nacht \(Text.duration(need)) Schlaf", "Heute Nacht brauchst du \(Text.duration(need)), nimm dir die Zeit", "Heute Nacht dürfen es \(Text.duration(need)) sein"]
            case .lightsOut(let clock, _)?: ["Mach heute um \(clock)\u{A0}Uhr das Licht aus, dann reicht die Zeit für deinen Bedarf", "Mit Licht aus um \(clock)\u{A0}Uhr bekommst du heute genug Zeit zum Schlafen", "Gönn dir heute einen frühen Abend, mit Licht aus um \(clock)\u{A0}Uhr"]
            case .weakest(let name, _)?: ["Luft nach oben gibt es noch \(among(name))", "Nur \(among(name)) lief es nicht so gut", "Etwas mehr geht noch \(among(name))"]
            case nil: [nil, nil, nil]
            }
        case .direct:
            lengths = s.isExact ? ["Bedarf genau gedeckt", "Genau so viel wie nötig", "Die Dauer passt"]
                : isShort ? ["Dir fehlten \(gap)", "\(gap) unter deinem Bedarf", "Es waren \(gap) zu wenig"] : ["\(gap) über deinem Bedarf", "Bedarf gedeckt, plus \(gap)", "Du hattest \(gap) mehr als nötig"]
            cause = switch s.cause { case .deep: "Wenig Tiefschlaf"; case .rem: "Wenig REM-Schlaf"; case .dip: "Der Puls blieb hoch"; case .restless: "Du warst oft wach"; default: nil }
            tails = switch s.tail {
            case .need(let need)?: ["Heute Nacht: \(Text.duration(need))", "Heute Nacht brauchst du \(Text.duration(need))", "Plan heute \(Text.duration(need)) Schlaf ein"]
            case .lightsOut(let clock, _)?: ["Heute um \(clock)\u{A0}Uhr Licht aus", "Mach heute um \(clock)\u{A0}Uhr das Licht aus", "Licht aus heute: \(clock)\u{A0}Uhr"]
            case .weakest(let name, _)?: ["Schwächster Teil: \(name)", "Am schwächsten: \(name)", "Schwach war nur: \(name)"]
            case nil: [nil, nil, nil]
            }
        default:
            lengths = s.isExact ? ["Du hast so viel geschlafen, wie dein Körper braucht", "Die Dauer entsprach deinem Bedarf", "Dein Bedarf war gedeckt"]
                : isShort ? ["Bis zu deinem Bedarf fehlten \(gap)", "Du hast \(gap) weniger geschlafen, als du brauchst", "Die Nacht war \(gap) kürzer als dein Bedarf"]
                : ["Du hast \(gap) länger geschlafen, als nötig war", "Dein Bedarf war gedeckt, mit \(gap) Reserve", "Die Nacht war \(gap) länger als dein Bedarf"]
            cause = switch s.cause {
            case .deep: "Der Tiefschlaf war dabei knapp"
            case .rem: "Der REM-Schlaf war dabei knapp"
            case .dip: "Dein Puls blieb in der Nacht recht hoch"
            case .restless: "Du lagst dabei öfter wach"
            default: nil
            }
            tails = switch s.tail {
            case .need(let need)?: ["Für heute Nacht sind \(Text.duration(need)) ein gutes Maß", "Plane für heute Nacht in Ruhe \(Text.duration(need)) ein", "Heute Nacht braucht dein Körper \(Text.duration(need))"]
            case .lightsOut(let clock, _)?: ["Lass den Abend ruhig ausklingen und mach um \(clock)\u{A0}Uhr das Licht aus", "Wenn du heute um \(clock)\u{A0}Uhr das Licht ausmachst, bleibt genug Zeit", "Ein guter Zeitpunkt für Licht aus ist heute \(clock)\u{A0}Uhr"]
            case .weakest(let name, _)?: ["Etwas schwächer war es \(among(name))", "Am wenigsten gelang es \(among(name))", "Kleine Abstriche gab es \(among(name))"]
            case nil: [nil, nil, nil]
            }
        }
        let hidesTail = if case .weakest? = s.tail { hasCause } else { false }
        return titles.indices.map { say(titles[$0], lengths[$0], cause, hidesTail ? nil : tails[$0]) }
    }

    /// „beim Tiefschlaf“, „bei der Pulsabsenkung“.
    private static func among(_ part: String) -> String { "\(["Pulsabsenkung", "Schlafeffizienz"].contains(part) ? "bei der" : "beim") \(part)" }

    private static func sleepTitles(_ s: BriefingFacts.Sleep, _ persona: Persona) -> [String] {
        let isTooShort = s.cause == .duration && s.gap > 0 && !s.isExact
        switch (persona, s.standing) {
        case (.friendly, .good): return ["Schön geschlafen", "Das war eine gute Nacht", "Richtig gut geschlafen"]
        case (.friendly, .attention): return isTooShort ? ["Du brauchst mehr Schlaf", "Dir fehlt Schlaf", "Die Nacht war zu kurz"] : ["Das war keine gute Nacht", "Eine schwierige Nacht", "Die Nacht war nicht leicht"]
        case (.friendly, _): return ["Ganz gut geschlafen", "Eine ordentliche Nacht", "Das war ganz in Ordnung"]
        case (.direct, .good): return ["Gut geschlafen", "Starke Nacht", "Schlaf passt"]
        case (.direct, .attention): return isTooShort ? ["Zu wenig Schlaf", "Zu kurz geschlafen", "Schlaf fehlt"] : ["Schwache Nacht", "Schlecht geschlafen", "Schlaf war schwach"]
        case (.direct, _): return ["Schlaf war okay", "Solide Nacht", "Schlaf geht in Ordnung"]
        case (_, .good): return ["Eine gute Nacht", "Der Schlaf war gut", "Gut durch die Nacht"]
        case (_, .attention): return isTooShort ? ["Der Schlaf kam zu kurz", "Eine zu kurze Nacht", "Diesmal zu wenig Schlaf"] : ["Eine schwache Nacht", "Der Schlaf war schwach", "Diese Nacht war nicht gut"]
        default: return ["Eine solide Nacht", "Die Nacht war in Ordnung", "Insgesamt ganz ordentlich"]
        }
    }

    private static func analyticSleep(_ s: BriefingFacts.Sleep) -> [Wording] {
        let asleep = Text.duration(s.asleep), need = Text.duration(s.need), gap = Text.duration(abs(s.gap))
        let rank = switch s.standing { case .good: "Starke Nacht"; case .attention: "Schwache Nacht"; default: "Solide Nacht" }
        let compared = s.isExact ? "Das passt genau" : s.gap > 0 ? "Es fehlten \(gap)" : "Das waren \(gap) mehr"
        let cause: String? = switch s.cause {
        case .duration: "Die meisten Punkte kostete die Dauer"
        case .deep: "Die meisten Punkte kostete der Tiefschlaf"
        case .rem: "Die meisten Punkte kostete der REM-Schlaf"
        case .dip: "Die meisten Punkte kostete der hohe Puls"
        case .restless: "Die meisten Punkte kosteten die Wachphasen"
        case nil: nil
        }
        let last: String?, reason: String?
        switch s.tail {
        case .need(let coming)?: last = "Heute Nacht brauchst du \(Text.duration(coming))"; reason = cause
        case .lightsOut(let clock, let coming)?: last = "Mit Licht aus um \(clock)\u{A0}Uhr sind es heute Nacht \(Text.duration(coming))"; reason = cause
        case .weakest(let name, let value)?: last = "Am schwächsten: \(name) mit \(value)"; reason = nil
        case nil: last = nil; reason = cause
        }
        return [
            say("\(rank): \(asleep)", "Dein Bedarf lag bei \(need)", compared, reason, last),
            say("\(rank) in Zahlen", "Geschlafen \(asleep), Bedarf \(need)", compared, reason, last),
        ]
    }

    // MARK: Belastung

    private static func unrated(_ name: String, _ minutes: String, _ persona: Persona) -> [Wording] {
        switch persona {
        case .friendly: [
            say("Wie anstrengend war es?", "Für \(name) fehlt der Puls", "Trag kurz ein, wie anstrengend es war, dann zählt das Training zu deiner Belastung"),
            say("Da fehlt noch etwas", "Zu \(name) gibt es keinen Puls", "Trag ein, wie anstrengend es sich angefühlt hat, dann zählt es mit"),
        ]
        case .direct: [
            say("Anstrengung fehlt", "\(name) hat keinen Puls", "Trag die Anstrengung ein, dann zählt es"),
            say("Eintrag fehlt", "Kein Puls für \(name)", "Trag ein, wie anstrengend es war"),
        ]
        case .calm: [
            say("Eine Angabe fehlt noch", "Für \(name) gibt es keinen Puls", "Trag ein, wie anstrengend es war, dann ist das Training in deiner Belastung enthalten"),
            say("Wie war dein Training?", "\(name) kam ohne Puls an", "Trag die Anstrengung ein, damit es zu deiner Belastung zählt"),
        ]
        case .analytic: [
            say("Training ohne Puls", "\(name) dauerte \(minutes), Pulswerte fehlen", "Trag ein, wie anstrengend es war, dann lässt sich die Belastung berechnen"),
            say("Anstrengung nicht bekannt", "\(minutes) \(name), aber kein Puls", "Trag die Anstrengung ein, aus ihr und der Dauer entsteht die Belastung"),
        ]
        }
    }

    private static func overload(_ l: BriefingFacts.Load, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let score = "\(Text.number(l.score)) %", high = "\(Text.number(l.high)) %"
        let border = l.isLimit ? "deiner Obergrenze von \(high)" : "deinem Bereich, der bei \(high) endet"
        func rest(_ clear: String, _ slight: String) -> String? { l.isClear ? clear : isToday ? slight : nil }
        switch persona {
        case .friendly: return [
            say(isToday ? "Das reicht für heute" : "Das war einiges", "Mit \(score) Belastung \(isToday ? "bist" : "warst") du über \(border)", rest("Gönn dir danach Erholung", "Mehr muss heute nicht sein")),
            say(isToday ? "Zeit für eine Pause" : "Ein fordernder Tag", "Deine Belastung \(isToday ? "liegt" : "lag") mit \(score) über \(border)", rest("Plane danach Erholung für dich ein", "Lass es ab jetzt ruhig angehen")),
        ]
        case .direct: return [
            say(l.isLimit ? "Über der Obergrenze" : "Über deinem Bereich", "\(score) Belastung, \(l.isLimit ? "Obergrenze" : "Bereich bis") \(high)", rest("Plane danach Erholung ein", "Genug für heute")),
            say(isToday ? "Genug für heute" : "Mehr als empfohlen", "Du \(isToday ? "bist" : "warst") mit \(score) über \(border)", rest("Danach Erholung einplanen", "Mehr brauchst du nicht")),
        ]
        case .calm: return [
            say(l.isLimit ? "\(l.isClear ? "Über" : "Knapp über") deiner Grenze" : "\(l.isClear ? "Über" : "Knapp über") deinem Bereich", "Deine Belastung \(isToday ? "liegt" : "lag") bei \(score), \(l.isLimit ? "die Obergrenze war" : "dein Bereich endet bei") \(high)", rest("Plane danach in Ruhe Erholung ein", "Lass den Tag ruhig ausklingen")),
            say(isToday ? "Lass es nun ruhiger werden" : "Ein voller Tag", "Mit \(score) Belastung \(isToday ? "liegst" : "lagst") du über \(border)", rest("Nimm dir danach Zeit für Erholung", "Von hier an genügt Leichtes")),
        ]
        case .analytic:
            let over = Text.count(Int(l.score.rounded() - l.high.rounded()), "Punkt", "Punkte"), range = l.isLimit ? "Obergrenze \(high)" : "Bereich \(Text.number(l.low)) bis \(high)"
            return [
                say("Belastung \(score)", "\(range), also \(over) darüber", rest("Das ist deutlich, plane danach Erholung ein", "Die Abweichung ist klein")),
                say("\(over) über \(l.isLimit ? "der Grenze" : "dem Bereich")", "Gemessen \(score), \(range)", rest("Plane danach Erholung ein", "Das ist nur knapp darüber")),
            ]
        }
    }

    private static func onTarget(_ l: BriefingFacts.Load, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let score = "\(Text.number(l.score)) %", range = "\(Text.number(l.low)) bis \(Text.number(l.high)) %"
        switch persona {
        case .friendly: return [
            say("Genau richtig bewegt", "Mit \(score) Belastung \(isToday ? "bist" : "warst") du in deinem Bereich", isToday ? "Schön, das passt gut zu deinem Tag" : "Das war ein runder Tag"),
            say("Das passt richtig gut", isToday ? "Deine Belastung liegt genau da, wo sie heute hingehört, bei \(score)" : "Deine Belastung lag genau da, wo sie hingehörte, bei \(score)"),
            say("Schön, Ziel erreicht", isToday ? "Du bist mit \(score) Belastung in deinem Bereich, mehr braucht es heute nicht" : "Mit \(score) Belastung hast du deinen Bereich getroffen, gut gemacht"),
        ]
        case .direct: return [
            say("Im Zielbereich", "\(score) Belastung", "Passt"),
            say("Ziel erreicht", isToday ? "\(score) Belastung, mehr muss nicht sein" : "\(score) Belastung, Bereich getroffen"),
            say("Belastung passt", "Du \(isToday ? "bist" : "warst") mit \(score) im Bereich"),
        ]
        case .calm: return [
            say("Im passenden Bereich", "Deine Belastung \(isToday ? "liegt" : "lag") bei \(score), das ist ein gutes Maß für \(isToday ? "heute" : "diesen Tag")"),
            say("Ein ausgewogener Tag", isToday ? "Du hast dich bisher im richtigen Maß belastet, mit \(score)" : "Du hast dich im richtigen Maß belastet, mit \(score)"),
            say("Gut im Maß", "Mit \(score) Belastung \(isToday ? "liegst" : "lagst") du in deinem Bereich", isToday ? "Von hier an darf es ruhig werden" : "Mehr war nicht nötig"),
        ]
        case .analytic:
            let left = Int(l.high.rounded() - l.score.rounded())
            return [
                say("Belastung \(score), im Ziel", "Dein Bereich \(isToday ? "reicht" : "reichte") von \(range)", left > 0 ? "Bis zum oberen Ende \(isToday ? left == 1 ? "fehlt" : "fehlen" : left == 1 ? "fehlte" : "fehlten") \(Text.count(left, "Punkt", "Punkte"))" : "Damit \(isToday ? "bist" : "warst") du am oberen Ende"),
                say("Im Bereich von \(range)", "Deine Belastung \(isToday ? "liegt" : "lag") bei \(score)", "Der Bereich folgt aus Erholung und üblicher Belastung"),
            ]
        }
    }

    // MARK: Stress

    private static func stress(_ s: BriefingFacts.Stress, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let average = Text.number(s.average), high = Text.duration(s.highMinutes)
        /// Bei hohem Schnitt kann es trotzdem keine Viertelstunde im hohen Bereich geben.
        let hasHigh = s.highMinutes >= 15
        func tip(_ text: String) -> String? { isToday ? text : nil }
        switch persona {
        case .friendly: return [
            say(s.isTense ? "Dein Körper war angespannt" : "Zwischendurch viel Stress", hasHigh ? "Dein Stresswert war \(high) lang hoch" : "Im Schnitt lag dein Stresswert bei \(average)", tip("Ein paar ruhige Minuten mit langsamer Atmung können dir helfen")),
            say(isToday ? "Zeit zum Durchatmen" : "Das war viel Anspannung", hasHigh ? "Da kam einiges zusammen, \(high) lang war dein Stress hoch" : "Da kam einiges zusammen, dein Stresswert lag im Schnitt bei \(average)", tip("Gönn dir eine kleine Pause und atme langsam, das kann guttun")),
        ]
        case .direct: return [
            say(s.isTense ? "Hohe Anspannung" : "Viel Stress dazwischen", hasHigh ? "\(high) mit hohem Stress" : "Stresswert im Schnitt \(average)", tip("Atme ein paar Minuten langsam, das kann helfen")),
            say(isToday ? "Kurz abschalten" : "Stress war hoch", hasHigh ? "Dein Stress war \(high) lang hoch" : "Im Schnitt lag dein Stress bei \(average)", tip("Langsames Atmen kann helfen")),
        ]
        case .calm: return [
            say(s.isTense ? "Dein Tag war angespannt" : "Phasen mit Anspannung", hasHigh ? "Etwa \(high) lagen im hohen Bereich" : "Dein Stresswert lag im Schnitt bei \(average)", tip("Ein paar stille Minuten mit langsamer Atmung können helfen")),
            say(isToday ? "Ein Moment für dich" : "Ein Tag mit Anspannung", "Über den Tag lag dein Stresswert im Schnitt bei \(average)", hasHigh ? "Zeitweise war er deutlich höher" : nil, tip("Setz dich kurz hin und atme langsam, das kann helfen")),
        ]
        case .analytic: return [
            say("Stresswert \(average) im Schnitt", "Davon \(high) im hohen Bereich", tip("Ein paar Minuten mit langsamer Atmung können helfen")),
            say("\(s.isTense ? "Hohe Anspannung" : "Stress mit Spitzen") in Zahlen", "Schnitt \(average), davon \(high) im hohen Bereich", tip("Langsame Atmung kann helfen")),
        ]
        }
    }

    // MARK: Training und Journal

    private static func overreaching(_ ratio: String, _ persona: Persona) -> [Wording] {
        let studies = "In manchen Studien ging ein so schneller Anstieg mit mehr Verletzungen einher"
        switch persona {
        case .friendly: return [
            say("Das war viel auf einmal", "Du hast in den letzten 7 Tagen deutlich mehr gemacht als gewohnt", studies, "Gönn dir ein paar leichtere Tage"),
            say("Schalt einen Gang zurück", "Du hast viel geschafft, aber auch deutlich mehr als sonst", studies, "Sei vorsichtig und mach ein paar Tage leichter"),
        ]
        case .direct: return [
            say("Zu schnell gesteigert", "Das \(ratio)-Fache deiner Gewohnheit in 7 Tagen", studies, "Trainier ein paar Tage leichter"),
            say("Jetzt leichter trainieren", "Du liegst deutlich über deiner Gewohnheit", studies, "Plane leichtere Tage ein"),
        ]
        case .calm: return [
            say("Deutlich mehr als gewohnt", "In den letzten 7 Tagen kam viel zusammen", studies, "Ein paar leichtere Tage sind jetzt die vorsichtige Wahl"),
            say("Nimm etwas Tempo heraus", "Deine Belastung ist zuletzt schnell gestiegen", studies, "Vernünftig sind jetzt ein paar leichtere Tage"),
        ]
        case .analytic: return [
            say("Das \(ratio)-Fache in 7 Tagen", "Gemessen an deiner Gewohnheit ist das ein schneller Anstieg", studies, "Sicher vorhersagen lässt sich das nicht, leichtere Tage sind die vorsichtige Wahl"),
            say("Steiler Anstieg", "Letzte 7 Tage im Vergleich zu deiner Gewohnheit: das \(ratio)-Fache", studies, "Ein paar leichtere Tage bringen das Verhältnis wieder herunter"),
        ]
        }
    }

    private static func building(_ ratio: String, _ persona: Persona) -> [Wording] {
        switch persona {
        case .friendly: [
            say("Du kommst gut voran", "Du machst etwas mehr als gewohnt, und das ohne großen Sprung", "Schön, weiter so"),
            say("Schritt für Schritt mehr", "Deine letzten 7 Tage waren etwas voller als sonst", "Du steigerst dich, aber nicht sprunghaft"),
        ]
        case .direct: [
            say("Du baust auf", "Mehr als gewohnt, aber kein Sprung"),
            say("Du legst zu", "Die Steigerung ist da, aber nicht sprunghaft"),
        ]
        case .calm: [
            say("Du steigerst dich in Ruhe", "Deine letzten 7 Tage lagen etwas über deiner Gewohnheit", "Der Anstieg ist da, aber nicht sprunghaft"),
            say("Ein ruhiger Aufbau", "Du machst nach und nach etwas mehr, ohne großen Sprung"),
        ]
        case .analytic: [
            say("Das \(ratio)-Fache in 7 Tagen", "Verglichen mit deiner Gewohnheit ist das ein Aufbau, aber kein Sprung"),
            say("Fitness im Aufbau", "Deine letzten 7 Tage liegen beim \(ratio)-Fachen deiner Gewohnheit", "Der Anstieg ist nicht sprunghaft"),
        ]
        }
    }

    private static func journal(_ insight: JournalInsight, _ persona: Persona) -> [Wording] {
        let found = insight.differenceText
        switch persona {
        case .friendly: return [
            say("Das fällt im Journal auf", found, "Das ist nur ein Zusammenhang und kein Beweis für eine Ursache"),
            say("Schau mal, dein Journal", found, "Spannend, aber nur ein Zusammenhang, kein Beweis für eine Ursache"),
        ]
        case .direct: return [
            say("Muster im Journal", found, "Ein Zusammenhang, kein Beweis für eine Ursache"),
            say("Aus deinem Journal", found, "Zusammenhang ja, Beweis für eine Ursache nein"),
        ]
        case .calm: return [
            say("Ein Blick ins Journal", found, "Nimm es als Zusammenhang, nicht als Beweis für eine Ursache"),
            say("Dein Journal zeigt etwas", found, "Dieser Zusammenhang kann viele Gründe haben und ist kein Beweis für eine Ursache"),
        ]
        case .analytic: return [
            say("Vergleich im Journal", found, "Verglichen: \(insight.daysWith) gegen \(insight.daysWithout) Tage", "Das ist ein Zusammenhang, kein Beweis für eine Ursache"),
            say("Dein Journal in Zahlen", found, "Grundlage sind \(insight.daysWith) und \(insight.daysWithout) Tage", "Der Zusammenhang ist kein Beweis für eine Ursache"),
        ]
        }
    }
}

private extension BriefingFacts.Vital.Trend {
    var text: String { switch self { case .higher: "höher als sonst"; case .lower: "niedriger als sonst"; case .low: "niedrig" } }
}
