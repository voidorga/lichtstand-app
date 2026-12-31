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

    /// Beispiel für die Auswahl der Persönlichkeit, mit erfundenen Werten.
    static func voiceSample(_ persona: Persona) -> Wording {
        let kind = BriefingFacts.Kind.recovery(.init(score: 74, level: .good, variability: "48 ms", comparison: "+6 % gegenüber üblich (45 ms)", advice: .range(low: 35, high: 55)))
        return BriefingVoice.wordings(BriefingFacts(day: DayKey(number: 0), isToday: true, kind: kind), persona)[0]
    }
}

/// Die vier Stimmen. Jede bekommt dieselben Fakten und liefert je Fall mehrere Fassungen.
/// Freundlich ist warm, Direkt kurz, Ruhig ordnet ein. Nur der Zahlenmensch nennt mehr als zwei Zahlen, dazu Vergleich und Grund.
/// Kein Satz fordert zum Training auf: Der Hinweis steht den ganzen Tag da, auch wenn das Ziel längst erreicht ist oder ein anderer Hinweis bremst.
/// Warnungen bleiben in jeder Stimme Warnungen: Obergrenze, Bitte um einen Eintrag, Studien und `medicalNote` fehlen nie.
enum BriefingVoice {
    typealias Wording = Briefing.Wording

