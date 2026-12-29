import Foundation

// Macht aus dem erkannten Text eines Befunds oder Körperscans Werte. Ohne Vision und ohne Sprachmodell, damit es unter Linux getestet wird.
// Nichts hiervon ist `Codable`: Der Text aus einem Dokument wird nirgends gespeichert.

/// Ein Stück erkannter Text mit seiner Lage. Längen zählen in Seitenbreiten, `y` von oben nach unten.
public struct ReportPiece: Sendable, Equatable {
    public let text: String
    /// Mitte der linken und der rechten Kante.
    public let left: Double, leftY: Double, right: Double, rightY: Double
    public let height: Double
    /// Die Texterkennung selbst war sich nicht sicher.
    public let isFaint: Bool

    public init(_ text: String, left: Double, leftY: Double, right: Double, rightY: Double, height: Double, isFaint: Bool = false) {
        self.text = text; self.left = left; self.leftY = leftY; self.right = right; self.rightY = rightY; self.height = height; self.isFaint = isFaint
    }
}

/// Eine Seite: erkannte Tabellen Zelle für Zelle, dazu alle Textzeilen mit ihrer Lage.
public struct ReportPage: Sendable {
    public var tables: [[[String]]], pieces: [ReportPiece]
    public init(tables: [[[String]]] = [], pieces: [ReportPiece] = []) { self.tables = tables; self.pieces = pieces }
}

/// Warum ein Wert nicht von selbst ausgewählt ist.
public enum ReportDoubt: Hashable, Sendable {
    /// Vielleicht ist das Komma falsch gelesen. Mit der Zahl, die passen würde.
    case comma(String)
    /// „1,050“ und „1.050“: Komma oder Tausender? Mit der wahrscheinlicheren Lesart.
    case grouping(String)
    /// Schlecht zu lesen oder unvollständig.
    case unclear
    /// In der Zeile stehen mehrere Zahlen, die der Wert sein könnten.
    case severalNumbers
    /// Derselbe Wert steht noch einmal anders im Dokument.
    case severalRows
    case noUnit
    /// Der Name ist nur ähnlich oder von Apples Modell zugeordnet.
    case name
    /// Der Name passt zu mehreren Werten.
    case meaning
    /// Auf der Seite stehen auch Werte aus dem Urin, und es ist nicht klar, wozu dieser gehört.
    case sample
}

/// Ein gefundener Wert samt der Zeile, in der er steht.
public struct ReportFinding: Sendable, Identifiable, Equatable {
    public let id: Int
    public let target: ReportTarget
    /// Wozu der Name sonst noch passt, `target` eingeschlossen.
    public let choices: [ReportTarget]
    /// Der wievielte Wert dieser Art im Dokument es ist, ab 0.
    public let number: Int
    /// Wie fürs Eingabefeld geschrieben. `lower` nur beim Blutdruck.
    public let text: String, lower: String
    /// Vereinheitlichte Schreibweise, `nil` ohne Einheit.
    let unit: String?
    public let low: String, high: String
    /// Die gedruckte Zeile zum Vergleichen.
    public let source: String, page: Int
    public let doubts: [ReportDoubt]

    /// „30 bis 400“, wie gedruckt.
    public var range: String? {
        switch (low.isEmpty, high.isEmpty) {
        case (false, false): "\(low) bis \(high)"
        case (true, false): "bis \(high)"
        case (false, true): "ab \(low)"
        case (true, true): nil
        }
    }
}

/// Eine Zeile mit Zahl und Einheit, deren Namen die festen Regeln nicht kennen.
public struct ReportUnknown: Sendable, Identifiable, Equatable {
    public let id: Int
    public let name: String, source: String, page: Int
    /// `false` bei Urin und anderen Proben und wenn nur die Einheit nicht passt.
    public let mayAssign: Bool
    let row: ReportRow.Reading
}

/// Tag der Entnahme oder Messung, wie er im Dokument steht. Eingang und Ausdruck sind nur Vorschläge.
public struct ReportDate: Sendable, Equatable {
    public let day: DayKey, minutes: Int?
}

/// Ein Datum aus dem Dokument, das die Person selbst antippen muss.
public struct ReportSuggestion: Sendable, Hashable {
    public enum Source: Int, Sendable { case drawn, received, printed }
    /// `source` ist `nil`, wenn nichts davorsteht.
    public let day: DayKey, source: Source?
    public init(day: DayKey, source: Source?) { self.day = day; self.source = source }
}

