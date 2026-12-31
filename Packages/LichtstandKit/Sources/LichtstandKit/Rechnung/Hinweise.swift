import Foundation

/// Die Fakten hinter einem Hinweis, je Tag nur einmal bestimmt. Daraus entstehen der neutrale Text (hier) und die Fassungen je Persönlichkeit (`Hinweisstimmen.swift`).
struct BriefingFacts: Codable, Sendable {
    var day: DayKey, isToday: Bool, kind: Kind

    enum Kind: Codable, Sendable {
        case vitals([Vital])
        /// Letzte 7 Tage im Verhältnis zur Gewohnheit.
        case overreaching(Double), building(Double)
        case recovery(Recovery)
        case sleep(Sleep)
        case unrated(name: String, minutes: Double)
        case overload(Load), onTarget(Load)
        case stress(Stress)
        case journal(JournalInsight)
    }

    struct Vital: Codable, Sendable {
        var kind: VitalReport.Kind, name: String, value: String, usual: Usual?, trend: Trend
        /// `.low`: niedrig, ohne dass es unter dem eigenen Bereich läge.
        enum Trend: String, Codable, Sendable, CaseIterable { case higher, lower, low }
        struct Usual: Codable, Sendable { var low: String, high: String }
    }

    struct Recovery: Codable, Sendable {
        enum Level: String, Codable, Sendable, CaseIterable { case top, good, fair, low }
        enum Advice: Codable, Sendable { case range(low: Double, high: Double), limit(Double) }
        var score: Double, level: Level
        /// Wert der Herzfrequenzvariabilität und Vergleich mit dem Üblichen.
        var variability: String?, comparison: String?
        /// `nil` an früheren Tagen und ohne Belastung.
        var advice: Advice?
        /// Mehrere auffällige Vitalwerte in dieser Nacht. Der neutrale Titel sagt dann „aber auffällige Werte“.
        var hasUnusualVitals = false
    }

    struct Sleep: Codable, Sendable {
        enum Cause: String, Codable, Sendable, CaseIterable { case duration, deep, rem, dip, restless }
        enum Tail: Codable, Sendable {
            case need(Double)
            /// Nur ohne Wecker, sonst verriete die Uhrzeit ihn.
            case lightsOut(String, need: Double)
            case weakest(name: String, value: String)
        }
        var standing: Standing, asleep: Double, need: Double, cause: Cause?, tail: Tail?
        var gap: Double { need - asleep }
        /// Bis hierhin heißt es „genau dein Bedarf“.
        var isExact: Bool { abs(gap) < 5 }
        /// Wenige Minuten sind keine kurze Nacht.
        var isShort: Bool { gap >= 15 }
        var isAlmost: Bool { gap >= 5 && gap < 15 }
    }

    struct Load: Codable, Sendable {
        var score: Double, low: Double, high: Double, isLimit: Bool
        /// Nicht nur knapp darüber.
        var isClear: Bool
    }

    struct Stress: Codable, Sendable { var average: Double, highMinutes: Double, isTense: Bool }
}

/// Kurze Hinweise je Tag, höchstens vier. Reihenfolge = Wichtigkeit.
enum Briefings {
    static let medicalNote = "Lichtstand ist kein Medizinprodukt. Wenn du dich krank fühlst oder die Werte so bleiben, wende dich an eine Arztpraxis."

