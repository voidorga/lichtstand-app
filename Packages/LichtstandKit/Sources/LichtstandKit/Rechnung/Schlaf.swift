import Foundation

/// Aufbereiteter Hauptschlaf eines Tages.
struct Night {
    var session: SleepSession
    var asleep: Double, inBed: Double
    var onset: Date, wake: Date                 // erster und letzter Schlafmoment
    var latency: Double?
    /// Wachzeit zwischen Einschlafen und Aufwachen; `nil`, wenn die Quelle keine Wachphasen kennt.
    var awakeAfterOnset: Double?
    var awakenings: Int                         // Wachphasen ab 5 Minuten
    var stages: [SleepStage: Double]
    var heartRate: Double?
    /// RMSSD oder SDNN, je nach `NightBasis`.
    var hrv: Double?
    /// Aus wie vielen Messungen von Apple Health die SDNN stammt, `nil`, wenn das nicht bekannt ist.
    var sdnnCount: Int?
    var wakingHeartRate: Double?
    var efficiency: Double { inBed > 0 ? Maths.clamp(asleep / inBed, 0, 1) : 0 }
    var dip: Double? {
        guard let heartRate, let wakingHeartRate, wakingHeartRate > 0 else { return nil }
        return (wakingHeartRate - heartRate) / wakingHeartRate
    }

    /// `sourceShowsWake`: Die Quelle hat in den Nächten davor Wachzeit gezeigt, siehe `SleepModel.showsWake`.
    init?(day: DayContext, previous: DayContext?, basis: NightBasis, sourceShowsWake: Bool = false) {
        guard let session = day.record.sleep, session.asleepMinutes > 0,
              let first = session.segments.first(where: { $0.stage.isAsleep }), let last = session.segments.last(where: { $0.stage.isAsleep }) else { return nil }
        self.session = session
        asleep = session.asleepMinutes; inBed = session.inBedMinutes; onset = first.start; wake = last.end
        let lead = onset.timeIntervalSince(session.start) / 60
        latency = lead > 0 ? lead : nil

        var cursor = onset, awake = 0.0, long = 0
        for s in session.segments where s.stage.isAsleep {
            let gap = s.start.timeIntervalSince(cursor) / 60
            if gap > 0 { awake += gap; if gap >= 5 { long += 1 } }
            cursor = max(cursor, s.end)
        }
        let knowsWake = session.hasStages || sourceShowsWake || awake > 0 || session.segments.contains { $0.stage == .awake }
        awakeAfterOnset = knowsWake ? awake : nil
        awakenings = long
        var minutes = Dictionary(grouping: session.segments, by: \.stage).mapValues { $0.reduce(0) { $0 + $1.minutes } }.filter { $0.value > 0 }
        // Manche Quellen lassen Wachzeit nur als Lücke zwischen den Phasen stehen, auch neben gemessenen Wachphasen. Sie zählt mit, sonst stünde dort zu wenig oder 0.
        if session.hasStages {
            let measured = session.segments.filter { $0.stage == .awake }.reduce(0.0) { $0 + max(0, min($1.end, last.end).timeIntervalSince(max($1.start, first.start)) / 60) }
            if awake - measured > 0.5 { minutes[.awake, default: 0] += awake - measured }
        }
        stages = minutes

        // Fehlt der fertige Wert, entsteht er hier genauso wie beim Lesen aus Apple Health.
        let samples: [Sample] = (previous?.record.heartRate ?? []) + day.record.heartRate
        heartRate = day.record.overnightHeartRate ?? NightValues.pulse(samples, in: session)
        if basis.variability == .rmssd { hrv = day.record.overnightRMSSD } else {
            let single = (previous?.record.hrv ?? []) + day.record.hrv, count = NightValues.asleep(single, in: session).count
            hrv = day.record.overnightHRV ?? NightValues.sdnn(single, in: session)
            sdnnCount = count > 0 ? count : nil
        }

        // Wachpuls der 16 Stunden vor dem Schlaf, ohne Trainings (plus 30 Minuten Nachlauf) und Schlafzeiten.
        let window = Span(start: session.start.addingTimeInterval(-16 * 3600), end: session.start)
        var blocked = day.trainingSpans(tail: 1800) + day.record.naps.map(Span.init)
        if let previous { blocked += previous.trainingSpans(tail: 1800) + previous.sleepSpans }
        let waking = samples.filter { s in window.contains(s.date) && !blocked.contains { $0.contains(s.date) } }
        wakingHeartRate = waking.count >= 24 ? Maths.mean(waking.map(\.value)) : nil
    }
}