public struct ReportReading: Sendable, Equatable {
    public internal(set) var findings: [ReportFinding] = [], unknown: [ReportUnknown] = []
    /// `nil`, wenn keine Entnahme oder Messung eindeutig dasteht. Dann nennt `suggestions`, was sonst im Dokument steht.
    public internal(set) var date: ReportDate?, suggestions: [ReportSuggestion] = []
}

public struct ReportReader: Sendable {
    private let own: [LabMarker], today: DayKey
    private let names: [String: [ReportTarget]], units: Set<String>

    /// `own`: selbst angelegte Laborwerte, sie werden am Namen erkannt.
    public init(own: [LabMarker] = [], today: DayKey) {
        self.own = own; self.today = today
        names = ReportNames.table(own: own); units = ReportNames.unitForms(own: own)
    }

    public func read(_ pages: [ReportPage]) -> ReportReading {
        var found: [Found] = [], rows: [ReportRow] = [], sample = Sample.blood
        for (index, page) in pages.enumerated() {
            let tables = page.tables.map(ReportRow.table), lines = ReportRow.lines(page.pieces)
            rows += lines.isEmpty ? tables.flatMap { $0 } : lines
            let around = Surroundings(lines, samples: samples(lines, from: sample), faint: page.pieces.filter(\.isFaint).map(\.text))
            var here: [Found] = []
            for table in tables {
                // Überschrift und Unsicherheit stehen nur in den Zeilen, die Tabelle beginnt oft erst darunter.
                let places = table.map { row in around.place(of: row) ?? (sample: sample, isFaint: false) }
                let own = ownSamples(table, from: nil)
                here += scan(zip(table, places).map { row, place in place.isFaint ? row.faded : row }, samples: zip(own, places).map { $0 ?? $1.sample }, page: index)
                if lines.isEmpty, let last = own.last ?? nil { sample = last == .blood ? .blood : .unsure }
            }
            // Was die Tabelle schon hergab, zählt nicht noch einmal. Die Zeilen füllen nur auf, was ihr fehlt.
            let known = Set(here.map(\.key)), sources = Set(here.map(\.source))
            found += here + scan(lines, samples: around.samples, page: index).filter { !known.contains($0.key) && !sources.contains($0.source) }
            // Auf der nächsten Seite kann der Urin weitergehen.
            if let last = around.samples.last { sample = last == .blood ? .blood : .unsure }
        }
        var reading = sorted(found)
        (reading.date, reading.suggestions) = ReportDates.find(rows, today: today)
        return reading
    }

    /// Übernimmt, was Apples Modell zugeordnet hat. Passt die gedruckte Einheit nicht zum Wert, gilt die Zuordnung nicht. Ausgewählt ist davon nie etwas.
    public func assign(_ targets: [Int: ReportTarget], in reading: ReportReading) -> ReportReading {
        var next = reading
        next.unknown = []
        for row in reading.unknown {
            guard row.mayAssign, let target = targets[row.id], let unit = row.row.unit, ReportNames.unit(unit, for: target, own: own) != nil else { next.unknown.append(row); continue }
            let number = (next.findings.filter { $0.choices.contains(target) }.map(\.number).max() ?? -1) + 1
            next.findings.append(finding(row.row, id: 10_000 + row.id, targets: [target], number: number, source: row.source, page: row.page, doubts: [.name] + (number > 0 ? [.severalRows] : [])))
        }
        return next
    }

    // MARK: Zeilen

    private struct Found {
        let targets: [ReportTarget], name: String, isExact: Bool, mayAssign: Bool, row: ReportRow.Reading, source: String, page: Int
        var key: String { targets.isEmpty ? ReportNames.words(name).joined() : targets.map(\.key).joined(separator: "+") }
    }

    private func scan(_ rows: [ReportRow], samples: [Sample], page: Int) -> [Found] {
        var found: [Found] = [], columns: ReportRow.Columns?
        for (row, sample) in zip(rows, samples) {
            if let new = row.columns { columns = new; continue }
            for part in split(row) { if let item = read(part, columns: columns, sample: sample, page: page) { found.append(item) } }
        }
        return found
    }

    // MARK: Blut oder Urin