    static func make(_ day: DayContext, isToday: Bool, training: TrainingStatusReport?, insight: JournalInsight?, now: Date, calendar: Calendar) -> [Briefing] {
        let r = day.report
        let morning = min(day.night?.session.end ?? day.start.addingTimeInterval(8 * 3600), day.limit)
        var list: [Briefing] = []
        func add(_ topic: Briefing.Topic, _ title: String, _ kind: BriefingFacts.Kind, at date: Date, isWarning: Bool = false) {
            let facts = BriefingFacts(day: day.key, isToday: isToday, kind: kind)
            list.append(Briefing(id: "\(day.key)-\(topic.rawValue)", topic: topic, title: title, text: neutral(facts), date: date, isWarning: isWarning, facts: facts))
        }

        let unusual = r.unusualVitals
        if !unusual.isEmpty {
            add(.vitals, unusual.count == 1 ? "Ein Wert ist ungewöhnlich" : "\(unusual.count) Werte sind ungewöhnlich", .vitals(unusual.compactMap(vital)), at: morning, isWarning: true)
        }

        // Eine Überlastung gehört nach vorn, sonst fällt sie an vollen Tagen aus den vier Hinweisen heraus.
        if let training, let ratio = training.ratio, training.phase == .overreaching {
            add(.training, training.headline, .overreaching(ratio), at: day.limit, isWarning: true)
        }

        if let recovery = r.recovery {
            add(.recovery, recovery.headline, .recovery(facts(recovery, load: isToday ? r.load : nil, hasUnusualVitals: unusual.count > 1)), at: morning, isWarning: r.load?.isLimitOnly == true || recovery.standing == .attention)
        }

        if let sleep = r.sleep {
            add(.sleep, sleep.headline, .sleep(facts(sleep, isToday: isToday, now: now, calendar: calendar)), at: morning,
                isWarning: sleep.standing == .attention || sleep.score == nil && SleepScore.isTooShort(sleep.asleepMinutes, need: sleep.needMinutes))
        }

        if let open = day.load?.unrated.first {
            add(.load, "Anstrengung fehlt", .unrated(name: open.title ?? open.kind.name, minutes: open.minutes), at: open.end, isWarning: true)
        } else if let load = r.load {
            let facts = BriefingFacts.Load(score: load.score, low: load.targetLow, high: load.targetHigh, isLimit: load.isLimitOnly, isClear: load.standing == .attention)
            switch load.targetPosition {
            case .above: add(.load, load.headline, .overload(facts), at: day.limit, isWarning: true)
            case .within where !load.isLimitOnly: add(.load, load.headline, .onTarget(facts), at: day.limit)
            default: break
            }
        }

        if let stress = r.stress, stress.standing == .attention || stress.minutesHigh >= 90 {
            add(.stress, stress.headline, .stress(.init(average: stress.average, highMinutes: stress.minutesHigh, isTense: stress.standing == .attention)), at: stress.updated ?? day.limit, isWarning: true)
        }

        if let training, let ratio = training.ratio, training.phase == .building {
            add(.training, training.headline, .building(ratio), at: day.limit)
        }
        if let insight {
            list.append(.journal(insight, on: day.key, at: day.limit))
        }
        return Array(list.prefix(4))
    }

    // MARK: Fakten

    private static func vital(_ v: VitalReport) -> BriefingFacts.Vital? {
        guard let value = v.value else { return nil }
        let digits = VitalsModel.describe(v.kind).digits, unit = v.unit.hasPrefix("/") ? v.unit : " " + v.unit
        let usual = v.low.flatMap { low in v.high.map { BriefingFacts.Vital.Usual(low: Text.number(low, digits), high: Text.number($0, digits)) } }
        return .init(kind: v.kind, name: v.name, value: "\(Text.number(value, digits))\(unit)", usual: usual, trend: v.high.map { value > $0 } == true ? .higher : v.low.map { value < $0 } == true ? .lower : .low)
    }

    /// `load`: nur für heute, früher gibt es keinen Rat mehr.
    private static func facts(_ recovery: RecoveryReport, load: LoadReport?, hasUnusualVitals: Bool) -> BriefingFacts.Recovery {
        let level: BriefingFacts.Recovery.Level = recovery.standing == .attention ? .low : recovery.standing != .good ? .fair : recovery.score >= RecoveryModel.strong ? .top : .good
        let part = recovery.parts.first { $0.id == "hrv" }
        return .init(score: recovery.score, level: level, variability: part?.valueText, comparison: part?.comparison,
                     advice: load.map { $0.isLimitOnly ? .limit($0.targetHigh) : .range(low: $0.targetLow, high: $0.targetHigh) }, hasUnusualVitals: hasUnusualVitals)
    }

    private static func facts(_ sleep: SleepReport, isToday: Bool, now: Date, calendar: Calendar) -> BriefingFacts.Sleep {
        let gap = sleep.needMinutes - sleep.asleepMinutes, isShort = isToday && (gap >= 20 || sleep.debtMinutes >= 60)
        var tail: BriefingFacts.Sleep.Tail?
        if isShort, sleep.tonight.followsAlarm {
            // Zu Hinweisen kann man den Assistenten fragen, die Weckzeit gehört dort nicht hin.
            tail = .need(sleep.tonight.needMinutes)
        } else if isShort, sleep.tonight.bedtime > now {
            tail = .lightsOut(Text.time(sleep.tonight.bedtime, calendar), need: sleep.tonight.needMinutes)
        } else if let weak = sleep.parts.filter({ $0.id != "duration" }).min(by: { $0.points < $1.points }), weak.standing == .attention {
            tail = .weakest(name: weak.name, value: weak.valueText)
        }
        let cause: BriefingFacts.Sleep.Cause? = switch sleep.standing == .good ? nil : SleepScore.costliest(sleep.parts, missing: gap) {
        case "duration": .duration
        case "deep": .deep
        case "rem": .rem
        case "dip": .dip
        case "efficiency", "continuity": .restless
        default: nil
        }
        return .init(standing: sleep.standing, asleep: sleep.asleepMinutes, need: sleep.needMinutes, cause: cause, tail: tail)
    }