/// Zusammensetzung des Bedarfs für eine Nacht, alles in Minuten und auf 5 Minuten gerundet.
struct SleepNeed: Equatable {
    var goal: Double, load: Double, debt: Double
    var total: Double { goal + load + debt }
}

/// Schlafbedarf, Schlafkonto und Gewohnheiten über die Tage hinweg.
struct SleepModel {
    let profile: UserProfile
    private var balance = Baseline()             // Schlafziel minus Schlaf samt Nickerchen, je Tag
    private var efficiencies = Baseline(), latencies = Baseline()
    private var wakeTimes: [(day: Int, isWeekend: Bool, minutes: Double)] = []
    private var rhythm: [(day: Int, onset: Double, wake: Double)] = []
    /// Nächte ohne Phasen, und ob darin trotzdem Wachzeit stand, als Abschnitt oder als Lücke.
    private var withoutStages: [(day: Int, hasWake: Bool)] = []

    init(profile: UserProfile) { self.profile = profile }

    /// Zeigt eine Quelle ohne Phasen sonst Wachzeit, ist eine Nacht ohne eine einzige Lücke durchgeschlafen und nicht ungemessen.
    /// Eine einzelne Lücke kann auch von einem Neustart der Aufzeichnung kommen. Deshalb gilt es erst ab drei solchen Nächten und nur, wenn sie
    /// unter den Nächten ohne Phasen der letzten 60 Tage die Mehrheit sind. Nächte mit Phasen zählen nicht, sie kommen von einer anderen Quelle.
    func showsWake(before day: Int) -> Bool {
        let recent = withoutStages.suffix(60).filter { day - $0.day <= 60 }, wake = recent.filter { $0.hasWake }.count
        return wake >= 3 && wake * 2 > recent.count
    }

    /// Das gewählte Schlafziel, ohne Wahl die Empfehlung für das Alter. Kurze Nächte senken es nie.
    func goal(age: Double?) -> Double {
        if let own = profile.ownSleepGoal { return own }
        return SleepGoal(age: age).recommended
    }

    /// Schlafkonto aus den 7 Tagen vor `day`: Der Vortag zählt ganz, jeder Tag davor ein Siebtel weniger. Je Tag zählen höchstens 5 Std. Fehlschlaf und 1 Std. Überschuss.
    /// Unter 0 fehlt Schlaf.
    func account(before day: Int) -> Double {
        -balance.aged(before: day, window: 7).reduce(0) { $0 + Double(8 - $1.age) / 7 * Maths.clamp($1.value, -60, 300) }
    }
    /// Defizit: das Konto, solange es im Minus ist.
    func debt(before day: Int) -> Double { max(0, -account(before: day)) }

    /// Bedarf der Nacht, die am Tag `day` endet. Das Defizit verteilt sich auf 4 Nächte, höchstens 90 Min. je Nacht.
    /// Ein Nickerchen steckt schon im Konto und zählt deshalb kein zweites Mal. `loadBefore` stammt vom Vortag.
    func need(for day: Int, age: Double?, loadBefore: Double?) -> SleepNeed {
        let load = Maths.curve(loadBefore ?? 0, [(40, 0), (60, 8), (80, 18), (100, 30)])
        return SleepNeed(goal: goal(age: age), load: Self.round5(load), debt: Self.round5(min(90, debt(before: day) / 4)))
    }