    /// Woraus gemessen wurde. `unsure`: Die Seite nennt Urin, aber nicht eindeutig für diese Zeile.
    private enum Sample { case blood, urine, unsure }

    /// Eine Überschrift gilt, bis die nächste etwas anderes sagt.
    private func samples(_ rows: [ReportRow], from start: Sample) -> [Sample] { ownSamples(rows, from: start).map { $0 ?? start } }
    private func ownSamples(_ rows: [ReportRow], from start: Sample?) -> [Sample?] {
        var current = start
        return rows.map { row in
            if let new = heading(row), !(new == .unsure && current == .urine) { current = new }
            return current
        }
    }

    /// Auch „Urin-Status 11.03.2026“. Steht sonst noch eine Zahl da, ist nur sicher, dass Urin vorkommt.
    private func heading(_ row: ReportRow) -> Sample? {
        let text = ReportDates.without(row.text), words = ReportNames.words(text)
        guard !words.isEmpty, words.count <= 5 else { return nil }
        let hasNumber = text.contains(where: \.isNumber)
        if ReportNames.isUrine(words, isName: false) {
            if ReportNames.namesBlood(words) { return nil }
            if !hasNumber { return .urine }
            return row.tokens.contains { units.contains(ReportNames.unitForm($0.text)) } ? nil : .unsure
        }
        return !hasNumber && ReportNames.isBloodHeading(words) ? .blood : nil
    }

    /// Die Zeilen einer Seite, um eine Reihe aus einer erkannten Tabelle darin wiederzufinden.
    private struct Surroundings {
        let lines: [ReportRow], samples: [Sample], keys: [String], faint: Set<String>

        init(_ lines: [ReportRow], samples: [Sample], faint: [String]) {
            self.lines = lines; self.samples = samples; keys = lines.map { Self.key($0.text) }; self.faint = Set(faint.map(Self.key))
        }

        private static func key(_ text: String) -> String { ReportNames.words(text).joined() }

        /// `nil` ohne Zeilen.
        func place(of row: ReportRow) -> (sample: Sample, isFaint: Bool)? {
            guard !lines.isEmpty, let first = row.cells.first else { return nil }
            let whole = Self.key(row.text), name = Self.key(first.text), number = row.cells.dropFirst().map { Self.key($0.text) }.first { $0.contains(where: \.isNumber) } ?? ""
            var hits = keys.indices.filter { keys[$0] == whole }
            if hits.isEmpty, name.count > 1 { hits = keys.indices.filter { keys[$0].contains(name) && (number.isEmpty || keys[$0].contains(number)) } }
            let all = Set(hits.isEmpty ? samples : hits.map { samples[$0] })
            // Welches Stück unsicher war, zeigt ohne passende Zeile nur der Text selbst. Einheiten stehen zu oft da.
            let isFaint = hits.isEmpty ? row.cells.enumerated().contains { index, cell in (index == 0 || cell.text.contains(where: \.isNumber)) && !row.isMisreadUnit(index) && faint.contains(Self.key(cell.text)) } : hits.contains { lines[$0].isFaint }
            return (sample: all.count == 1 ? all.first ?? .unsure : .unsure, isFaint: isFaint)
        }
    }

    /// Zwei Spalten nebeneinander: Ein weiterer bekannter Name nach einer Zahl beginnt etwas Neues.
    private func split(_ row: ReportRow) -> [ReportRow] {
        var parts: [[ReportRow.Cell]] = [], hasNumber = false
        for cell in row.cells {
            let words = cell.text.split(whereSeparator: \.isWhitespace).map(String.init)
            if hasNumber, let name = leading(words), name.length > 2, !name.targets.isEmpty { parts.append([cell]); hasNumber = false }
            else if parts.isEmpty { parts.append([cell]) }
            else { parts[parts.count - 1].append(cell) }
            if ReportRow.number(cell.text) != nil || words.dropFirst().contains(where: { ReportRow.number($0) != nil }) { hasNumber = true }
        }
        return parts.map(ReportRow.init)
    }

    /// Der längste bekannte Name am Anfang.
    private func leading(_ words: [String]) -> (count: Int, length: Int, targets: [ReportTarget])? {
        for count in stride(from: min(words.count, 9), to: 0, by: -1) {
            // „%“ hinter dem Namen ist die Einheit.
            guard !ReportNames.words(words[count - 1]).isEmpty else { continue }
            let parts = words[..<count].flatMap(ReportNames.words)
            if let targets = targets(parts) { return (count, parts.joined().count, targets) }
        }
        return nil
    }

