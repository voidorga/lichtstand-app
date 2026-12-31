import Foundation

/// Die vier Texte, die sich über ein Foto legen lassen. „A“ steht zuerst da und ist vorgewählt.
public enum ShareOverlay: String, Sendable, CaseIterable, Identifiable {
    /// A leise unten, B eine große Zahl, C alle Übungen, D drei Zahlen.
    case quiet = "A", hero = "B", exercises = "C", figures = "D"
    public var id: String { rawValue }

    /// Was sich hier ein- und ausschalten lässt, in dieser Reihenfolge.
    public var fields: [ShareField] {
        self == .exercises ? [.title, .date, .exercises, .duration, .sets, .pulse, .energy] : [.title, .date, .duration, .sets, .volume, .pulse, .energy]
    }
    /// Puls und Kalorien sind nie vorgewählt.
    func isPreset(_ field: ShareField) -> Bool {
        switch field {
        case .title, .date, .exercises, .duration: true
        case .sets, .volume: self != .exercises
        case .pulse, .energy: false
        }
    }
}

/// Maße des fertigen Bilds. Gezeichnet wird in Punkten, dreifach vergrößert ergibt das 1080 × 1920 und 1080 × 1350 Pixel.
public enum ShareFormat: String, Sendable, CaseIterable, Identifiable {
    case story, post
    public static let pixelsPerPoint = 3.0
    public var id: String { rawValue }
    public var name: String { self == .story ? "Story 9:16" : "Beitrag 4:5" }
    public var width: Double { 360 }
    public var height: Double { self == .story ? 640 : 450 }
}

/// Ein Wert, den die Person auf dem Bild zeigt oder weglässt.
public enum ShareField: String, Sendable, CaseIterable, Identifiable {
    case title, date, exercises, duration, sets, volume, pulse, energy
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .title: "Titel"
        case .date: "Datum"
        case .exercises: "Übungen"
        case .duration: "Dauer"
        case .sets: "Sätze"
        case .volume: "Bewegt"
        case .pulse: "Puls"
        case .energy: "Kalorien"
        }
    }
}

/// Eine Übung mit ihrem besten Satz.
public struct ShareExercise: Sendable, Hashable {
    public let name: String, result: String
    public init(name: String, result: String) { self.name = name; self.result = result }
}

/// Was ein Training zum Teilen hergibt. Fehlendes bleibt `nil` und erscheint weder auf dem Bild noch in der Auswahl, nie als 0.
public struct ShareFacts: Sendable, Equatable {
    public let title: String, start: Date, minutes: Int?, sets: Int?, volumeKg: Int?, exercises: [ShareExercise], pulse: Int?, energyKcal: Int?
    /// Geschätzte Energie heißt auch auf dem Bild „ca.“.
    public let isEnergyMeasured: Bool

    public init(title: String, start: Date, minutes: Double?, sets: Int, volumeKg: Double, exercises: [ShareExercise] = [], pulse: Double? = nil, energyKcal: Double? = nil, isEnergyMeasured: Bool = false) {
        func shown(_ value: Double?) -> Int? { value.flatMap { $0.isFinite && $0 >= 0.5 && $0 < 10_000_000 ? Int($0.rounded()) : nil } }
        self.title = title.split(whereSeparator: \.isWhitespace).joined(separator: " "); self.start = start
        self.minutes = shown(minutes); self.sets = sets > 0 ? sets : nil; self.volumeKg = shown(volumeKg)
        self.exercises = exercises; self.pulse = shown(pulse); self.energyKcal = shown(energyKcal); self.isEnergyMeasured = isEnergyMeasured
    }

    /// „52 min · 14 Sätze“ über der Kamera.
    public var summary: String? {
        let known: [String] = [ShareField.duration, .sets].compactMap(phrase)
        return known.isEmpty ? nil : known.joined(separator: " · ")
    }