    /// Wie weit Einschlafen und Aufwachen dieser Nacht von den eigenen üblichen Zeiten der 14 Tage davor abweichen, im Mittel beider, in Minuten.
    /// `nil` bei weniger als fünf Nächten und ohne übliche Zeit, etwa bei Schichtarbeit: Drei Nächte liegen über vier Stunden daneben oder 40 % der Nächte über 75 Minuten.
    /// Das Zweite trifft den wöchentlichen Wechsel, auch wenn eine Nacht fehlt. Ein spätes Wochenende (4 von 14) bleibt darunter.
    /// Der Wecker kommt hier nicht vor, nur gemessener Schlaf.
    func shift(of night: Night, on day: Int, calendar: Calendar) -> Double? {
        let recent = rhythm.filter { $0.day < day && $0.day >= day - 14 }
        guard recent.count >= 5, let onset = Self.usualTime(recent.map(\.onset)), let wake = Self.usualTime(recent.map(\.wake)) else { return nil }
        func distance(_ a: Double, _ b: Double) -> Double { (abs(Self.turn(from: onset, to: a)) + abs(Self.turn(from: wake, to: b))) / 2 }
        let before = recent.map { distance($0.onset, $0.wake) }
        guard before.filter({ $0 > 240 }).count < 3, Double(before.filter { $0 > 75 }.count) < 0.4 * Double(before.count) else { return nil }
        let times = Self.times(night, calendar: calendar)
        return distance(times.onset, times.wake)
    }

    /// Übliche Uhrzeit: der Median um das Kreismittel. Eine einzelne späte Nacht verschiebt ihn kaum.
    private static func usualTime(_ minutes: [Double]) -> Double? {
        guard let middle = Maths.meanTimeOfDay(minutes), let median = Maths.quantile(minutes.map { turn(from: middle, to: $0) }, 0.5) else { return nil }
        return middle + median
    }
    /// Kürzester Weg zwischen zwei Uhrzeiten, −720 bis 720 Minuten.
    private static func turn(from a: Double, to b: Double) -> Double {
        let gap = (b - a).truncatingRemainder(dividingBy: 1440)
        return gap > 720 ? gap - 1440 : gap < -720 ? gap + 1440 : gap
    }
    /// Uhrzeiten dort, wo geschlafen wurde: Nach einer Reise wären die Nächte davor sonst um Stunden verschoben.
    private static func times(_ night: Night, calendar: Calendar) -> (onset: Double, wake: Double) {
        let local = night.session.local(calendar)
        func minute(_ date: Date) -> Double {
            let c = local.dateComponents([.hour, .minute], from: date.addingTimeInterval(30))      // auf die nächste Minute gerundet
            let hour: Int = c.hour ?? 0, minutes: Int = c.minute ?? 0
            return Double(hour * 60 + minutes)
        }
        return (minute(night.onset), minute(night.wake))
    }

    mutating func add(_ day: DayContext, goal: Double, calendar: Calendar) {
        guard let night = day.night else { return }
        balance.add(day.number, goal - night.asleep - day.napMinutes)
        let times = Self.times(night, calendar: calendar)
        rhythm.append((day.number, times.onset, times.wake))
        if !night.session.hasStages { withoutStages.append((day.number, (night.awakeAfterOnset ?? 0) > 0 || night.session.minutes(.awake) > 0)) }
        if night.awakeAfterOnset != nil { efficiencies.add(day.number, night.efficiency) }
        if let l = night.latency { latencies.add(day.number, min(l, 60)) }
        // Uhrzeit dort, wo geschlafen wurde: Nach einer Reise wären die Nächte davor sonst um Stunden verschoben.
        let c = night.session.local(calendar).dateComponents([.hour, .minute], from: night.session.end)
        let wakeMinute: Int = (c.hour ?? 7) * 60 + (c.minute ?? 0)
        wakeTimes.append((day.number, day.key.weekday > 5, Double(wakeMinute)))
    }