    private func targets(_ words: [String]) -> [ReportTarget]? {
        guard !words.isEmpty else { return nil }
        if let hit = names[words.joined()] { return hit }
        let kept = words.filter { !ReportNames.filler.contains($0) }
        guard !kept.isEmpty else { return nil }
        if kept.count < words.count, let hit = names[kept.joined()] { return hit }
        // „GPT (ALAT)“: Beide Hälften meinen denselben Wert.
        for cut in 1..<max(kept.count, 1) {
            guard let one = names[kept[..<cut].joined()], let two = names[kept[cut...].joined()] else { continue }
            let both = one.filter { two.contains($0) }
            if !both.isEmpty { return both }
        }
        return nil
    }

    /// Ein falsch gelesener Buchstabe. Nur bei langen Namen und nur, wenn genau ein Wert so ähnlich heißt.
    private func similar(_ name: String) -> [ReportTarget] {
        guard name.count >= 6, !ReportNames.isOther(name) else { return [] }
        let letters = Array(name), figures = name.filter(\.isNumber)
        let near = names.filter { key, _ in
            // „Vitamin B6“ ist nicht falsch gelesenes „Vitamin B9“, und „Vitamin K“ nicht „Vitamin D“.
            guard key.count >= 6, abs(key.count - letters.count) <= 1, key.filter(\.isNumber) == figures else { return false }
            if let word = key.range(of: "vitamin"), !name.hasSuffix(key[word.upperBound...]) { return false }
            return Self.isOneAway(Array(key), letters)
        }
        let all = Set(near.values.flatMap { $0 })
        return all.count == 1 ? Array(all) : []
    }

    static func isOneAway(_ one: [Character], _ two: [Character]) -> Bool {
        let (short, long) = one.count <= two.count ? (one, two) : (two, one)
        guard long.count - short.count <= 1 else { return false }
        var start = 0
        while start < short.count, short[start] == long[start] { start += 1 }
        let rest = short.count == long.count ? short.dropFirst(start + 1) : short.dropFirst(start)
        return Array(rest) == Array(long.dropFirst(start + 1))
    }