    public func has(_ field: ShareField) -> Bool {
        switch field {
        case .title: !title.isEmpty
        case .date: true
        case .exercises: !exercises.isEmpty
        case .duration: minutes != nil
        case .sets: sets != nil
        case .volume: volumeKg != nil
        case .pulse: pulse != nil
        case .energy: energyKcal != nil
        }
    }
}

/// Was die Person selbst umgestellt hat. Das gilt in jedem Overlay, alles andere folgt dessen Vorgabe.
public struct ShareChoice: Sendable, Equatable {
    private var own: [ShareField: Bool] = [:]
    public init() {}

    public func fields(in overlay: ShareOverlay, _ facts: ShareFacts) -> [ShareField] { overlay.fields.filter(facts.has) }
    public func shows(_ field: ShareField, in overlay: ShareOverlay) -> Bool { own[field] ?? overlay.isPreset(field) }
    public mutating func toggle(_ field: ShareField, in overlay: ShareOverlay) { own[field] = !shows(field, in: overlay) }
}

/// Alle Texte eines Overlays, fertig zum Zeichnen.
public struct ShareContent: Sendable, Equatable {
    /// `value` groß, `label` klein daneben: „Dauer, 52 min“ oder „52, Minuten“.
    public struct Figure: Sendable, Hashable { public let label: String, value: String }

    public let title: String?, date: String?, figures: [Figure], exercises: [ShareExercise]
    /// Die kleine Zeile aus mehreren Angaben, in C rechts neben dem Namen der App.
    public let line: String?

    public init(_ facts: ShareFacts, overlay: ShareOverlay, choice: ShareChoice = ShareChoice(), timeZone: TimeZone = .current) {
        let shown: [ShareField] = choice.fields(in: overlay, facts).filter { choice.shows($0, in: overlay) }
        let title: String? = shown.contains(.title) ? facts.title : nil
        let day: String? = shown.contains(.date) ? Self.day(facts.start, timeZone) : nil, weekday: String? = shown.contains(.date) ? Self.day(facts.start, timeZone, hasWeekday: true) : nil
        func line(_ parts: [String?]) -> String? { let known = parts.compactMap { $0 }; return known.isEmpty ? nil : known.joined(separator: " · ") }
        switch overlay {
        case .quiet:
            // „Bewegt“ steht im Entwurf vor den Sätzen.
            let order: [ShareField] = [.duration, .volume, .sets, .pulse, .energy]
            self.init(title: title, date: weekday, figures: order.filter(shown.contains).compactMap(facts.labelled), exercises: [], line: nil)
        case .hero:
            let order: [ShareField] = [.volume, .duration, .sets, .pulse, .energy], values = order.filter(shown.contains)
            let rest: [String?] = values.dropFirst().map(facts.phrase)
            self.init(title: title, date: nil, figures: values.prefix(1).compactMap(facts.big), exercises: [], line: line(rest + [day]))
        case .exercises:
            let values: [String?] = [ShareField.duration, .sets, .pulse, .energy].filter(shown.contains).map(facts.phrase)
            self.init(title: title, date: weekday, figures: [], exercises: shown.contains(.exercises) ? facts.exercises : [], line: line(values))
        case .figures:
            let order: [ShareField] = [.duration, .sets, .volume, .pulse, .energy]
            self.init(title: nil, date: nil, figures: order.filter(shown.contains).compactMap(facts.big), exercises: [], line: line([title, day]))
        }
    }

    private init(title: String?, date: String?, figures: [Figure], exercises: [ShareExercise], line: String?) {
        self.title = title; self.date = date; self.figures = figures; self.exercises = exercises; self.line = line
    }

    /// Zum Vorlesen, der Reihe nach.
    public var spoken: String {
        let numbers: [String] = figures.map { "\($0.value) \($0.label)" }, lifts: [String] = exercises.map { "\($0.name) \($0.result)" }
        return ([title, date].compactMap { $0 } + numbers + lifts + [line, "Lichtstand"].compactMap { $0 }).joined(separator: ", ")
    }