    static func wordings(_ facts: BriefingFacts, _ persona: Persona) -> [Wording] {
        let isToday = facts.isToday
        switch facts.kind {
        case .vitals(let all): return all.count == 1 ? vital(all[0], persona, isToday) : vitals(all, persona, isToday)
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

    private static func vital(_ v: BriefingFacts.Vital, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let own = v.kind == .restingHeartRate ? "dein \(v.name)" : "deine \(v.name)", start = "D\(own.dropFirst())"
        let note = Briefings.medicalNote, usual = v.usual.map { "Üblich sind bei dir \($0.low) bis \($0.high)" }
        switch persona {
        case .friendly: return [
            say(isToday ? "Ein Wert fällt auf" : "Ein Wert fiel auf", "\(start) lag mit \(v.value) \(v.trend.text)", isToday ? "Eine einzelne Nacht sagt noch wenig, behalte es aber im Blick" : "Eine einzelne Nacht sagt noch wenig", note),
            say(isToday ? "Schau auf einen Wert" : "Ein Wert war anders", "In dieser Nacht lag \(own) mit \(v.value) \(v.trend.text)", isToday ? "Eine Nacht allein sagt noch wenig, also achte gut auf dich" : "Eine Nacht allein sagt noch wenig", note),
        ]
        case .direct: return [
            say("Auffälliger Wert", "\(v.name): \(v.value), \(v.trend.text)", "Eine Nacht allein sagt wenig", note),
            say("Ein Wert \(isToday ? "ist" : "war") auffällig", "\(start) war \(v.trend.text): \(v.value)", "Eine einzelne Nacht sagt noch wenig", note),
        ]
        case .calm: return [
            say(isToday ? "Ein Wert weicht ab" : "Ein Wert wich ab", "\(start) lag bei \(v.value), \(isToday ? "das ist" : "das war") \(v.trend.text)", isToday ? "Eine einzelne Nacht sagt noch wenig, beobachte es in Ruhe" : "Eine einzelne Nacht sagt noch wenig", note),
            say("Ein ungewohnter Wert", "\(start) war in dieser Nacht mit \(v.value) \(v.trend.text)", "Für sich genommen sagt das noch wenig", note),
        ]
        case .analytic: return [
            say(isToday ? "Ein Messwert weicht ab" : "Ein Messwert wich ab", "\(v.name): \(v.value) und damit \(v.trend.text)", usual, "Eine einzelne Nacht sagt noch wenig", note),
            say("Ein Wert \(isToday ? "ist" : "war") ungewöhnlich", "\(v.name) \(v.value), \(v.trend.text)", usual, "Ein Messwert allein sagt noch wenig", note),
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
            say(isToday ? "Mehrere Werte fallen auf" : "Mehrere Werte fielen auf", groups, isToday ? "Zusammen spricht das für einen ruhigen Tag, also schon dich heute" : "Zusammen sprach das für einen ruhigen Tag", note),
            say(isToday ? "Gib heute gut auf dich acht" : "Da fiel einiges auf", groups, isToday ? "Mehrere Werte zugleich sind ein Zeichen, es ruhig angehen zu lassen" : "Mehrere Werte zugleich waren ein Zeichen, es ruhig angehen zu lassen", note),
        ]
        case .direct: return [
            say("\(all.count) Werte \(isToday ? "sind" : "waren") auffällig", groups, isToday ? "Mach es heute ruhig" : "Das sprach für Ruhe", note),
            say(isToday ? "Mehrere Werte weichen ab" : "Mehrere Werte wichen ab", groups, isToday ? "Das spricht für einen ruhigen Tag" : "Das sprach für einen ruhigen Tag", note),
        ]
        case .calm: return [
            say(isToday ? "Einige Werte weichen ab" : "Einige Werte wichen ab", groups, isToday ? "Wenn mehreres zugleich abweicht, ist ein ruhiger Tag sinnvoll" : "Weil mehreres zugleich abwich, war ein ruhiger Tag sinnvoll", note),
            say(isToday ? "Heute ist Ruhe sinnvoll" : "Mehrere ungewohnte Werte", groups, isToday ? "Mehrere Abweichungen zugleich sind ein Grund, es langsam anzugehen" : "Mehrere Abweichungen zugleich waren ein Grund für einen ruhigen Tag", note),
        ]
        case .analytic: return [
            say("\(all.count) Werte \(isToday ? "weichen" : "wichen") ab", list, "Mehrere Abweichungen auf einmal \(isToday ? "sprechen" : "sprachen") für einen ruhigen Tag", note),
            say("\(all.count) ungewöhnliche Werte", list, "Mehrere Werte zugleich \(isToday ? "sprechen" : "sprachen") für einen ruhigen Tag", note),
        ]
        }
    }

    // MARK: Erholung

    private static func recovery(_ r: BriefingFacts.Recovery, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        guard persona != .analytic else { return analyticRecovery(r, isToday) }
        let score = "\(Text.number(r.score)) %"
        if r.hasUnusualVitals, r.level != .low, r.advice == nil { return unusualRecovery(r.level, score, persona, isToday) }
        guard isToday else { return pastRecovery(r.level, score, persona) }
        let all = openings(r.level, persona)
        switch r.advice {
        case .limit(let high)?: return limitedRecovery(r.level, "\(Text.number(high)) %", persona)
        case .range(let low, let high)?:
            // Nur das Ziel, keine Einladung. Woher es kommt, steht nur beim Zahlenmenschen.
            let range = "\(Text.number(low)) bis \(Text.number(high)) %"
            switch persona {
            case .direct: return [say(all[0].title, "\(score) Erholung", "Ziel heute: \(range) Belastung"), say(all[1].title, "Dein Ziel heute: \(range) Belastung"),
                                  say(all[2].title, "Stand heute: \(score)", "Dazu passen \(range) Belastung")]
            case .friendly: return zip(all, ["Dein Ziel liegt heute bei \(range) Belastung", "Gut passen heute \(range) Belastung", "Für heute sind \(range) Belastung genau richtig"]).map { say($0.title, $0.lead, $1) }
            default: return zip(all, ["Eine Belastung von \(range) passt heute gut", "Als Ziel für heute eignen sich \(range) Belastung", "\(range) Belastung sind heute ein gutes Maß"]).map { say($0.title, $0.lead, $1) }
            }
        case nil:
            guard persona == .direct else { return all.map { say($0.title, $0.lead, "Der Wert liegt bei \(score)") } }
            return zip(all, ["\(score) Erholung", "Deine Erholung liegt heute bei \(score)", "Stand: \(score) Erholung"]).map { say($0.title, $1) }
        }
    }

    /// Anfang des Hinweises für heute, noch ohne Rat. Nur der Zustand: Schlaf, Belastung und einzelne Werte können am selben Tag anders aussehen.
    private static func openings(_ level: BriefingFacts.Recovery.Level, _ persona: Persona) -> [(title: String, lead: String)] {
        switch (persona, level) {
        case (.friendly, .top): [("Du bist richtig gut erholt", "Schön, dein Körper hat sich bestens erholt"), ("Das sieht richtig gut aus", "Du hast dich sehr gut erholt"), ("Ein richtig guter Wert", "Über so eine Erholung darfst du dich freuen")]
        case (.friendly, .good): [("Du bist gut erholt", "Schön, dein Körper hat neue Kraft gesammelt"), ("Das sieht gut aus", "Du hast dich gut erholt"), ("Ein guter Stand heute", "Dein Körper ist wieder gut bei Kräften")]
        case (.friendly, .fair): [("Noch nicht ganz erholt", "Ein Stück fehlt dir noch, das kommt vor"), ("Ein Stück ist geschafft", "Dein Körper hat sich schon zum Teil erholt"), ("Es fehlt noch etwas", "Ganz erholt bist du noch nicht, und das darf auch mal sein")]
        case (.friendly, .low): [("Dein Körper braucht Ruhe", "Deine Erholung ist niedrig, sei heute gut zu dir"), ("Gönn dir heute Ruhe", "Dein Körper hat noch nicht genug Kraft gesammelt"), ("Heute ist Ausruhen dran", "Deine Erholung ist niedrig, eine Pause tut dir gut")]
        case (.direct, .top): [("Bestens erholt", ""), ("Sehr gut erholt", ""), ("Starke Erholung", "")]
        case (.direct, .good): [("Gut erholt", ""), ("Gute Erholung", ""), ("Erholung ist gut", "")]
        case (.direct, .fair): [("Nicht ganz erholt", ""), ("Zum Teil erholt", ""), ("Mittlere Erholung", "")]
        case (.direct, .low): [("Heute Ruhe", "Deine Erholung ist niedrig"), ("Zu wenig erholt", "Dein Körper braucht Ruhe"), ("Mach heute langsam", "Dein Körper ist noch nicht so weit")]
        case (_, .top): [("Sehr gut erholt", "Deine Erholung ist heute sehr gut"), ("Eine sehr gute Erholung", "Dein Körper hat sich sehr gut erholt"), ("Ein sehr guter Stand", "Deine Erholung liegt heute weit oben")]
        case (_, .good): [("Eine gute Grundlage", "Dein Körper hat sich gut erholt"), ("Die Erholung ist gut", "Dein Körper hat wieder Kraft gesammelt"), ("Dein Körper ist erholt", "Das ist ein guter Stand")]
        case (_, .fair): [("Teilweise erholt", "Dein Körper ist noch dabei, sich zu erholen"), ("Eine mittlere Erholung", "Sie ist noch nicht vollständig, das gehört dazu"), ("Noch nicht vollständig erholt", "Ein Teil der Erholung steht noch aus")]
        case (_, .low): [("Heute ist Ruhe wichtig", "Deine Erholung ist niedrig"), ("Ein Tag zum Ausruhen", "Dein Körper hat sich noch nicht genug erholt"), ("Dein Körper braucht Pause", "Deine Erholung ist niedrig, nimm dir Zeit")]
        }
    }

    /// Mehrere auffällige Werte, aber keine Obergrenze: an früheren Tagen und heute ohne Daten zur Belastung.
    private static func unusualRecovery(_ level: BriefingFacts.Recovery.Level, _ score: String, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let isFair = level == .fair, verb = isToday ? "sind" : "waren", lies = isToday ? "liegt" : "lag"
        switch persona {
        case .friendly: return [
            say(isFair ? isToday ? "Schau auf deine Werte" : "Deine Werte fielen auf" : "Gut erholt, aber auffällig", "Deine Erholung \(lies) bei \(score), \(isFair ? "und mehrere Werte \(verb)" : "trotzdem \(verb) mehrere Werte") ungewöhnlich"),
            isFair ? say("Mehrere Werte \(isToday ? "fallen" : "fielen") auf", "Dazu \(isToday ? "bist" : "warst") du mit \(score) noch nicht ganz erholt")
                : say("Das passt\(isToday ? "" : "e") nicht ganz zusammen", "Du \(isToday ? "bist" : "warst") mit \(score) gut erholt, aber mehrere Werte \(verb) ungewöhnlich"),
        ]
        case .direct: return [
            say(isFair ? "Teils erholt, Werte auffällig" : "Erholt, aber auffällig", "\(score) Erholung, mehrere Werte ungewöhnlich"),
            say("Auffällige Werte", "Mehrere Werte \(isToday ? "weichen" : "wichen") ab", "Erholung \(score)"),
        ]
        default: return [
            say(isFair ? "Teilweise erholt, auffällig" : "Gut erholt, mit Vorbehalt", "Die Erholung \(lies) bei \(score)", "Zugleich \(verb) mehrere Werte ungewöhnlich"),
            say("Ein gemischtes Bild", "Deine Erholung \(isFair ? "\(lies) mit \(score) im mittleren Bereich" : "\(isToday ? "ist" : "war") mit \(score) gut"), mehrere Werte \(isToday ? "weichen" : "wichen") \(isFair ? "zugleich" : "aber") ab"),
        ]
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
        case (.friendly, .top): [say("Du warst bestens erholt", "Schön, deine Erholung lag bei \(score)"), say("Das war richtig gut", "Mit \(score) hatte sich dein Körper bestens erholt")]
        case (.friendly, .good): [say("Du warst gut erholt", "Schön, dein Körper war mit \(score) gut erholt"), say("Das sah gut aus", "Du hattest dich gut erholt, der Wert lag bei \(score)")]
        case (.friendly, .fair): [say("Du warst nicht ganz erholt", "Deine Erholung lag bei \(score), solche Tage gehören dazu"), say("Da fehlte noch ein Stück", "Mit \(score) war dein Körper erst zum Teil erholt")]
        case (.friendly, .low): [say("Dein Körper brauchte Ruhe", "Deine Erholung lag nur bei \(score), da war eine Pause angebracht"), say("Das war wenig Erholung", "Mit \(score) hatte dein Körper eine Pause nötig")]
        case (.direct, .top): [say("Bestens erholt", "\(score) Erholung"), say("Starke Erholung", "Deine Erholung lag bei \(score)")]
        case (.direct, .good): [say("Gut erholt", "\(score) Erholung"), say("Erholung war gut", "Sie lag bei \(score)")]
        case (.direct, .fair): [say("Nicht ganz erholt", "\(score) Erholung"), say("Mittlere Erholung", "Sie lag bei \(score)")]
        case (.direct, .low): [say("Zu wenig erholt", "Nur \(score) Erholung, dein Körper brauchte Ruhe"), say("Erholung war niedrig", "Sie lag nur bei \(score)")]
        case (_, .top): [say("Sehr gut erholt", "Deine Erholung lag an diesem Tag bei \(score)"), say("Eine sehr gute Erholung", "Mit \(score) war dein Körper sehr gut erholt")]
        case (_, .good): [say("Eine gute Erholung", "Sie lag an diesem Tag bei \(score)"), say("Dein Körper war erholt", "Der Wert lag bei \(score), ein guter Stand")]
        case (_, .fair): [say("Teilweise erholt", "Deine Erholung lag an diesem Tag bei \(score), ein mittlerer Wert"), say("Eine mittlere Erholung", "Mit \(score) war sie noch nicht vollständig")]
        case (_, .low): [say("Ein Tag mit wenig Kraft", "Deine Erholung lag nur bei \(score), Ruhe war da sinnvoll"), say("Die Erholung war niedrig", "Bei \(score) brauchte dein Körper Ruhe")]
        }
    }

    private static func analyticRecovery(_ r: BriefingFacts.Recovery, _ isToday: Bool) -> [Wording] {
        let score = "\(Text.number(r.score)) %"
        let rank = switch r.level { case .top: "sehr gut"; case .good: "gut"; case .fair: "mittel"; case .low: "niedrig" }
        let compared = r.variability.map { value in "\(value)\(r.comparison.map { $0.hasPrefix("wie üblich") ? ", wie üblich" : ", \($0)" } ?? "")" }
        // Ein üblicher Wert bringt 58 Punkte. Liegt die HRV darunter und die Erholung ab 70, haben die übrigen Teile mehr Punkte, bei niedriger Erholung umgekehrt.
        let balance: String? = switch r.level {
        case .top, .good: r.comparison?.hasPrefix("−") == true ? "Die übrigen Teile \(isToday ? "gleichen" : "glichen") das aus" : nil
        case .low: r.comparison?.hasPrefix("+") == true ? "Die übrigen Teile \(isToday ? "senken" : "senkten") den Wert" : nil
        case .fair: nil
        }
        let isBare = compared == nil && r.advice == nil
        let advice: [String?]
        switch r.advice {
        case .range(let low, let high)?:
            let range = "\(Text.number(low)) bis \(Text.number(high)) %"
            advice = ["Das Ziel richtet sich nach der Erholung: \(range) Belastung", "Aus der Erholung ergibt sich heute ein Ziel von \(range) Belastung", "Dazu passen heute \(range) Belastung"]
        case .limit(let high)? where r.level == .low:
            let limit = "\(Text.number(high)) %"
            advice = ["Weil die Erholung niedrig ist, gilt heute eine Obergrenze von \(limit) Belastung. Geh früh schlafen", "Obergrenze heute: höchstens \(limit) Belastung, Grund ist die niedrige Erholung. Geh früh schlafen",
                      "Weil die Erholung niedrig ist, belaste dich höchstens bis \(limit) und geh früh schlafen"]
        case .limit(let high)?:
            let limit = "\(Text.number(high)) %"
            advice = ["Weil mehrere Werte ungewöhnlich sind, gilt heute eine Obergrenze von \(limit) Belastung", "Obergrenze heute: höchstens \(limit) Belastung, Grund sind mehrere ungewöhnliche Werte",
                      "Mehrere Werte sind ungewöhnlich, belaste dich deshalb höchstens bis \(limit)"]
        case nil where r.hasUnusualVitals && r.level != .low:
            let verb = isToday ? "sind" : "waren", contrast = r.level == .fair ? "Dazu" : "Trotzdem"
            advice = ["\(contrast) \(verb) mehrere Werte ungewöhnlich", "Mehrere Werte \(verb) zugleich ungewöhnlich", "Auffällig: Mehrere Werte \(verb) ungewöhnlich"]
        case nil: advice = [nil, nil, nil]
        }
        let isMixed = r.hasUnusualVitals && r.level != .low
        return [
            say(isMixed ? "Erholung \(score), auffällig" : "Erholung \(score), \(rank)", compared.map { "Deine Variabilität (HRV) lag bei \($0)" }, balance, isBare ? "Das \(isToday ? "ist" : "war") als \(rank) eingestuft" : nil, advice[0]),
            say("\(r.level == .low ? "Nur " : "")\(score) Erholung", compared.map { "Variabilität (HRV): \($0)" }, balance, isBare ? "Einstufung: \(rank)" : nil, advice[1]),
            say("Erholung \(isToday ? "liegt" : "lag") bei \(score)", "Eingestuft als \(rank)", compared.map { "HRV \($0)" }, balance, advice[2]),
        ]
    }

    // MARK: Schlaf

    private static func sleep(_ s: BriefingFacts.Sleep, _ persona: Persona) -> [Wording] {
        guard persona != .analytic else { return analyticSleep(s) }
        let titles = sleepTitles(s, persona), gap = Text.duration(abs(s.gap)), lacked = Shortfall.verb(minutes: s.gap), was = Text.isSingular(minutes: s.gap) ? "war" : "waren"
        let lengths: [String], tails: [String?]
        switch persona {
        case .friendly:
            lengths = s.isExact ? ["Du hast genau so viel geschlafen, wie du brauchst", "Dein Schlaf war genau lang genug", "Du hast deinen Bedarf genau getroffen"]
                : s.isAlmost ? ["Bis zu deinem Bedarf \(lacked) bloß \(gap)", "Dein Bedarf war bis auf \(gap) gedeckt", "Fast genau so viel, wie du brauchst, es \(lacked) \(gap)"]
                : s.isShort ? ["Dir \(lacked) \(gap) bis zu deinem Bedarf", "Für deinen Bedarf hättest du \(gap) mehr gebraucht", "Ganz gereicht hat es nicht, es \(lacked) \(gap)"]
                : ["Du hast \(gap) mehr geschlafen, als du brauchst", "Du hattest \(gap) mehr Schlaf als nötig", "Dein Bedarf war gedeckt, sogar mit \(gap) obendrauf"]
            tails = switch s.tail {
            case .need(let need)?: ["Gönn dir heute Nacht \(Text.duration(need)) Schlaf", "Heute Nacht brauchst du \(Text.duration(need)), nimm dir die Zeit", "Heute Nacht dürfen es \(Text.duration(need)) sein"]
            case .lightsOut(let clock, _)?: ["Mit Licht aus um \(clock)\u{A0}Uhr bekommst du genug Schlaf", "Mach um \(clock)\u{A0}Uhr das Licht aus, dann reicht die Zeit für deinen Bedarf", "Licht aus um \(clock)\u{A0}Uhr, dann bleibt dir genug Zeit zum Schlafen"]
            default: [nil, nil, nil]
            }
        case .direct:
            lengths = s.isExact ? ["Bedarf genau gedeckt", "Genau so viel wie nötig", "Die Dauer passt"]
                : s.isAlmost ? ["Bedarf fast gedeckt, \(gap) \(lacked)", "Bis auf \(gap) lang genug", "Bedarf bis auf \(gap) gedeckt"]
                : s.isShort ? ["Dir \(lacked) \(gap)", "\(gap) unter deinem Bedarf", "Es \(was) \(gap) zu wenig"] : ["\(gap) über deinem Bedarf", "Bedarf gedeckt, plus \(gap)", "Du hattest \(gap) mehr als nötig"]
            tails = switch s.tail {
            case .need(let need)?: ["Heute Nacht: \(Text.duration(need))", "Heute Nacht brauchst du \(Text.duration(need))", "Plan für heute Nacht \(Text.duration(need)) ein"]
            case .lightsOut(let clock, _)?: ["Licht aus um \(clock)\u{A0}Uhr", "Mach um \(clock)\u{A0}Uhr das Licht aus", "Für genug Schlaf: Licht aus um \(clock)\u{A0}Uhr"]
            default: [nil, nil, nil]
            }
        default:
            lengths = s.isExact ? ["Du hast so viel geschlafen, wie dein Körper braucht", "Die Dauer entsprach deinem Bedarf", "Dein Bedarf war gedeckt"]
                : s.isAlmost ? ["Dein Bedarf war fast gedeckt, es \(lacked) \(gap)", "Die Dauer lag \(gap) unter deinem Bedarf", "Bis auf \(gap) hast du deinen Bedarf erreicht"]
                : s.isShort ? ["Bis zu deinem Bedarf \(lacked) \(gap)", "Du hast \(gap) weniger geschlafen, als du brauchst", "Die Nacht war \(gap) kürzer als dein Bedarf"]
                : ["Du hast \(gap) länger geschlafen, als nötig war", "Dein Bedarf war gedeckt, mit \(gap) Reserve", "Die Nacht war \(gap) länger als dein Bedarf"]
            tails = switch s.tail {
            case .need(let need)?: ["Für heute Nacht sind \(Text.duration(need)) ein gutes Maß", "Plane für heute Nacht in Ruhe \(Text.duration(need)) ein", "Heute Nacht braucht dein Körper \(Text.duration(need))"]
            case .lightsOut(let clock, _)?: ["Lass den Tag ruhig ausklingen und mach um \(clock)\u{A0}Uhr das Licht aus", "Wenn du um \(clock)\u{A0}Uhr das Licht ausmachst, bleibt genug Zeit", "Ein guter Zeitpunkt für Licht aus ist \(clock)\u{A0}Uhr"]
            default: [nil, nil, nil]
            }
        }
        // War die Nacht schwach, obwohl sie lang genug war, steht zuerst der Grund.
        let isReasonFirst = s.standing == .attention && !s.isShort
        let weak = weakness(s).map { weaknessText($0, persona, isShort: s.isShort, isFirst: isReasonFirst) }
        return titles.indices.map { isReasonFirst ? say(titles[$0], weak, lengths[$0], tails[$0]) : say(titles[$0], lengths[$0], weak, tails[$0]) }
    }

    /// Was neben der Dauer schwach war: der teuerste Teil, sonst der schwächste. Es können mehrere sein, deshalb nie „nur“.
    private static func weakness(_ s: BriefingFacts.Sleep) -> BriefingFacts.Sleep.Cause? {
        if let cause = s.cause, cause != .duration { return cause }
        guard case .weakest(let name, _)? = s.tail else { return nil }
        return switch name { case "Tiefschlaf": .deep; case "REM-Schlaf": .rem; case "Pulsabsenkung": .dip; default: .restless }
    }

    private static func weaknessText(_ weak: BriefingFacts.Sleep.Cause, _ persona: Persona, isShort: Bool, isFirst: Bool) -> String {
        switch (persona, weak) {
        case (.friendly, .deep) where isFirst: "Der Tiefschlaf kam zu kurz"
        case (.friendly, .rem) where isFirst: "Der REM-Schlaf kam zu kurz"
        case (.friendly, .dip) where isFirst: "Dein Puls blieb eher hoch"
        case (.friendly, _) where isFirst: "Du warst lange oder oft wach"
        case (.friendly, .deep): isShort ? "Auch der Tiefschlaf kam zu kurz" : "Allerdings kam der Tiefschlaf zu kurz"
        case (.friendly, .rem): isShort ? "Auch der REM-Schlaf kam zu kurz" : "Allerdings kam der REM-Schlaf zu kurz"
        case (.friendly, .dip): isShort ? "Dazu blieb dein Puls eher hoch" : "Allerdings blieb dein Puls eher hoch"
        case (.friendly, _): isShort ? "Dazu warst du lange oder oft wach" : "Allerdings warst du lange oder oft wach"
        case (.direct, .deep): "Wenig Tiefschlaf"
        case (.direct, .rem): "Wenig REM-Schlaf"
        case (.direct, .dip): "Puls blieb hoch"
        case (.direct, _): "Lange oder oft wach"
        case (_, .deep): isShort ? "Auch der Tiefschlaf war knapp" : "Der Tiefschlaf war dabei knapp"
        case (_, .rem): isShort ? "Auch der REM-Schlaf war knapp" : "Der REM-Schlaf war dabei knapp"
        case (_, .dip): "Dein Puls blieb dabei recht hoch"
        default: "Du lagst dabei lange oder öfter wach"
        }
    }

    /// Fehlt Schlaf, sagt es schon der Titel. Sonst stünde „gut geschlafen“ über „es fehlten 45 Min.“.
    private static func sleepTitles(_ s: BriefingFacts.Sleep, _ persona: Persona) -> [String] {
        let isShort = s.standing == .attention ? s.gap >= 30 : s.isShort, isSlight = s.gap < 60
        let short = isSlight ? "etwas zu kurz" : "zu kurz", but = isSlight ? short : "aber zu kurz"
        // Ohne sicheren Schlafwert steht nur die Dauer fest, ein Urteil über die Nacht gibt es dann nicht.
        if s.standing == .unknown {
            return s.isShort ? ["Eine kurze Nacht", "Weniger Schlaf als nötig", "Kürzer geschlafen als nötig"] : ["Lang genug geschlafen", "Genug Stunden geschlafen", "Die Dauer hat gepasst"]
        }
        switch (persona, s.standing) {
        case (.friendly, .good): return isShort ? ["Gut geschlafen, \(but)", "Schöne Nacht, \(but)", "Gut, aber \(short)"] : ["Schön geschlafen", "Das war eine gute Nacht", "Richtig gut geschlafen"]
        case (.friendly, .attention): return isShort ? ["Die Nacht war zu kurz", "Das war zu wenig Schlaf", "Du hast zu wenig geschlafen"] : ["Das war keine gute Nacht", "Eine schwierige Nacht", "Die Nacht war nicht leicht"]
        case (.friendly, _): return isShort ? ["Ganz gut, aber \(short)", "Ordentlich, aber \(short)", "In Ordnung, aber \(short)"] : ["Ganz gut geschlafen", "Eine ordentliche Nacht", "Das war ganz in Ordnung"]
        case (.direct, .good): return isShort ? ["Gut, aber kurz", "Gute Nacht, \(but)", "Schlaf gut, Dauer knapp"] : ["Gut geschlafen", "Starke Nacht", "Schlaf war gut"]
        case (.direct, .attention): return isShort ? ["Zu wenig Schlaf", "Zu kurz geschlafen", "Zu kurze Nacht"] : ["Schwache Nacht", "Schlecht geschlafen", "Schlaf war schwach"]
        case (.direct, _): return isShort ? ["Okay, aber kurz", "Solide, aber kurz", "Schlaf war \(short)"] : ["Schlaf war okay", "Solide Nacht", "Mittlere Nacht"]
        case (_, .good): return isShort ? ["Eine gute Nacht, \(but)", "Guter Schlaf, \(but)", "Gut, wenn auch \(short)"] : ["Eine gute Nacht", "Der Schlaf war gut", "Gut durch die Nacht"]
        case (_, .attention): return isShort ? ["Der Schlaf kam zu kurz", "Eine zu kurze Nacht", "Diesmal zu wenig Schlaf"] : ["Eine schwache Nacht", "Der Schlaf war schwach", "Diese Nacht war nicht gut"]
        default: return isShort ? ["Solide Nacht, \(but)", "Insgesamt \(short)", "Eher eine kurze Nacht"] : ["Eine solide Nacht", "Die Nacht war in Ordnung", "Insgesamt ganz ordentlich"]
        }
    }

    private static func analyticSleep(_ s: BriefingFacts.Sleep) -> [Wording] {
        let asleep = Text.duration(s.asleep), need = Text.duration(s.need), gap = Text.duration(abs(s.gap)), lacked = Shortfall.verb(minutes: s.gap), was = Text.isSingular(minutes: s.gap) ? "war" : "waren"
        let rank = switch s.standing { case .good: "Gut geschlafen"; case .attention: "Schwache Nacht"; case .okay: "Solide Nacht"; case .unknown: "Deine Nacht" }
        let compared = s.isExact ? "Das passt genau" : s.gap > 0 ? "Es \(lacked) \(gap)" : "Das \(was) \(gap) mehr"
        // Die Regelmäßigkeit zählt auch, steht hier aber nie. Deshalb nicht „die meisten Punkte“.
        let cause: String? = switch s.cause {
        case .duration: "Abzug gab es für die Dauer"
        case .deep: "Abzug gab es für den Tiefschlaf"
        case .rem: "Abzug gab es für den REM-Schlaf"
        case .dip: "Abzug gab es für den hohen Puls"
        case .restless: "Abzug gab es für die Wachphasen"
        case nil: nil
        }
        let last: String?, reason: String?
        switch s.tail {
        case .need(let coming)?: last = "Heute Nacht brauchst du \(Text.duration(coming))"; reason = cause
        case .lightsOut(let clock, let coming)?: last = "Mit Licht aus um \(clock)\u{A0}Uhr sind es heute Nacht \(Text.duration(coming))"; reason = cause
        // Verglichen werden nur die Teile neben der Dauer. War sie lang genug, klänge ihr Name wie eine Schwäche.
        case .weakest(let name, let value)?: last = "\(s.isShort ? "Neben der Dauer am schwächsten" : "Am schwächsten"): \(name) mit \(value)"; reason = nil
        case nil: last = nil; reason = cause
        }
        return [
            say("\(rank): \(asleep)", "Dein Bedarf lag bei \(need)", compared, reason, last),
            say("\(rank)\(s.standing == .good ? "," : "") in Zahlen", "Geschlafen \(asleep), Bedarf \(need)", compared, reason, last),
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
            say("Wie war dein Training?", "Zu \(name) fehlt der Puls", "Trag die Anstrengung ein, damit es zu deiner Belastung zählt"),
        ]
        case .analytic: [
            say("Training ohne Puls", "\(name) dauerte \(minutes), Pulswerte fehlen", "Trag ein, wie anstrengend es war, dann lässt sich die Belastung berechnen"),
            say("Anstrengung nicht bekannt", "\(minutes) \(name), aber kein Puls", "Trag die Anstrengung ein, aus ihr und der Dauer entsteht die Belastung"),
        ]
        }
    }

    private static func overload(_ l: BriefingFacts.Load, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let score = "\(Text.number(l.score)) %", high = "\(Text.number(l.high)) %"
        let border = l.isLimit ? "deiner Obergrenze von \(high)" : "deinem Bereich, der bei \(high) \(isToday ? "endet" : "endete")"
        /// `past`: An einem früheren Tag lässt sich nichts mehr planen.
        func rest(_ clear: String, past: String, _ slight: String) -> String? { l.isClear ? isToday ? clear : past : isToday ? slight : nil }
        switch persona {
        case .friendly: return [
            say(isToday ? "Das reicht für heute" : "Das war einiges", "Mit \(score) Belastung \(isToday ? "bist" : "warst") du über \(border)", rest("Gönn dir danach Erholung", past: "Danach war Erholung für dich dran", "Mehr muss heute nicht sein")),
            say(isToday ? "Zeit für eine Pause" : "Ein fordernder Tag", "Deine Belastung \(isToday ? "liegt" : "lag") mit \(score) über \(border)", rest("Plane danach Erholung für dich ein", past: "Danach hattest du dir Erholung verdient", "Lass es ab jetzt ruhig angehen")),
        ]
        case .direct: return [
            say(l.isLimit ? "Über der Obergrenze" : "Über deinem Bereich", "\(score) Belastung, \(l.isLimit ? "Obergrenze" : "Bereich bis") \(high)", rest("Plane danach Erholung ein", past: "Danach war Erholung nötig", "Genug für heute")),
            say(isToday ? "Genug für heute" : "Mehr als empfohlen", "Du \(isToday ? "bist" : "warst") mit \(score) über \(border)", rest("Danach Erholung einplanen", past: "Erholung war danach dran", "Mehr brauchst du nicht")),
        ]
        case .calm: return [
            say(l.isLimit ? "\(l.isClear ? "Über" : "Knapp über") deiner Grenze" : "\(l.isClear ? "Über" : "Knapp über") deinem Bereich", "Deine Belastung \(isToday ? "liegt" : "lag") bei \(score), \(l.isLimit ? "die Obergrenze \(isToday ? "ist" : "war")" : "dein Bereich \(isToday ? "endet" : "endete") bei") \(high)", rest("Plane danach in Ruhe Erholung ein", past: "Danach war Erholung angebracht", "Lass den Tag ruhig ausklingen")),
            say(isToday ? "Lass es nun ruhiger werden" : "Ein voller Tag", "Mit \(score) Belastung \(isToday ? "liegst" : "lagst") du über \(border)", rest("Nimm dir danach Zeit für Erholung", past: "Etwas Erholung war danach das Richtige", "Von hier an genügt Leichtes")),
        ]
        case .analytic:
            let over = Text.count(Int(l.score.rounded() - l.high.rounded()), "Punkt", "Punkte"), range = l.isLimit ? "Obergrenze \(high)" : "Bereich \(Text.number(l.low)) bis \(high)"
            return [
                say("Belastung \(score)", "\(range), also \(over) darüber", rest("Das ist deutlich, plane danach Erholung ein", past: "Das war deutlich, danach war Erholung sinnvoll", "Die Abweichung ist klein")),
                say("\(over) über \(l.isLimit ? "der Grenze" : "dem Bereich")", "Belastung \(score), \(range)", rest("Plane danach Erholung ein", past: "Danach war Erholung sinnvoll", "Das ist nur knapp darüber")),
            ]
        }
    }

    private static func onTarget(_ l: BriefingFacts.Load, _ persona: Persona, _ isToday: Bool) -> [Wording] {
        let score = "\(Text.number(l.score)) %", range = "\(Text.number(l.low)) bis \(Text.number(l.high)) %"
        switch persona {
        case .friendly: return [
            say(isToday ? "Du bist im Zielbereich" : "Du warst im Zielbereich", "Schön, mit \(score) Belastung \(isToday ? "bist du heute in deinem Bereich" : "warst du in deinem Bereich")"),
            say(isToday ? "Dein Ziel ist erreicht" : "Du hast dein Ziel erreicht", isToday ? "Deine Belastung liegt bei \(score), das reicht für heute" : "Deine Belastung lag bei \(score), das hat gereicht"),
            say("Schön, Ziel erreicht", isToday ? "Du bist mit \(score) Belastung in deinem Bereich, mehr braucht es heute nicht" : "Mit \(score) Belastung hast du deinen Bereich getroffen"),
        ]
        case .direct: return [
            say("Im Zielbereich", "\(score) Belastung", isToday ? "Das reicht" : "Das hat gereicht"),
            say("Ziel erreicht", isToday ? "\(score) Belastung, mehr muss nicht sein" : "\(score) Belastung, Bereich getroffen"),
            say(isToday ? "Belastung passt" : "Belastung passte", "Du \(isToday ? "bist" : "warst") mit \(score) im Bereich"),
        ]
        case .calm: return [
            say("Im passenden Bereich", "Deine Belastung \(isToday ? "liegt" : "lag") bei \(score), \(isToday ? "ein gutes Maß für heute" : "ein gutes Maß für diesen Tag")"),
            say("Ein ausgewogener Tag", isToday ? "Du hast dich bisher im richtigen Maß belastet, mit \(score)" : "Du hast dich im richtigen Maß belastet, mit \(score)"),
            say("Gut im Maß", "Mit \(score) Belastung \(isToday ? "liegst" : "lagst") du in deinem Bereich", isToday ? "Von hier an darf es ruhig werden" : "Mehr war nicht nötig"),
        ]
        case .analytic:
            let left = Int(l.high.rounded() - l.score.rounded()), over = Int(l.score.rounded() - l.low.rounded())
            return [
                say("Belastung \(score), im Ziel", "Dein Bereich \(isToday ? "reicht" : "reichte") von \(range)", left > 0 ? "Das obere Ende \(isToday ? "liegt" : "lag") \(Text.count(left, "Punkt", "Punkte")) höher" : "Damit \(isToday ? "bist" : "warst") du am oberen Ende"),
                say("Im Bereich von \(range)", "Deine Belastung \(isToday ? "liegt" : "lag") bei \(score)", over > 0 ? "Das \(isToday ? "sind" : "waren") \(Text.count(over, "Punkt", "Punkte")) über dem unteren Ende" : "Damit \(isToday ? "bist" : "warst") du am unteren Ende"),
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
            say(isToday ? "Zeit zum Durchatmen" : s.isTense ? "Das war viel Anspannung" : "Phasen mit viel Stress", hasHigh ? "Da kam einiges zusammen, \(high) lang war dein Stress hoch" : "Da kam einiges zusammen, dein Stresswert lag im Schnitt bei \(average)", tip("Gönn dir eine kleine Pause und atme langsam, das kann guttun")),
        ]
        case .direct: return [
            say(s.isTense ? "Hohe Anspannung" : "Viel Stress dazwischen", hasHigh ? "\(high) mit hohem Stress" : "Stresswert im Schnitt \(average)", tip("Atme ein paar Minuten langsam, das kann helfen")),
            say(isToday ? "Kurz abschalten" : s.isTense ? "Stress war hoch" : "Zeitweise viel Stress", hasHigh ? "Dein Stress war \(high) lang hoch" : "Im Schnitt lag dein Stress bei \(average)", tip("Langsames Atmen kann helfen")),
        ]
        case .calm: return [
            say(s.isTense ? isToday ? "Viel Anspannung heute" : "Dein Tag war angespannt" : "Phasen mit Anspannung", hasHigh ? "Etwa \(high) lagen im hohen Bereich" : "Dein Stresswert lag im Schnitt bei \(average)", tip("Ein paar stille Minuten mit langsamer Atmung können helfen")),
            say(isToday ? "Ein Moment für dich" : s.isTense ? "Ein Tag mit Anspannung" : "Zeitweise Anspannung", "Über den Tag lag dein Stresswert im Schnitt bei \(average)", hasHigh ? "Zeitweise war er hoch" : nil, tip("Setz dich kurz hin und atme langsam, das kann helfen")),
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
            say("Du kommst gut voran", "Du machst mehr als gewohnt, und das ohne großen Sprung", "Schön, dass du dranbleibst"),
            say("Schritt für Schritt mehr", "Deine letzten 7 Tage waren voller als sonst", "Du steigerst dich, aber nicht sprunghaft"),
        ]
        case .direct: [
            say("Du baust auf", "Mehr als gewohnt, aber kein Sprung"),
            say("Du legst zu", "Die Steigerung ist da, aber nicht sprunghaft"),
        ]
        case .calm: [
            say("Ein stetiger Aufbau", "Deine letzten 7 Tage lagen über deiner Gewohnheit", "Der Anstieg ist da, aber nicht sprunghaft"),
            say("Du steigerst dich", "Zuletzt war es mehr als gewohnt, ohne großen Sprung"),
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
            say("Schau mal, dein Journal", found, "Es ist ein Zusammenhang, aber kein Beweis für eine Ursache"),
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