    private func read(_ row: ReportRow, columns: ReportRow.Columns?, sample: Sample, page: Int) -> Found? {
        var tokens = Self.withoutTemperature(row.tokens)
        // „1.“, „*“ oder ein Kästchen vor dem Namen.
        while let first = tokens.first, !first.text.contains(where: \.isLetter) { tokens.removeFirst() }
        guard let first = tokens.first else { return nil }
        // Eine Zahl in der nächsten Spalte ist der Wert: „Apolipoprotein B | 100“.
        let end = tokens.firstIndex { $0.cell != first.cell && ReportRow.number($0.text) != nil } ?? tokens.count
        var known = leading(tokens[..<end].map(\.text))
        func rest(after count: Int) -> [ReportRow.Item] { ReportRow.items(Array(tokens.dropFirst(count)), units: units, allowsLitre: known?.targets.contains(.body(.bodyWater)) == true) }
        var items = rest(after: known?.count ?? 0)
        // „Apolipoprotein B 100 mg/dl“ in einem Stück: Ohne die 100 bliebe kein Wert.
        if let count = known?.count, count > 1, ReportRow.number(tokens[count - 1].text) != nil, !items.contains(where: { $0.number != nil }), let shorter = leading(tokens[..<(count - 1)].map(\.text)) {
            known = shorter; items = rest(after: shorter.count)
        }
        let isPressure = known?.targets == [.body(.bloodPressure)]
        // Bis zur ersten Zahl oder Einheit gehört jedes Wort zum Namen.
        let start = items.firstIndex { item in switch item.kind { case .number, .range, .pair, .unit: true; default: false } } ?? items.count
        func words(in part: ArraySlice<ReportRow.Item>) -> [String] { part.compactMap { item -> String? in if case .word(let word) = item.kind { return word } else { return nil } } }
        let extra = words(in: items[..<start])
        let added = extra.flatMap(ReportNames.words), nameCell = first.cell
        let name = (tokens.prefix(known?.count ?? 0).map(\.text) + extra).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " :;,.-–"))
        guard var value = ReportRow.reading(items, columns: columns, nameCell: nameCell, isPressure: isPressure, cells: row.cells, isSame: { isSame($0, $1, $2, $3, known?.targets ?? []) }) else { return nil }
        if row.isFaint, !value.doubts.contains(.unclear) { value.doubts.append(.unclear) }
        if sample == .unsure { value.doubts.append(.sample) }
        // Hinter dem Wert ist ein einzelnes „u“ kein Urin.
        let behind: [String] = words(in: items[start...]).flatMap(ReportNames.words).filter { $0.count > 2 }
        let source = row.text, urine: Bool = sample == .urine || ReportNames.isUrine(ReportNames.words(name) + behind, isName: true)
        let hasRange = !(value.low + value.high).isEmpty
        var hits: [ReportTarget] = [], isExact = true
        if !urine {
            if let known, added.allSatisfy({ ReportNames.filler.contains($0) }) {
                // Ein kurzes Kürzel ohne Einheit ist eher ein Wort aus der Anschrift. Stehen Zahl und Bereich daneben, war nur die Einheit nicht zu lesen: „TSH | 1,84 | ? | 0,40 - 4,00“.
                let isMeasured = hasRange && items.contains { $0.number != nil && $0.cell != nameCell }
                if known.length <= 3, value.unit == nil, !isMeasured, !isPressure, known.targets != [.body(.bmi)] { return nil }
                hits = known.targets
            } else { hits = similar(ReportNames.words(name).joined()); isExact = false }
        }
        let isKnown = !hits.isEmpty
        if let unit = value.unit { hits = hits.filter { ReportNames.unit(unit, for: $0, own: own) != nil } }
        if !hits.isEmpty { return Found(targets: hits, name: name, isExact: isExact, mayAssign: false, row: value, source: source, page: page) }
        // Ohne bekannte Einheit ist es keine Messung, sondern Anschrift, Telefon oder Befundnummer. Steht die Zahl unter „Ergebnis“ und ein Bereich dabei,
        // ließ sich die Einheit nur nicht lesen: Dann fehlt die Zeile nicht still, sondern steht bei „Nicht übernommen“.
        let isResult = hasRange && items.contains { $0.number != nil && $0.cell != nameCell && columns?.kind(at: row.cells[$0.cell].x) == .result }
        guard value.unit != nil || isResult, name.filter(\.isLetter).count >= 3 else { return nil }
        // Absolute Lymphozyten statt des Anteils: Der Name ist klar, die Einheit passt nicht. Da hilft auch kein Modell.
        return Found(targets: [], name: name, isExact: false, mayAssign: value.unit != nil && !urine && !isKnown && !ReportNames.isOther(ReportNames.words(name).joined()), row: value, source: source, page: page)
    }

    /// „GOT 37 °C“: die Temperatur beim Messen, kein Wert.
    private static func withoutTemperature(_ tokens: [ReportRow.Token]) -> [ReportRow.Token] {
        var kept: [ReportRow.Token] = []
        for token in tokens {
            let text = token.text.lowercased().filter { !"()[],;".contains($0) }
            if text == "37°c" || text == "37°" { continue }
            if text == "°c", let last = kept.last, last.text.filter(\.isNumber) == "37" { kept.removeLast(); continue }
            kept.append(token)
        }
        return kept
    }

    /// Zwei Zahlen mit verschiedenen Einheiten, die umgerechnet dasselbe sind, auf die gedruckten Stellen genau.
    private func isSame(_ one: ReportRow.Item, _ oneUnit: ReportRow.Item, _ two: ReportRow.Item, _ twoUnit: ReportRow.Item, _ targets: [ReportTarget]) -> Bool {
        guard let one = one.number, let first = oneUnit.unit, let two = two.number, let second = twoUnit.unit else { return false }
        return targets.contains { isSame(one, first, two, second, $0) }
    }
    private func isSame(_ one: String, _ oneUnit: String, _ two: String, _ twoUnit: String, _ target: ReportTarget) -> Bool {
        guard oneUnit != twoUnit, case .lab(let id) = target, let marker = ReportNames.marker(id, own: own),
              let first = ReportNames.unit(oneUnit, for: target, own: own).flatMap(marker.unit), let second = ReportNames.unit(twoUnit, for: target, own: own).flatMap(marker.unit),
              case .success(let a) = LabNumber.parse(one), case .success(let b) = LabNumber.parse(two), a.bound == .exact, b.bound == .exact else { return false }
        let slack: Double = 0.5 * (first.scale * pow(10, -Double(a.digits)) + second.scale * pow(10, -Double(b.digits)))
        return abs(first.toBase(a.value) - second.toBase(b.value)) <= slack * 1.001
    }

    // MARK: Ergebnis

    private func sorted(_ found: [Found]) -> ReportReading {
        var reading = ReportReading(), names: Set<String> = []
        var kept: [Found] = []
        for item in found {
            guard let target = item.targets.first else {
                if names.insert(item.key + item.row.text).inserted { reading.unknown.append(ReportUnknown(id: reading.unknown.count, name: item.name, source: item.source, page: item.page, mayAssign: item.mayAssign, row: item.row)) }
                continue
            }
            // Auf der zweiten Seite noch einmal derselbe Wert, oder derselbe in einer anderen Einheit. Der klare Name gewinnt.
            if let twin = kept.firstIndex(where: { $0.targets.first == target && isRepeat($0.row, item.row, target) }) {
                if item.isExact, !kept[twin].isExact { kept[twin] = item }
                continue
            }
            kept.append(item)
        }
        let hasLab = kept.filter { if case .lab = $0.targets[0] { true } else { false } }.count >= 2
        var counts: [ReportTarget: Int] = [:]
        for (index, item) in kept.enumerated() {
            let target = item.targets[0]
            var doubts = item.row.doubts, targets = item.targets
            if !item.isExact { doubts.append(.name) }
            // Zwischen anderen Laborwerten ist „Blutzucker“ eher der aus der Blutabnahme.
            if hasLab, targets == [.body(.bloodGlucose)] { targets += [.lab("glucose"), .lab("glucose-random")] }
            if targets.count > 1 { doubts.append(.meaning) }
            // Blutdruck und Blutzucker stehen oft mehrmals da, das sind einzelne Messungen. Ein nur ähnlicher Name macht den richtigen nicht unsicher.
            let same = kept.filter { $0.targets[0] == target && ($0.isExact || !item.isExact) }
            if same.count > 1, !target.isMomentary { doubts.append(.severalRows) }
            // Die Zählung gilt für jede Bedeutung, sonst bekämen „Blutzucker“ und „Glukose“ dieselbe Kennung.
            let number = targets.map { counts[$0, default: 0] }.max() ?? 0
            for choice in targets { counts[choice] = number + 1 }
            reading.findings.append(finding(item.row, id: index, targets: targets, number: number, source: item.source, page: item.page, doubts: doubts))
        }
        return reading
    }

    private func isRepeat(_ one: ReportRow.Reading, _ two: ReportRow.Reading, _ target: ReportTarget) -> Bool {
        if one.text == two.text, one.lower == two.lower, one.unit == two.unit { return true }
        guard let first = one.unit, let second = two.unit else { return false }
        return isSame(one.text, first, two.text, second, target)
    }

    private func finding(_ row: ReportRow.Reading, id: Int, targets: [ReportTarget], number: Int, source: String, page: Int, doubts: [ReportDoubt]) -> ReportFinding {
        var doubts = doubts
        let target = targets[0]
        let needsUnit: Bool = switch target { case .body(.bmi), .body(.visceralFat), .body(.bloodPressure): false; default: true }
        if row.unit == nil, needsUnit { doubts.append(.noUnit) }
        let limits = limits(target, unit: row.unit)
        if let better = ReportComma.grouping(row, limits: limits) { doubts.append(.grouping(better)) }
        else if ReportComma.isLost(row.text) {
            if let better = ReportComma.restored(row.text, limits: limits) { doubts.append(.comma(better)) } else if !doubts.contains(.unclear) { doubts.append(.unclear) }
        } else if let better = ReportComma.check(row, limits: limits, usual: usual(target, unit: row.unit)) { doubts.append(.comma(better)) }
        return ReportFinding(id: id, target: target, choices: targets, number: number, text: row.text, lower: row.lower, unit: row.unit, low: row.low, high: row.high, source: source, page: page, doubts: doubts)
    }

    /// Übliche Größenordnung in der gedruckten Einheit. Viele Werte haben keine.
    private func usual(_ target: ReportTarget, unit form: String?) -> Double? {
        guard case .lab(let id) = target, let marker = ReportNames.marker(id, own: own), let anchor = marker.anchor ?? ReportNames.usual[id] else { return nil }
        return (form.flatMap { ReportNames.unit($0, for: target, own: own) }.flatMap(marker.unit) ?? marker.units.first)?.fromBase(anchor)
    }

    /// Was überhaupt möglich ist, in der gedruckten Einheit.
    private func limits(_ target: ReportTarget, unit form: String?) -> ClosedRange<Double> {
        let name = form.flatMap { ReportNames.unit($0, for: target, own: own) }
        switch target {
        case .body(let kind): return kind.limits(in: name ?? kind.units[0])
        case .lab(let id):
            guard let marker = ReportNames.marker(id, own: own), let unit = name.flatMap(marker.unit) ?? marker.units.first else { return 0...1_000_000_000 }
            return unit.fromBase(marker.low)...unit.fromBase(marker.high)
        }
    }
}