    // MARK: Neutraler Text

    /// Gilt überall außer auf der Übersicht, auch für alles, was an ein Sprachmodell geht.
    static func neutral(_ facts: BriefingFacts) -> String {
        switch facts.kind {
        case .vitals(let all):
            let names = all.map { v in "\(v.name) \(v.value)\(v.usual.map { " (üblich \($0.low) bis \($0.high))" } ?? "")" }
            return "\(names.joined(separator: ", ")). \(all.count > 1 ? "Mehrere Abweichungen zugleich sprechen für einen ruhigen Tag. " : "Eine einzelne Nacht sagt noch wenig. ")\(medicalNote)"
        case .overreaching(let ratio):
            return "Deine letzten 7 Tage liegen beim \(Text.number(ratio, 1))-Fachen deiner Gewohnheit. In manchen Studien ging ein so schneller Anstieg mit mehr Verletzungen einher. Ein paar leichtere Tage sind die vorsichtige Wahl."
        case .building(let ratio):
            return "Deine letzten 7 Tage liegen beim \(Text.number(ratio, 1))-Fachen deiner Gewohnheit. Du steigerst dich, aber nicht sprunghaft."
        case .recovery(let r):
            let hrv = r.variability.map { " Deine Herzfrequenzvariabilität lag bei \($0)\(r.comparison.map { ", \($0)" } ?? "")." } ?? ""
            let advice = switch r.advice {
            case .limit(let high)?: " Belaste dich heute höchstens bis \(Text.number(high)) %" + (r.level == .low ? " und geh früh schlafen." : ", weil mehrere Werte ungewöhnlich sind.")
            case .range(let low, let high)?:
                r.level == .good || r.level == .top ? " Heute passt ein Belastungsziel von \(Text.number(low)) bis \(Text.number(high)) %." : " Ein mittlerer Tag mit \(Text.number(low)) bis \(Text.number(high)) % Belastung passt gut."
            case nil: ""
            }
            return "Deine Erholung liegt bei \(Text.number(r.score)) %.\(hrv)\(advice)"
        case .sleep(let s):
            let tail = switch s.tail {
            case .need(let minutes)?: Text.sentence(" Heute Nacht brauchst du \(Text.duration(minutes)) Schlaf")
            case .lightsOut(let clock, let need)?: Text.sentence(" Mit Licht aus um \(clock) kommst du heute Nacht auf \(Text.duration(need))")
            case .weakest(let name, let value)?: Text.sentence(" Am schwächsten: \(name) mit \(value)")
            case nil: ""
            }
            return "Du hast \(Text.duration(s.asleep)) geschlafen, \(s.isExact ? "genau dein Bedarf." : "\(Text.duration(abs(s.gap))) \(s.gap > 0 ? "unter" : "über") deinem Bedarf.")\(tail)"
        case .unrated(let name, let minutes):
            return "Für „\(name)“ (\(Text.duration(minutes))) gibt es keinen Puls. Trag ein, wie anstrengend es war, dann zählt das Training zu deiner Belastung."
        case .overload(let l):
            return "Deine Belastung liegt bei \(Text.number(l.score)) %, \(l.isLimit ? "die Obergrenze war" : "dein Bereich endet bei") \(Text.number(l.high)) %.\(l.isClear ? " Plane danach Erholung ein." : "")"
        case .onTarget(let l):
            return "Deine Belastung liegt bei \(Text.number(l.score)) % und damit im Bereich von \(Text.number(l.low)) bis \(Text.number(l.high)) %."
        case .stress(let s):
            return "Dein Stresswert lag im Schnitt bei \(Text.number(s.average)), davon \(Text.duration(s.highMinutes)) im hohen Bereich.\(facts.isToday ? " Ein paar ruhige Minuten mit langsamer Atmung können helfen." : "")"
        case .journal(let insight):
            return "\(insight.differenceText) Das ist ein Zusammenhang, kein Beweis für eine Ursache."
        }
    }
}

public extension Briefing {
    /// Hinweis zu einem Zusammenhang aus dem Journal. Er trägt ihn bei sich, damit seine Herkunft bekannt bleibt.
    static func journal(_ insight: JournalInsight, on day: DayKey, at date: Date) -> Briefing {
        let facts = BriefingFacts(day: day, isToday: true, kind: .journal(insight))
        return Briefing(id: "\(day)-\(Topic.journal.rawValue)", topic: .journal, title: "Aus deinem Journal", text: Briefings.neutral(facts), date: date, insight: insight, facts: facts)
    }
}