    /// Plan für die Nacht nach `day`. Aufstehzeit: übliche Zeit an gleichen Wochentagen (Arbeitstag oder Wochenende),
    /// oder der Wecker, wenn er höchstens vier Stunden daneben liegt.
    func tonight(after day: DayContext, need: SleepNeed, alarm: WakeAlarm? = nil, calendar: Calendar) -> TonightPlan {
        let next = DayKey(number: day.number + 1), weekend = next.weekday > 5
        let recent = wakeTimes.suffix(28).filter { $0.day > day.number - 28 }
        let same = recent.filter { $0.isWeekend == weekend }.map(\.minutes)
        let usual = Maths.meanTimeOfDay(same.count >= 3 ? same : recent.map(\.minutes)) ?? 420
        let minute = Int(Self.round5(usual)) % 1440
        let rings = alarm.flatMap { (alarm: WakeAlarm) -> Date? in
            let gap = abs(alarm.hour * 60 + alarm.minute - minute)
            return min(gap, 1440 - gap) <= 240 ? alarm.occurrence(on: next, calendar: calendar) : nil
        }
        let wake = rings ?? calendar.date(from: DateComponents(year: next.year, month: next.month, day: next.day, hour: minute / 60, minute: minute % 60))
            ?? day.end.addingTimeInterval(usual * 60)
        let efficiency = efficiencies.stats(before: day.number + 1, window: 14).map { Maths.clamp($0.mean, 0.75, 1) }
        let latency = latencies.stats(before: day.number + 1, window: 14)?.mean ?? 0
        // Ohne gemessene Wachzeiten gilt die Annahme von 90 % Schlafeffizienz.
        let extra = max(efficiency == nil ? 0 : latency, need.total / (efficiency ?? 0.9) - need.total)
        let inBedExtra = Self.round5(extra)
        var reasons = ["\(Text.duration(need.goal)) \(profile.ownSleepGoal == nil ? (profile.birthDate == nil ? "empfohlen für Erwachsene" : "empfohlen für dein Alter") : "Schlafziel")"]
        if need.load > 0 { reasons.append("+\(Text.duration(need.load)) wegen Belastung") }
        if need.debt > 0 { reasons.append("+\(Text.duration(need.debt)) für dein Schlafdefizit\(day.napMinutes > 0 ? ", dein Nickerchen ist schon abgezogen" : "")") }
        if inBedExtra > 0 { reasons.append("\(Text.duration(inBedExtra)) früher ins Bett für Einschlafen und Wachzeiten") }
        return TonightPlan(needMinutes: need.total, bedtime: wake.addingTimeInterval(-(need.total + inBedExtra) * 60), wakeTime: wake, reasons: reasons, followsAlarm: rings != nil)
    }

    static func round5(_ x: Double) -> Double { (x / 5).rounded() * 5 }
}

enum SleepScore {
    /// Über 85 sehr gut, 70 bis 85 normal, darunter schwach. Es zählt der gerundete Wert, wie er dasteht.
    static func standing(_ score: Double) -> Standing {
        let shown = score.rounded()
        return shown > 85 ? .good : shown >= 70 ? .okay : .attention
    }
    /// Allein wegen der Dauer schwach. Sie ist gemessen, deshalb gilt das auch, wenn der Wert nur geschätzt ist.
    static func isTooShort(_ asleep: Double, need: Double) -> Bool { standing(durationPoints(asleep / max(need, 1))) == .attention }
    /// Name des Teils, der nur auf der Schlafseite steht.
    static let regularityID = "regularity"

    /// Tiefschlafziel als Anteil am Bedarf, sinkt zwischen 30 und 70 Jahren.
    static func deepShare(age: Double?, sex: Sex) -> Double {
        guard let age, sex != .unspecified else { return 0.125 }
        let start = sex == .male ? 0.13 : 0.14
        return Maths.curve(age, [(30, start), (70, start - 0.04)])
    }
    static let remShare = 0.21