    private static func day(_ date: Date, _ timeZone: TimeZone, hasWeekday: Bool = false) -> String {
        let format = Date.FormatStyle(locale: Locale(identifier: "de_DE"), calendar: Calendar(identifier: .gregorian), timeZone: timeZone).day().month(.wide)
        return date.formatted(hasWeekday ? format.weekday(.wide) : format)
    }
}

private extension ShareFacts {
    static func number(_ value: Int) -> String { value.formatted(.number.grouping(.automatic).locale(Locale(identifier: "de_DE"))) }
    /// Wie überall im Bereich Fitness: „52 min“, „1 Std. 12 min“.
    static func length(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) Std." : "\(minutes / 60) Std. \(minutes % 60) min"
    }
    var about: String { isEnergyMeasured ? "" : "ca. " }

    /// Mit kleinem Namen darüber: „Dauer“, „52 min“.
    func labelled(_ field: ShareField) -> ShareContent.Figure? {
        let value: String? = switch field {
        case .duration: minutes.map(Self.length)
        case .volume: volumeKg.map { "\(Self.number($0)) kg" }
        case .sets: sets.map(Self.number)
        case .pulse: pulse.map { "Ø \($0)" }
        case .energy: energyKcal.map { "\(about)\(Self.number($0)) kcal" }
        case .title, .date, .exercises: nil
        }
        return value.map { ShareContent.Figure(label: field.name, value: $0) }
    }

    /// Die Zahl allein, darunter in Worten, was sie zählt.
    func big(_ field: ShareField) -> ShareContent.Figure? {
        func figure(_ value: Int?, _ one: String, _ many: String) -> ShareContent.Figure? { value.map { ShareContent.Figure(label: $0 == 1 ? one : many, value: Self.number($0)) } }
        return switch field {
        case .duration: figure(minutes, "Minute", "Minuten")
        case .volume: figure(volumeKg, "Kilogramm", "Kilogramm")
        case .sets: figure(sets, "Satz", "Sätze")
        case .pulse: figure(pulse, "Puls im Schnitt", "Puls im Schnitt")
        case .energy: energyKcal.map { ShareContent.Figure(label: "Kilokalorien", value: "\(about)\(Self.number($0))") }
        case .title, .date, .exercises: nil
        }
    }

    /// In einer Zeile mit anderen Angaben: „14 Sätze“.
    func phrase(_ field: ShareField) -> String? {
        switch field {
        case .duration, .volume, .energy: labelled(field)?.value
        case .sets: sets.map { $0 == 1 ? "1 Satz" : "\(Self.number($0)) Sätze" }
        case .pulse: pulse.map { "Ø \($0) Puls" }
        case .title, .date, .exercises: nil
        }
    }
}

// MARK: Beste Sätze

public extension StrengthSession {
    /// Je Übung der beste erledigte Arbeitssatz, in der Reihenfolge des Trainings: das höchste Gewicht, bei gleichem mehr Wiederholungen oder Sekunden.
    /// Sätze ohne Menge fehlen. Steht eine Übung zweimal im Training, steht sie hier einmal.
    var bestSets: [(exerciseID: String, set: StrengthSet)] {
        var best: [(exerciseID: String, set: StrengthSet)] = []
        for block in blocks {
            for set in block.sets where set.done && set.kind.countsAsWork && (set.seconds ?? set.reps) > 0 {
                guard let place = best.firstIndex(where: { $0.exerciseID == block.exerciseID }) else { best.append((exerciseID: block.exerciseID, set: set)); continue }
                let old = best[place].set, amount = set.seconds ?? set.reps, oldAmount = old.seconds ?? old.reps
                if set.weightKg > old.weightKg || (set.weightKg == old.weightKg && set.isTimed == old.isTimed && amount > oldAmount) { best[place].set = set }
            }
        }
        return best
    }
    /// Erledigte Arbeitssätze.
    var shareableSets: Int { workingSets }
}