public extension ReportTarget {
    /// Wird mehrmals am Tag gemessen.
    var isMomentary: Bool { if case .body(let kind) = self { kind.isMomentary } else { false } }
}

// MARK: Komma

/// Ein übersehenes Komma ergibt eine Zahl, die genauso im Text steht. Auffällig wird sie nur am Bereich und an dem, was möglich ist.
/// Lieber einmal zu oft nachsehen lassen als ein zehnfach falscher Wert: Es wird nur gefragt, nie geändert.
enum ReportComma {
    /// „03“ und „<09“: Vor einer weiteren Ziffer steht nie eine Null ohne Komma.
    static func isLost(_ text: String) -> Bool {
        let figures = text.drop { "<≤>≥".contains($0) }
        return figures.count > 1 && figures.first == "0" && figures.allSatisfy(\.isNumber)
    }

    /// „03“ als „0,3“, wenn das möglich ist.
    static func restored(_ text: String, limits: ClosedRange<Double>) -> String? {
        let sign = text.prefix { "<≤>≥".contains($0) }, better = "0," + text.dropFirst(sign.count + 1)
        guard case .success(let number) = LabNumber.parse(better), limits.contains(number.value) else { return nil }
        return sign + better
    }

    // MARK: Tausender

    /// Ein Komma oder Punkt, genau drei Ziffern dahinter und keine Null davor: „1,050“, „245.000“.
    private static func isGrouped(_ text: String) -> Bool { text.wholeMatch(of: #/[<≤>≥]?[1-9]\d{0,2}[.,]\d{3}/#) != nil }

    /// Ohne das Zeichen für Tausender, alles andere bleibt.
    static func joined(_ text: String) -> String { isGrouped(text) ? text.filter { $0 != "," && $0 != "." } : text }

    /// Die wahrscheinlichere Lesart, wenn Komma und Tausender beide möglich sind. `nil`: Es ist klar.
    static func grouping(_ row: ReportRow.Reading, limits: ClosedRange<Double>) -> String? {
        guard row.lower.isEmpty, isGrouped(row.text) else { return nil }
        let whole = joined(row.text), broken = row.text.replacingOccurrences(of: ".", with: ",")
        // Nachkommastellen im Bereich zeigen, dass auch der Wert welche hat. „150,000“ zeigt es nicht.
        let isDecimal = [row.low, row.high].contains { $0.contains { ",.".contains($0) } && !isGrouped($0) }
        guard case .success(let number) = LabNumber.parse(whole) else { return nil }
        if isDecimal || !limits.contains(number.value) { return broken == row.text ? nil : broken }
        return whole
    }

    // MARK: Verlorenes Komma

    /// Die Zahl, die besser passt, sonst `nil`. `usual`: übliche Größenordnung.
    static func check(_ row: ReportRow.Reading, limits: ClosedRange<Double>, usual: Double? = nil) -> String? {
        guard row.lower.isEmpty, case .success(let number) = LabNumber.parse(row.text), number.bound == .exact, number.value > 0 else { return nil }
        let value = number.value, range = Printed(low: limit(row.low), high: limit(row.high))
        let figures = row.text.filter(\.isNumber).count
        func written(_ factor: Double, _ digits: Int) -> String? {
            limits.contains(value * factor) ? LabText.input(value * factor, digits: min(max(digits, 0), 4)) : nil
        }
        let tenth = value / 10, hundredth = value / 100, asTenth = figures > 1 ? written(0.1, number.digits + 1) : nil, asHundredth = figures > 2 ? written(0.01, number.digits + 2) : nil
        // Das Hundertstel nur, wenn es besser passt als das Zehntel: 1284 bei „< 116“ sind 128,4 und nicht 12,84.
        func best(_ fits: (Double) -> Bool) -> String? {
            if let asTenth, fits(tenth) { return asTenth }
            if let asHundredth, fits(hundredth), range.digits == number.digits + 2 || !range.isNear(tenth) { return asHundredth }
            return asTenth != nil && range.isNear(tenth) ? asTenth : fits(hundredth) ? asHundredth : nil
        }
        // Ohne Bereich entscheidet, was näher am Üblichen liegt: „fT4 124“ ist 1,24 und nicht 12,4.
        func nearest(_ usual: Double) -> String? {
            guard let asTenth, let asHundredth else { return asTenth ?? asHundredth }
            return abs(log(hundredth / usual)) < abs(log(tenth / usual)) ? asHundredth : asTenth
        }
        let isOpen = range.low == nil && range.high == nil
        if !limits.contains(value) {
            if isOpen, let usual, value > usual, let better = nearest(usual) { return better }
            if let better = best(range.isNear) { return better }
            return number.digits > 0 && range.isNear(value * 10) ? written(10, number.digits - 1) : nil
        }
        // Steht der Bereich mit Komma da und der Wert ohne, fehlt es ihm vielleicht.
        let isOdd = range.digits > 0 && number.digits == 0
        if range.isAbove(value) {
            // Das Labor selbst nennt ihn zu hoch. Dann stimmt er, außer er wäre auch mit Komma zu hoch.
            if row.isHigh { return isOdd && range.isAbove(tenth) && range.isNear(tenth) ? asTenth : nil }
            // Nur eine obere Grenze: „LDL 128“ bei „< 116“ ist erhöht, 12,8 gäbe es kaum.
            if number.digits == 0, range.low == nil, let usual, tenth < usual / 6 { return nil }
            if number.digits == 0 { return range.contains(tenth) || range.isFarAbove(value) ? best(range.contains) : nil }
            return range.isFarAbove(value) ? best(range.contains) : nil
        }
        if range.isFarBelow(value), !row.isLow, number.digits > 0, range.contains(value * 10) { return written(10, number.digits - 1) }
        // Ohne obere Grenze hilft nur, was üblich ist.
        let isUnusual = usual.map { value * value > $0 * $0 * 10 }
        if range.high == nil, number.digits == 0, let usual, isUnusual == true, range.isNear(tenth) { return isOpen ? nearest(usual) : asTenth }
        guard isOdd else { return nil }
        if range.low == nil, isUnusual == false { return nil }
        return range.low.map { tenth >= $0 / 3 } ?? true ? asTenth : nil
    }

    private static func limit(_ text: String) -> LabNumber? { if case .success(let number) = LabNumber.parse(text) { number } else { nil } }

    /// Der gedruckte Bereich. Ohne Grenze passt dort alles.
    private struct Printed {
        let low: Double?, high: Double?, digits: Int
        /// Die 0 in „0 - 50“ ist keine Grenze, darunter liegt nie ein Wert.
        init(low: LabNumber?, high: LabNumber?) { self.low = low.flatMap { $0.value == 0 ? nil : $0.value }; self.high = high?.value; digits = max(low?.digits ?? 0, high?.digits ?? 0) }
        func isAbove(_ value: Double) -> Bool { high.map { value > $0 } ?? false }
        func contains(_ value: Double) -> Bool { !isAbove(value) && (low.map { value >= $0 } ?? true) }
        func isNear(_ value: Double) -> Bool { (low.map { value >= $0 / 3 } ?? true) && (high.map { value <= $0 * 3 } ?? true) }
        /// Mit nur einer Grenze sagt der Bereich weniger.
        func isFarAbove(_ value: Double) -> Bool { high.map { value > $0 * (low == nil ? 3 : 1.5) } ?? false }
        func isFarBelow(_ value: Double) -> Bool { low.map { value < $0 / (high == nil ? 3 : 1.5) } ?? false }
    }
}