    static func durationPoints(_ ratio: Double) -> Double {
        Maths.curve(ratio, [(0.3, 0), (0.5, 18), (0.7, 43), (0.8, 60), (0.9, 80), (1, 97), (1.05, 100)])
    }
    static func stagePoints(_ ratio: Double) -> Double { Maths.curve(ratio, [(0, 0), (0.5, 45), (0.8, 80), (1, 95), (1.2, 100)]) }
    static func dipPoints(_ dip: Double) -> Double {
        Maths.curve(dip, [(-0.05, 0), (0, 20), (0.05, 45), (0.10, 75), (0.15, 92), (0.20, 100)])
    }
    /// Nur wie lange man wach lag. 20 Minuten in acht Stunden sind frei, ab 65 Jahren 30, dazu bis zu 30 Minuten zum Einschlafen (NSF 2017).
    static func efficiencyPoints(_ night: Night, age: Double?) -> Double {
        let free = min(night.latency ?? 0, 30) + (isOlder(age) ? 10 : 0), awake = max(0, night.inBed - night.asleep - free)
        return Maths.curve(night.asleep / max(night.asleep + awake, 1), [(0.80, 0), (0.84, 15), (0.875, 40), (0.92, 75), (0.96, 100)])
    }
    /// Nur wie oft man länger wach war. Eine Wachphase ist frei, ab 65 Jahren zwei (NSF 2017).
    static func continuityPoints(awakenings: Int, age: Double?) -> Double {
        Maths.curve(Double(isOlder(age) ? awakenings - 1 : awakenings), [(0, 100), (1, 100), (2, 75), (3, 55), (4, 38), (6, 10), (8, 0)])
    }
    private static func isOlder(_ age: Double?) -> Bool { (age ?? 0) >= 65 }
    static func regularityPoints(_ shift: Double) -> Double { Maths.curve(shift, [(0, 100), (30, 90), (60, 65), (120, 25), (180, 0)]) }

    /// Alle sieben Teile. `shift`: Abweichung von den üblichen Zeiten, siehe `SleepModel.shift`.
    static func parts(_ night: Night, need: Double, shift: Double?, age: Double?, sex: Sex) -> [ScorePart] {
        var parts: [ScorePart] = []
        let gap = night.asleep - need
        parts.append(ScorePart("duration", "Schlafdauer", points: durationPoints(night.asleep / max(need, 1)), weight: 0.45, value: Text.duration(night.asleep),
                               comparison: abs(gap) < 5 ? "genau dein Bedarf" : "\(Text.duration(abs(gap))) \(gap < 0 ? "unter" : "über") deinem Bedarf"))
        if night.session.hasStages {
            for (stage, name, share) in [(SleepStage.deep, "Tiefschlaf", deepShare(age: age, sex: sex)), (.rem, "REM-Schlaf", remShare)] {
                let minutes = night.stages[stage] ?? 0, target = need * share
                parts.append(ScorePart(stage.rawValue, name, points: stagePoints(minutes / max(target, 1)), weight: 0.06, value: Text.duration(minutes),
                                       comparison: "Ziel \(Text.duration(target))"))
            }
        }
        if let dip = night.dip {
            parts.append(ScorePart("dip", "Pulsabsenkung", points: dipPoints(dip), weight: 0.05, value: Text.percent(dip),
                                   comparison: dip >= 0.1 ? "\(ScorePart.inUsualRange) ab 10 %" : "unter den üblichen 10 %"))
        }
        if let awake = night.awakeAfterOnset {
            parts.append(ScorePart("efficiency", "Schlafeffizienz", points: efficiencyPoints(night, age: age), weight: 0.20, value: Text.percent(night.efficiency),
                                   comparison: "\(Text.duration(awake)) wach"))
            parts.append(ScorePart("continuity", "Durchschlafen", points: continuityPoints(awakenings: night.awakenings, age: age), weight: 0.07,
                                   value: "\(night.awakenings)-mal wach", comparison: "mindestens 5 Min. am Stück"))
        }
        parts = parts.balanced()
        if let shift {
            // Immer 11 %: Fehlen Schlafphasen, soll sie nicht mehr zählen als sonst.
            let share = 0.11
            for index in parts.indices { parts[index].weight *= 1 - share }
            parts.append(ScorePart(regularityID, "Regelmäßigkeit", points: regularityPoints(shift), weight: share, value: Text.duration(shift),
                                   comparison: "neben deinen üblichen Zeiten"))
        }
        return parts
    }

