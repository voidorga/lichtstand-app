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
    /// Wahrscheinlich ist das Komma falsch gelesen. Mit der Zahl, die passen würde.
    case comma(String)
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
        var found: [Found] = [], rows: [ReportRow] = []
        for (index, page) in pages.enumerated() {
            let tables = page.tables.map(ReportRow.table), lines = ReportRow.lines(page.pieces)
            rows += lines.isEmpty ? tables.flatMap { $0 } : lines
            var here: [Found] = []
            for table in tables { here += scan(table, page: index) }
            // Was die Tabelle schon hergab, zählt nicht noch einmal. Die Zeilen füllen nur auf, was ihr fehlt.
            let known = Set(here.map(\.key)), sources = Set(here.map(\.source))
            found += here + scan(lines, page: index).filter { !known.contains($0.key) && !sources.contains($0.source) }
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
            let number = next.findings.filter { $0.target == target }.count
            next.findings.append(finding(row.row, id: 10_000 + row.id, targets: [target], number: number, source: row.source, page: row.page, doubts: [.name] + (number > 0 ? [.severalRows] : [])))
        }
        return next
    }

    // MARK: Zeilen

    private struct Found {
        let targets: [ReportTarget], name: String, isExact: Bool, mayAssign: Bool, row: ReportRow.Reading, source: String, page: Int
        var key: String { targets.isEmpty ? ReportNames.words(name).joined() : targets.map(\.key).joined(separator: "+") }
    }

    private func scan(_ rows: [ReportRow], page: Int) -> [Found] {
        var found: [Found] = [], columns: ReportRow.Columns?, isUrine = false
        for row in rows {
            if let new = row.columns { columns = new; continue }
            // Eine Überschrift gilt, bis die nächste etwas anderes sagt.
            if !row.text.contains(where: \.isNumber) {
                let words = ReportNames.words(row.text)
                if words.count <= 5 { if ReportNames.isUrine(words) { isUrine = true } else if ReportNames.isBloodHeading(words) { isUrine = false } }
            }
            for part in split(row) { if let item = read(part, columns: columns, isUrine: isUrine, page: page) { found.append(item) } }
        }
        return found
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
        guard name.count >= 6 else { return [] }
        let letters = Array(name)
        let near = names.filter { $0.key.count >= 6 && abs($0.key.count - letters.count) <= 1 && Self.isOneAway(Array($0.key), letters) }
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

    private func read(_ row: ReportRow, columns: ReportRow.Columns?, isUrine: Bool, page: Int) -> Found? {
        var tokens = row.tokens
        // „1.“, „*“ oder ein Kästchen vor dem Namen.
        while let first = tokens.first, !first.text.contains(where: \.isLetter) { tokens.removeFirst() }
        guard !tokens.isEmpty else { return nil }
        let known = leading(tokens.map(\.text)), isPressure = known?.targets == [.body(.bloodPressure)]
        let allowsLitre = known?.targets.contains(.body(.bodyWater)) == true
        let items = ReportRow.items(Array(tokens.dropFirst(known?.count ?? 0)), units: units, allowsLitre: allowsLitre)
        // Bis zur ersten Zahl oder Einheit gehört jedes Wort zum Namen.
        let start = items.firstIndex { item in switch item.kind { case .number, .range, .pair, .unit: true; default: false } } ?? items.count
        func words(in part: ArraySlice<ReportRow.Item>) -> [String] { part.compactMap { item -> String? in if case .word(let word) = item.kind { return word } else { return nil } } }
        let extra = words(in: items[..<start])
        let added = extra.flatMap(ReportNames.words), nameCell = tokens[0].cell
        let name = (tokens.prefix(known?.count ?? 0).map(\.text) + extra).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " :;,.-–"))
        guard var value = ReportRow.reading(items, columns: columns, nameCell: nameCell, isPressure: isPressure, cells: row.cells) else { return nil }
        if row.isFaint { value.doubts.append(.unclear) }
        // Hinter dem Wert ist ein einzelnes „u“ kein Urin.
        let behind: [String] = words(in: items[start...]).flatMap(ReportNames.words).filter { $0.count > 2 }
        let source = row.text, urine: Bool = isUrine || ReportNames.isUrine(ReportNames.words(name) + behind)
        var hits: [ReportTarget] = [], isExact = true
        if !urine {
            if let known, added.allSatisfy({ ReportNames.filler.contains($0) }) {
                // Ein kurzes Kürzel ohne Einheit ist eher ein Wort aus der Anschrift.
                if known.length <= 3, value.unit == nil, !isPressure, known.targets != [.body(.bmi)] { return nil }
                hits = known.targets
            } else { hits = similar(ReportNames.words(name).joined()); isExact = false }
        }
        let isKnown = !hits.isEmpty
        if let unit = value.unit { hits = hits.filter { ReportNames.unit(unit, for: $0, own: own) != nil } }
        if !hits.isEmpty { return Found(targets: hits, name: name, isExact: isExact, mayAssign: false, row: value, source: source, page: page) }
        // Ohne bekannte Einheit ist es keine Messung, sondern Anschrift, Telefon oder Befundnummer.
        guard value.unit != nil, name.filter(\.isLetter).count >= 3 else { return nil }
        // Absolute Lymphozyten statt des Anteils: Der Name ist klar, die Einheit passt nicht. Da hilft auch kein Modell.
        return Found(targets: [], name: name, isExact: false, mayAssign: !urine && !isKnown, row: value, source: source, page: page)
    }

    // MARK: Ergebnis

    private func sorted(_ found: [Found]) -> ReportReading {
        var reading = ReportReading(), seen: [ReportTarget: [Found]] = [:], names: Set<String> = []
        var kept: [Found] = []
        for item in found {
            guard let target = item.targets.first else {
                if names.insert(item.key + item.row.text).inserted { reading.unknown.append(ReportUnknown(id: reading.unknown.count, name: item.name, source: item.source, page: item.page, mayAssign: item.mayAssign, row: item.row)) }
                continue
            }
            // Auf der zweiten Seite noch einmal derselbe Wert.
            if seen[target]?.contains(where: { $0.row.text == item.row.text && $0.row.lower == item.row.lower && $0.row.unit == item.row.unit }) == true { continue }
            seen[target, default: []].append(item); kept.append(item)
        }
        let hasLab = kept.filter { if case .lab = $0.targets[0] { true } else { false } }.count >= 2
        var counts: [ReportTarget: Int] = [:]
        for (index, item) in kept.enumerated() {
            let target = item.targets[0], number = counts[target, default: 0]
            counts[target] = number + 1
            var doubts = item.row.doubts, targets = item.targets
            if !item.isExact { doubts.append(.name) }
            // Zwischen anderen Laborwerten ist „Blutzucker“ eher der aus der Blutabnahme.
            if hasLab, targets == [.body(.bloodGlucose)] { targets += [.lab("glucose"), .lab("glucose-random")] }
            if targets.count > 1 { doubts.append(.meaning) }
            // Blutdruck und Blutzucker stehen oft mehrmals da, das sind einzelne Messungen.
            if (seen[target]?.count ?? 0) > 1, !target.isMomentary { doubts.append(.severalRows) }
            reading.findings.append(finding(item.row, id: index, targets: targets, number: number, source: item.source, page: item.page, doubts: doubts))
        }
        return reading
    }

    private func finding(_ row: ReportRow.Reading, id: Int, targets: [ReportTarget], number: Int, source: String, page: Int, doubts: [ReportDoubt]) -> ReportFinding {
        var doubts = doubts
        let target = targets[0]
        let needsUnit: Bool = switch target { case .body(.bmi), .body(.visceralFat), .body(.bloodPressure): false; default: true }
        if row.unit == nil, needsUnit { doubts.append(.noUnit) }
        if let better = ReportComma.check(row, limits: limits(target, unit: row.unit)) { doubts.append(.comma(better)) }
        return ReportFinding(id: id, target: target, choices: targets, number: number, text: row.text, lower: row.lower, unit: row.unit, low: row.low, high: row.high, source: source, page: page, doubts: doubts)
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
enum ReportComma {
    /// Die Zahl, die besser passt, sonst `nil`.
    static func check(_ row: ReportRow.Reading, limits: ClosedRange<Double>) -> String? {
        guard row.lower.isEmpty, case .success(let number) = LabNumber.parse(row.text), number.bound == .exact, number.value > 0 else { return nil }
        let value = number.value, low = limit(row.low), high = limit(row.high)
        let printed = max(low?.digits ?? 0, high?.digits ?? 0)
        // Steht der Bereich mit Komma da und der Wert ohne, fehlt es ihm wahrscheinlich.
        let isOdd = printed > 0 && number.digits != printed, isMarked = row.isMarked && !isOdd
        let figures = row.text.filter(\.isNumber).count
        for (factor, digits) in [(0.1, number.digits + 1), (10.0, max(number.digits - 1, 0)), (0.01, number.digits + 2)] {
            // Eine einzelne Ziffer hat kein Komma verloren, und ohne Komma steht es auch nicht zu weit links.
            guard factor < 1 ? figures >= 2 : number.digits > 0 else { continue }
            let other = value * factor
            guard limits.contains(other), fits(value, other, low?.value, high?.value, isPossible: limits.contains(value), isOdd: isOdd, isMarked: isMarked, isInteger: number.digits == 0) else { continue }
            return LabText.input(other, digits: min(digits, 4))
        }
        return nil
    }

    private static func limit(_ text: String) -> LabNumber? { if case .success(let number) = LabNumber.parse(text) { number } else { nil } }

    private static func fits(_ value: Double, _ other: Double, _ low: Double?, _ high: Double?, isPossible: Bool, isOdd: Bool, isMarked: Bool, isInteger: Bool) -> Bool {
        let isInside = (low.map { other >= $0 } ?? true) && (high.map { other <= $0 } ?? true)
        let isNear = (low.map { other >= $0 / 3 } ?? true) && (high.map { other <= $0 * 3 } ?? true)
        if !isPossible { return isNear }
        guard !isMarked else { return false }
        switch (low, high) {
        case let (low?, high?):
            // Knapp daneben liegen viele echte Werte.
            if value < low / 1.5 || value > high * 1.5 { return isInside }
            return isOdd && isInteger && other >= low / 3
        case let (nil, high?): return value > high * 3 && isInside
        case let (low?, nil): return value < low / 3 && isInside
        case (nil, nil): return false
        }
    }
}