// MARK: Platz

/// Wie viel auf ein Bild passt. Gerechnet statt ausprobiert, damit Vorschau und fertiges Bild nie verschieden umbrechen.
public enum ShareFit {
    /// Höhe einer Übung in C samt Abstand davor, und der Zeile „+ 2 weitere“.
    public static let exerciseHeight = 67.0, moreHeight = 38.0
    /// Höhe einer Zahl in D samt Abstand danach, und der Zeile darunter.
    public static let figureHeight = 111.0, lineHeight = 32.0

    /// So viele Übungen stehen auf dem Bild und um so viel kleiner. Bis auf 70 Prozent schrumpfen sie, erst dann fallen die letzten weg.
    public static func exercises(_ count: Int, height: Double) -> (shown: Int, scale: Double) {
        guard count > 0, height > 0 else { return (0, 1) }
        let whole = height / (Double(count) * exerciseHeight), smallest = 0.7
        if whole >= smallest { return (count, min(1, whole)) }
        return (min(count - 1, max(0, Int((height / smallest - moreHeight) / exerciseHeight))), smallest)
    }

    /// Verkleinerung der Zahlen in D.
    public static func figures(_ count: Int, hasLine: Bool, height: Double) -> Double {
        guard count > 0, height > 0 else { return 1 }
        return min(1, max(0, height - (hasLine ? lineHeight : 0)) / (Double(count) * figureHeight))
    }

    /// Linker Rand jeder Spalte für Werte dieser Breiten: drei nebeneinander, mit gleichem Abstand über die ganze Breite. Passt das nicht, sind es weniger.
    /// Bleiben es ein oder zwei Werte, stehen sie links beieinander.
    public static func columns(_ widths: [Double], width: Double, gap: Double) -> [Double] {
        var count = min(3, widths.count)
        while count > 0 {
            let columns: [Double] = (0..<count).map { column in stride(from: column, to: widths.count, by: count).map { widths[$0] }.max() ?? 0 }
            let used: Double = columns.reduce(0, +), gaps = Double(count - 1)
            if count == 1 || used + gaps * gap <= width {
                let space: Double = count == 1 ? 0 : count == 3 ? (width - used) / gaps : min((width - used) / gaps, 44)
                var left = 0.0
                return columns.map { column in defer { left += column + space }; return left }
            }
            count -= 1
        }
        return []
    }
}

// MARK: Sätze dazu

public enum ShareText {
    /// Wie das Bild die App verlassen hat.
    public enum Way: Sendable, CaseIterable { case shared, saved, copied }
    /// Das Bild ist draußen, nur die Kopie am Training fehlt.
    public static func missingCopy(after way: Way) -> String {
        let done = switch way { case .shared: "Das Bild ist geteilt."; case .saved: "Das Bild liegt in deinen Fotos."; case .copied: "Das Bild ist kopiert." }
        return "\(done) Nur die Kopie am Training fehlt. Prüfe, ob auf deinem iPhone noch Platz ist."
    }

    /// Was mit einem Training verschwindet. Fotos und geteilte Bilder nennt der Satz nur, wenn es welche gibt.
    public static func removal(photos: Int, shared: Int) -> String {
        let words = ["zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn"]
        func named(_ count: Int, _ one: String, _ many: String) -> String? {
            count <= 0 ? nil : count == 1 ? one : "die \(words.indices.contains(count - 2) ? words[count - 2] : "\(count)") \(many)"
        }
        let parts: [String] = ["Sätze", "Werte", named(photos, "das Foto", "Fotos"), named(shared, "das geteilte Bild", "geteilten Bilder")].compactMap { $0 }
        return "\(parts.dropLast().joined(separator: ", ")) und \(parts[parts.count - 1]) verschwinden. Das lässt sich nicht zurücknehmen."
    }
}