    /// Der Teil, der die meisten Punkte kostet. Er zählt nur, wenn er mindestens 3 Punkte kostet, und die Dauer nur, wenn mindestens 20 Minuten fehlen.
    /// Sonst stünde bei verschobenen Zeiten ein falscher Grund da. Überschrift und Hinweis nennen damit denselben.
    static func costliest(_ parts: [ScorePart], missing: Double) -> String? {
        func cost(_ part: ScorePart) -> Double { part.weight * (100 - part.points) }
        let counted: [ScorePart] = parts.filter { (part: ScorePart) -> Bool in cost(part) >= 3 && (part.id != "duration" || missing >= 20) }
        return counted.max { cost($0) < cost($1) }?.id
    }

    static func headline(_ score: Double, parts: [ScorePart], missing: Double) -> String {
        let level = standing(score)
        // Auch über 85 kann bei hohem Bedarf eine Stunde fehlen, und der Satz darunter nennt sie.
        if level == .good { return missing >= 20 ? "Guter Schlaf, etwas kurz" : "Sehr guter Schlaf" }
        let lead = level == .okay ? "Solide Nacht" : "Schwache Nacht"
        switch costliest(parts, missing: missing) {
        case "duration": return level == .okay ? "Solide Nacht, etwas kurz" : "Zu wenig Schlaf"
        case "deep": return "\(lead), wenig Tiefschlaf"
        case "rem": return "\(lead), wenig REM-Schlaf"
        case "dip": return "\(lead), Puls blieb hoch"
        case "efficiency": return "\(lead), lange wach"
        case "continuity": return "\(lead), oft wach"
        default: return lead
        }
    }

    /// Die Regelmäßigkeit zählt im Wert mit, steht aber für sich: `parts` und die Überschrift gehen auch an Assistent, Hinweise und Export.
    static func report(_ night: Night, day: DayContext, parts all: [ScorePart], need: SleepNeed, account: Double, tonight: TonightPlan) -> SleepReport {
        let score = all.score, parts = all.filter { $0.id != regularityID }, missing = need.total - night.asleep
        // Ohne Wachzeit ist nicht bekannt, wie ruhig die Nacht war. Hinter dem Wert stehen dann vor allem Dauer und Regelmäßigkeit.
        let isSure = night.awakeAfterOnset != nil
        return SleepReport(score: isSure ? score : nil, standing: isSure ? standing(score) : .unknown,
                           headline: isSure ? headline(score, parts: parts, missing: missing) : isTooShort(night.asleep, need: need.total) ? "Zu wenig Schlaf" : missing >= 20 ? "Kürzer als dein Bedarf" : "Dein Bedarf ist gedeckt",
                           estimate: isSure ? nil : Estimated(SleepEstimate(score: score, parts: parts), .wakeUnknown), parts: isSure ? parts : [], regularity: all.first { $0.id == regularityID },
                           asleepMinutes: night.asleep, inBedMinutes: night.inBed, needMinutes: need.total, goalMinutes: need.goal, accountMinutes: account, napMinutes: day.napMinutes,
                           efficiency: night.efficiency, latencyMinutes: night.latency, awakenings: night.awakenings, stageMinutes: night.stages,
                           bedtime: night.session.start, wakeTime: night.session.end, tonight: tonight)
    }
}

extension DayContext {
    var napMinutes: Double { record.naps.reduce(0) { $0 + $1.asleepMinutes } }
}
