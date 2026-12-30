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
    /// Name und Zahl stehen getrennt, und sonst zeigt nichts auf der Seite, dass sie zusammengehören.
    case layout
    /// Darüber steht ein Satz mit „Ziel“ oder „Veränderung“ (`ReportLayout.Topic.maybe`).
    case goal
    /// Passt nicht zu einem anderen Wert aus demselben Dokument.
    case conflict(ReportConflict)

    /// Bleibt mehr als eine Kleinigkeit offen, ist nicht einmal klar, was die Zahl bedeutet.
    var isDeep: Bool { switch self { case .severalNumbers, .name, .noUnit, .layout, .conflict: true; default: false } }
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
    public internal(set) var doubts: [ReportDoubt]
    let row: ReportRow.Reading, context: String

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

/// Eine Zeile, die nicht als Wert auf der Prüfseite steht.
public struct ReportUnknown: Sendable, Identifiable, Equatable {
    public let id: Int
    public let name: String, source: String, page: Int
    public let reason: ReportReason
    /// `false` bei Urin und anderen Proben und wenn nur die Einheit nicht passt.
    public let mayAssign: Bool
    let row: ReportRow.Reading, context: String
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

    /// Kein einziger Wert ist klar, und mehrere Zeilen sind es auch nicht. Dann zeigt die Prüfseite lieber gar keine Zahl.
    public var isUnderstood: Bool {
        let isClear = findings.contains { !$0.doubts.contains(where: \.isDeep) }
        let lost = unknown.filter { [.unknown, .unit, .impossible].contains($0.reason) }.count
        if findings.isEmpty, unknown.contains(where: { $0.reason == .impossible }) { return false }
        // Laborwerte verschwinden nie: Unklares steht dort einzeln zum Ankreuzen.
        if findings.contains(where: { if case .lab = $0.target { true } else { false } }) { return true }
        return isClear || findings.count + lost < 3
    }

    /// Wobei der Zusammenhang helfen kann: unbekannte Namen und Zeilen mit mehreren Zahlen.
    public var questions: [ReportQuestion] {
        func question(_ id: Int, _ source: String, _ row: ReportRow.Reading, _ context: String) -> ReportQuestion {
            let numbers = row.candidates.enumerated().map { "\($0 + 1) = \($1.text)\($1.unit.map { " \($0)" } ?? "")" }
            return ReportQuestion(id: id, text: "\(context)\nZeile: \(source.prefix(160))\nZahlen: \(numbers.joined(separator: "; "))", choices: row.candidates.count)
        }
        return unknown.filter(\.mayAssign).map { question($0.id, $0.source, $0.row, $0.context) }
            + findings.filter { $0.doubts.contains(.severalNumbers) && $0.row.candidates.count > 1 }.map { question(Self.offset + $0.id, $0.source, $0.row, $0.context) }
    }
    static let offset = 100_000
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
            let margin = margin(page.pieces), raw = ReportRow.lines(page.pieces, margin: margin), straight = ReportRow.straight(page.pieces, margin: margin), (tiles, rest) = grid(isTable: false).tiles(straight)
            let lines = tiles.isEmpty ? grid(isTable: false).arranged(raw) : (grid(isTable: false).arranged(ReportRow.lines(rest)) + tiles).sorted { $0.y < $1.y }
            // Kacheln hält Vision auch für eine Tabelle und mischt in deren Zellen Wert, Veränderung und Skala.
            let tables = tiles.isEmpty ? page.tables.map { grid(isTable: true).arranged(ReportRow.table($0)) } : []
            rows += raw.isEmpty ? page.tables.flatMap(ReportRow.table) : raw
            let around = Surroundings(lines, samples: samples(lines, from: sample), topics: topics(lines), faint: page.pieces.filter(\.isFaint).map(\.text))
            var here: [Found] = []
            for table in tables {
                // Überschrift und Unsicherheit stehen nur in den Zeilen, die Tabelle beginnt oft erst darunter.
                let places = table.map { row in around.place(of: row) ?? (sample: sample, isFaint: false, topic: nil) }
                let own = ownSamples(table, from: nil)
                here += scan(zip(table, places).map { row, place in place.isFaint ? row.faded : row }, samples: zip(own, places).map { $0 ?? $1.sample }, topics: zip(topics(table), places).map { inside, place -> Topics in { x in inside(x) ?? place.topic } }, page: index)
                if lines.isEmpty, let last = own.last ?? nil { sample = last == .blood ? .blood : .unsure }
            }
            // Was die Tabelle schon hergab, zählt nicht noch einmal. Die Zeilen füllen nur auf, was ihr fehlt.
            let known = Set(here.map(\.key)), sources = Set(here.map(\.source))
            var extra = scan(lines, samples: around.samples, topics: around.topics, page: index)
            if tiles.isEmpty, isShifted(lines, extra, pieces: page.pieces, margin: margin) { extra = scan(lines.map(\.faded), samples: around.samples, topics: around.topics, page: index) }
            found += here + extra.filter { !known.contains($0.key) && !sources.contains($0.source) }
            // Auf der nächsten Seite kann der Urin weitergehen.
            if let last = around.samples.last { sample = last == .blood ? .blood : .unsure }
        }
        // „Kohlenhydrate 45 %, Eiweiß 25 %, Fett 30 %“ ist Essen und kein Körperfett.
        if rows.contains(where: { ReportLayout.isFood(ReportNames.words($0.text)) }) { found = found.map { $0.isBareFat ? $0.asFood : $0 } }
        var reading = sorted(found)
        (reading.date, reading.suggestions) = ReportDates.find(rows, today: today)
        return reading
    }

    /// Übernimmt, was Apples Modell gewählt hat. Zahl und Einheit kommen aus der gedruckten Zeile und gehen durch dieselben Prüfungen wie alles andere.
    /// Passt etwas nicht, gilt die Antwort nicht. Ausgewählt ist davon nie etwas.
    public func assign(_ answers: [Int: ReportAnswer], in reading: ReportReading) -> ReportReading {
        guard !answers.isEmpty else { return reading }
        var next = reading
        func chosen(_ row: ReportRow.Reading, _ choice: Int?) -> ReportRow.Reading? {
            guard let choice else { return row.candidates.count > 1 ? nil : row }
            guard row.candidates.indices.contains(choice - 1) else { return nil }
            var new = row
            new.text = row.candidates[choice - 1].text; new.unit = row.candidates[choice - 1].unit ?? row.unit
            return new
        }
        for index in next.findings.indices {
            let old = next.findings[index]
            guard old.doubts.contains(.severalNumbers), let answer = answers[ReportReading.offset + old.id], answer.choice != nil, answer.target.map(old.choices.contains) == true, let row = chosen(old.row, answer.choice), row.unit.map({ ReportNames.unit($0, for: old.target, own: own) != nil }) != false,
                  let new = finding(row, id: old.id, targets: old.choices, number: old.number, source: old.source, page: old.page, context: old.context, doubts: row.doubts + old.doubts.filter { $0 == .meaning || $0 == .severalRows || $0 == .name }) else { continue }
            next.findings[index] = new
        }
        next.unknown = []
        for line in reading.unknown {
            guard line.mayAssign, let answer = answers[line.id], let target = answer.target, let row = chosen(line.row, answer.choice), let unit = row.unit, ReportNames.unit(unit, for: target, own: own) != nil else { next.unknown.append(line); continue }
            let same = next.findings.filter { $0.choices.contains(target) }, number = (same.map(\.number).max() ?? -1) + 1
            guard let new = finding(row, id: 10_000 + line.id, targets: [target], number: number, source: line.source, page: line.page, context: line.context, doubts: row.doubts + [.name] + (number > 0 ? [.severalRows] : [])) else { next.unknown.append(line); continue }
            next.findings.append(new)
        }
        return compared(next)
    }

    // MARK: Zeilen

    private struct Found {
        let targets: [ReportTarget], name: String, isExact: Bool, mayAssign: Bool, row: ReportRow.Reading, source: String, page: Int
        var reason = ReportReason.unknown, context = ""
        /// Ein Laborname ohne Zahl. Er zählt nur, wenn der Wert auch sonst nirgends steht.
        var waiting: [ReportTarget] = []
        /// Nur „Fett“, ohne „Körper“ davor.
        var isBareFat: Bool { targets == [.body(.bodyFat)] && ["fett", "fat"].contains(ReportNames.words(name).joined()) }
        var asFood: Found { Found(targets: [], name: name, isExact: false, mayAssign: false, row: row, source: source, page: page, reason: .unknown, context: context) }
        var key: String { targets.isEmpty ? ReportNames.words(name).joined() : targets.map(\.key).joined(separator: "+") }
    }

    private typealias Topics = (Double) -> ReportLayout.Topic?

    private func scan(_ rows: [ReportRow], samples: [Sample], topics: [Topics], page: Int) -> [Found] {
        var found: [Found] = [], columns: ReportRow.Columns?, head = "", title = ""
        for (index, row) in rows.enumerated() {
            let header = row.columns
            if let header { columns = header; head = row.text }
            else if row.cells.count == 1, !row.text.contains(where: \.isNumber) { title = row.text }
            // Ein bekannter Name ohne Zahl fehlt nicht still. Bloßes „Fett“ kann alles Mögliche sein, und Ziele oder Körperteile fehlen niemandem.
            if samples[index] != .urine, !row.tokens.contains(where: { ReportRow.number($0.text) != nil }) {
                for cell in row.cells {
                    guard let label = label(cell), !label.targets.isEmpty else { continue }
                    guard Self.isLab(label.targets) || topics[index](cell.x) == nil && !["fett", "fat"].contains(ReportNames.words(label.name).joined()) else { continue }
                    found.append(missing(label.name, label.targets, source: cell.text, page: page))
                }
            }
            if header != nil { continue }
            let start = found.count
            for part in split(row) {
                guard let x = part.cells.first?.x else { continue }
                guard var item = read(part, columns: row.isArranged ? nil : columns, sample: samples[index], topic: topics[index](x), page: page) else {
                    if samples[index] != .urine, let item = lost(part, hasTopic: topics[index](x) != nil, page: page) { found.append(item) }
                    continue
                }
                func line(_ name: String, _ text: String?) -> String? { text.flatMap { $0.isEmpty ? nil : "\(name): \($0.prefix(120))" } }
                item.context = [line("Überschrift", title), line("Spalten", head), line("Zeile davor", index > 0 ? rows[index - 1].text : nil), line("Zeile danach", index + 1 < rows.count ? rows[index + 1].text : nil)].compactMap { $0 }.joined(separator: "\n")
                found.append(item)
            }
            if samples[index] != .urine { found += listed(row, besides: Array(found[start...]), page: page) }
        }
        return found
    }

    private static let links: Set<String> = ["von", "bei", "mit", "auf", "lag", "liegt", "ist", "war", "beträgt", "betrug", "jetzt", "aktuell"]

    /// „CRP 12, TSH 1,84“ im Arztbrief: mehrere Laborwerte in einem Satz, oft ohne Einheit. Übernommen wird davon nichts, aber keiner fehlt still.
    private func listed(_ row: ReportRow, besides: [Found], page: Int) -> [Found] {
        let tokens = row.tokens.map(\.text).filter { !["=", ":"].contains($0) }
        var pairs: [(name: String, length: Int, number: String, targets: [ReportTarget])] = [], index = 0, words = 0
        while index < tokens.count {
            // „GOT/GPT 23/31“
            let halves = tokens[index].split(separator: "/").map(String.init)
            if halves.count > 1, index + 1 < tokens.count, tokens[index + 1].first?.isNumber == true {
                let known = halves.compactMap { half in leading([half]).map { (name: half, length: $0.length, number: tokens[index + 1], targets: $0.targets) } }
                if known.count == halves.count, known.allSatisfy({ Self.isLab($0.targets) }) { pairs += known; index += 2; continue }
            }
            let rest = Array(tokens[index...])
            if let known = leading(rest), Self.isLab(known.targets) {
                // „ein TSH von 1,84“, „Ferritin lag bei 64“
                let gap = rest.dropFirst(known.count).prefix { Self.links.contains($0.lowercased()) }.count, place = known.count + gap
                if gap < 4, place < rest.count, let number = ReportRow.number(rest[place]) {
                    pairs.append((name: rest.prefix(known.count).joined(separator: " "), length: known.length, number: number, targets: known.targets)); index += place + 1; continue
                }
            }
            if tokens[index].contains(where: \.isLetter) { words += 1 }
            index += 1
        }
        guard let first = pairs.first else { return [] }
        if pairs.count == 1 {
            // Ein Kürzel aus ein oder zwei Buchstaben braucht eine Zahl, die passen kann: „Hb 14,2“, aber nicht „Fe 12“.
            let isLikely = first.length > 2 || (first.number.contains(where: { ",.".contains($0) }) || first.number.count > 2) && fit(first.number, nil, first.targets) == .fits
            guard words < 3, isLikely, !(first.number.count > 4 && first.number.allSatisfy(\.isNumber)) else { return [] }
        }
        return pairs.compactMap { pair in
            let name = ReportNames.words(pair.name)
            guard !besides.contains(where: { !Set($0.targets + $0.waiting).isDisjoint(with: pair.targets) || ReportNames.words($0.name).starts(with: name) }) else { return nil }
            var item = missing(pair.name.trimmingCharacters(in: CharacterSet(charactersIn: " :;,.")), pair.targets, source: row.text, page: page)
            item.reason = .unit
            return item
        }
    }

    private func missing(_ name: String, _ targets: [ReportTarget], source: String, page: Int) -> Found {
        var item = Found(targets: [], name: name, isExact: false, mayAssign: false, row: ReportRow.Reading(), source: source, page: page, reason: .noNumber)
        item.waiting = targets
        return item
    }

    private static func isLab(_ targets: [ReportTarget]) -> Bool { targets.contains { if case .lab = $0 { true } else { false } } }

    /// Eine Zeile mit bekanntem Namen, aus der kein Wert wurde. „Ferritin | | µg/l | 30 - 400“: Name, Einheit und Bereich stehen da, nur der Wert fehlt.
    /// Ein Laborwert steht immer da, egal warum nichts daraus wurde und in welchem Abschnitt. Nur ein ganzer Satz oder ein Kürzel ohne Einheit und Bereich ist keine Messung.
    private func lost(_ row: ReportRow, hasTopic: Bool, page: Int) -> Found? {
        let tokens = row.tokens
        guard let known = leading(tokens.map(\.text)), !known.targets.isEmpty else { return nil }
        let items = ReportRow.items(Array(tokens.dropFirst(known.count)), units: units, allowsLitre: false)
        let isMeasured = items.contains { switch $0.kind { case .range, .unit: true; default: false } }
        var isBare = false
        if Self.isLab(known.targets) {
            let words = items.filter { if case .word = $0.kind { true } else { false } }.count
            // „CRP | < 5,0“ und „TSH | 1,84“: Eine Zahl in der nächsten Zelle gehört zum Wert, auch wenn die Einheit fehlt.
            let beside = items.filter { $0.number != nil && $0.cell != tokens[0].cell }
            // „TSH 1,84“ in einem Stück. „Fe 12“ kann alles sein, und fünf Ziffern hinter einem Kürzel sind eher eine Postleitzahl.
            let isShort = known.length > 2 && tokens.count > known.count && tokens.count < known.count + 3 && items.first?.number.map { !$0.allSatisfy(\.isNumber) || $0.count < 5 } == true
            guard isMeasured || !beside.isEmpty || isShort || known.length > 3 && words < 4 else { return nil }
            isBare = !isMeasured && (isShort ? items : beside).contains { $0.number.map { !"<≤>≥".contains($0.first ?? " ") } == true }
        } else {
            guard !hasTopic, items.contains(where: \.isMeasure), items.allSatisfy({ $0.number.map { "<≤>≥".contains($0.first ?? " ") } != false }) else { return nil }
        }
        var item = missing(tokens.prefix(known.count).map(\.text).joined(separator: " "), known.targets, source: row.text, page: page)
        if isBare { item.reason = .unit }
        return item
    }

    /// Die Ränder der bekannten Namen und der Zahlen.
    private func margin(_ pieces: [ReportPiece]) -> ReportRow.Margin? {
        let grid = grid(isTable: false)
        return ReportRow.margin(pieces.filter { piece in leading(piece.text.split(whereSeparator: \.isWhitespace).map(String.init)).map { $0.length > 2 && !$0.targets.isEmpty } == true },
                                pieces.filter { grid.groups([ReportRow.Cell(text: $0.text, x: 0)]) != nil })
    }

    /// Wie viele Zahlen nicht zum Namen ihrer Zeile passen, aber zum Namen direkt darüber oder darunter: „LDH 139 mmol/l“ über „Natrium“.
    private func strangers(_ rows: [ReportRow]) -> Int {
        let all = rows.compactMap { row -> (targets: [ReportTarget], number: String, unit: String)? in
            let tokens = row.tokens
            guard let known = leading(tokens.map(\.text)), !known.targets.isEmpty else { return nil }
            let items = ReportRow.items(Array(tokens.dropFirst(known.count)), units: units, allowsLitre: true)
            guard let number = items.compactMap(\.number).first, let unit = items.compactMap(\.unit).first else { return nil }
            // Fett und Wasser druckt ein Körperscan auch in Kilogramm, das ist keine fremde Zahl.
            if unit == "kg", known.targets.contains(where: { $0 == .body(.bodyFat) || $0 == .body(.bodyWater) }) { return nil }
            return (known.targets, number, unit)
        }
        return all.indices.filter { index in
            let one = all[index]
            return fit(one.number, one.unit, one.targets) != .fits && [index - 1, index + 1].contains { all.indices.contains($0) && fit(one.number, one.unit, all[$0].targets) == .fits }
        }.count
    }

    /// Kann auf dieser Seite alles um eine Zeile verrutscht sein, etwa auf einem schrägen Foto? Dann steht jeder Wert neben einem fremden Namen und passt oft trotzdem.
    /// Zuerst zählt, was sich messen lässt: die Ränder der Spalten und lange Zeilen gegen die Neigung, mit der gelesen wurde. Reicht das nicht, zählen die Folgen:
    /// eine Zahl, die nicht zu ihrem Namen passt, ein bekannter Name ohne Zahl und in der Spalte der Werte eine Zahl ohne Namen, oder eine andere Neigung, bei der alles viel besser zusammenliegt.
    private func isShifted(_ rows: [ReportRow], _ found: [Found], pieces: [ReportPiece], margin: ReportRow.Margin?) -> Bool {
        func hasNumber(_ cell: ReportRow.Cell) -> Bool { ReportRow.items(ReportRow([cell]).tokens, units: units, allowsLitre: false).contains { $0.number != nil } }
        let grid = grid(isTable: false)
        var values: [ReportRow.Cell] = [], alone: [(cell: ReportRow.Cell, row: Int)] = [], empty: [Int] = [], heights: [Double] = [], reach = 0.0
        for (index, row) in rows.enumerated() {
            let numbers = row.cells.filter { grid.groups([$0]) != nil && hasNumber($0) }
            if let first = row.cells.first, leading(row.tokens.map(\.text))?.targets.isEmpty == false {
                values += numbers; heights.append(row.y); if numbers.isEmpty { empty.append(index) }
                if let number = numbers.first { reach = max(reach, number.x - first.left) }
            } else if ReportDates.without(row.text) == row.text, let groups = grid.groups(row.cells), !groups.contains(where: \.isSigned) { alone += numbers.map { (cell: $0, row: index) } }
            // „Seite 1 von 2 | 112 mg/dl“: Neben fremdem Text steht eine übrige Zahl genauso.
            else { alone += numbers.filter { ReportRow.items(ReportRow([$0]).tokens, units: units, allowsLitre: false).contains { $0.unit != nil } }.map { (cell: $0, row: index) } }
        }
        // Steht jeder Wert im selben Stück wie sein Name, kann nichts verrutschen.
        guard reach > 0 else { return false }
        // Von der Seite fotografiert laufen die Zeilen auseinander, das zeigen die Ränder nicht. Dann stehen aber fremde Zahlen neben den Namen, und Namen bleiben übrig.
        let foreign = strangers(rows)
        if foreign > 1 || foreign == 1 && found.contains(where: { $0.reason == .noNumber }) { return true }
        let gaps = zip(heights, heights.dropFirst()).map { $1 - $0 }.filter { $0 > 0.004 }.sorted()
        if !gaps.isEmpty {
            // Ab diesem Fehler im Winkel läge ein Wert näher an der Nachbarzeile als an seiner eigenen.
            let limit: Double = 0.5 * gaps[gaps.count / 2] / reach, angle = ReportRow.tilt(pieces, margin: margin)
            if ReportRow.isWarped(pieces, from: angle, limit: limit) { return true }
            if let margin {
                let off: Double = abs(margin.angle - angle)
                if off > max(limit, 0.012) { return true }
                if off + margin.error < limit { return false }
            }
        }
        // Neben einem Namen steht eine Zahl, die nicht zu ihm passt: „Natrium 189 U/l“. Ist auch die Neigung nicht sicher, stammt sie wahrscheinlich aus der Nachbarzeile.
        if found.contains(where: { $0.waiting.isEmpty && [.unit, .impossible].contains($0.reason) }) { return true }
        guard found.contains(where: { $0.reason == .noNumber }) else { return false }
        // Verrutscht heißt: Der leere Name steht an einem Ende und die übrige Zahl am anderen. Stehen beide beisammen, fehlt nur dort etwas.
        let isApart = alone.contains { one in empty.contains { abs($0 - one.row) > 2 } && values.contains { abs($0.left - one.cell.left) < 0.08 || abs($0.x - one.cell.x) < 0.06 } }
        return isApart || ReportRow.isAskew(pieces)
    }

    // MARK: Aufbau

    private func grid(isTable: Bool) -> ReportGrid {
        ReportGrid(units: units, isTable: isTable, label: label) { number, unit, targets in fit(number, unit, targets, needsUnit: true) }
    }

    /// Eine Zelle, in der nur ein Name steht, höchstens mit Kürzel und Einheit.
    private func label(_ cell: ReportRow.Cell) -> ReportGrid.Label? {
        let tokens = cell.text.split(whereSeparator: \.isWhitespace).map(String.init), forms = tokens.map(ReportNames.unitForm)
        let unit = zip(tokens, forms).first { units.contains($1) }?.0
        func made(_ name: String, _ targets: [ReportTarget], isForeign: Bool = false) -> ReportGrid.Label { ReportGrid.Label(cell: cell, name: name, targets: targets, unit: unit, hasForeignUnit: isForeign) }
        if let known = leading(tokens) {
            let rest = zip(tokens, forms).dropFirst(known.count).filter { !units.contains($1) }.map(\.0)
            // „FFMI (normiert)“ ist ein anderer Wert.
            if !ReportLayout.isAdjusted(ReportNames.words(rest.joined(separator: " "))), rest.allSatisfy({ $0.hasPrefix("(") || $0.hasPrefix("[") }) {
                // „Lean Mass (g)“: So gibt Lichtstand den Wert nicht an. „(FFM)“ ist nur das Kürzel.
                let isForeign = unit == nil && rest.contains { $0.filter(\.isLetter).count < 3 && targets(ReportNames.words($0)) == nil }
                // „Gewicht (Ziel)“: Der Zusatz bleibt am Namen, sonst sähe es aus wie das Gewicht von heute.
                let added = ReportNames.words(rest.joined(separator: " ")), isOther = ReportLayout.topic(added) != nil || ReportLayout.isEarlier(added)
                return made((tokens.prefix(known.count) + (isOther ? rest : [])).joined(separator: " "), known.targets, isForeign: isForeign)
            }
        }
        let words = ReportNames.words(zip(tokens, forms).filter { !units.contains($1) }.map(\.0).joined(separator: " "))
        return !cell.text.contains(where: \.isNumber) && ReportLayout.isExtra(words) && ReportLayout.topic(words) == nil ? made(words.isEmpty ? cell.text : tokens.filter { !units.contains(ReportNames.unitForm($0)) }.joined(separator: " "), []) : nil
    }

    /// Je Zeile, in welchem Abschnitt sie steht. Stehen Überschriften nebeneinander, gilt die nächste.
    private func topics(_ rows: [ReportRow]) -> [Topics] {
        var current: [(x: Double, topic: ReportLayout.Topic?)] = []
        return rows.map { row in
            if row.columns == nil, let new = headings(row) { current = new }
            // Gewicht und BMI gibt es nur für den ganzen Körper.
            else if let first = row.cells.first, let known = leading(first.text.split(whereSeparator: \.isWhitespace).map(String.init)), known.targets == [.body(.weight)] { current = current.map { (x: $0.x, topic: $0.topic == .segment ? nil : $0.topic) } }
            let here = current
            return { x in here.min { abs($0.x - x) < abs($1.x - x) }?.topic }
        }
    }

    private func headings(_ row: ReportRow) -> [(x: Double, topic: ReportLayout.Topic?)]? {
        let all = row.cells.map { cell in (cell: cell, words: ReportNames.words(ReportDates.without(cell.text))) }
        guard !all.contains(where: { $0.words.contains { $0.contains(where: \.isNumber) } || $0.words.count > 6 }) else { return nil }
        let found = all.compactMap { cell, words -> (x: Double, topic: ReportLayout.Topic?)? in
            guard label(cell) == nil else { return nil }
            if let topic = ReportLayout.topic(words), !ReportLayout.isStatus(words) { return (cell.x, ReportLayout.isHeading(row.text, ReportNames.words(row.text), topic) ? topic : .maybe) }
            return ReportLayout.isWhole(words) ? (cell.x, nil) : nil
        }
        return found.isEmpty ? nil : found
    }

    /// Kann die Zahl einer dieser Werte sein? Ohne gedruckte Einheit gilt die erste.
    private func fit(_ number: String, _ unit: String?, _ targets: [ReportTarget], needsUnit: Bool = false) -> ReportRow.Fit {
        let known = targets.filter { target in unit.map { ReportNames.unit($0, for: target, own: own) != nil } ?? (!needsUnit || !Self.needsUnit(target)) }
        guard !known.isEmpty else { return .wrongUnit }
        guard case .success(let value) = LabNumber.parse(number) else { return .impossible }
        return known.contains { limits($0, unit: unit).contains(value.value) } ? .fits : .impossible
    }

    private static func needsUnit(_ target: ReportTarget) -> Bool { switch target { case .body(.bmi), .body(.ffmi), .body(.visceralFat), .body(.bloodPressure): false; default: true } }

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
        let lines: [ReportRow], samples: [Sample], topics: [Topics], keys: [String], faint: Set<String>

        init(_ lines: [ReportRow], samples: [Sample], topics: [Topics], faint: [String]) {
            self.lines = lines; self.samples = samples; self.topics = topics; keys = lines.map { Self.key($0.text) }; self.faint = Set(faint.map(Self.key))
        }

        private static func key(_ text: String) -> String { ReportNames.words(text).joined() }

        /// `nil` ohne Zeilen.
        func place(of row: ReportRow) -> (sample: Sample, isFaint: Bool, topic: ReportLayout.Topic?)? {
            guard !lines.isEmpty, let first = row.cells.first else { return nil }
            let whole = Self.key(row.text), name = Self.key(first.text), number = row.cells.dropFirst().map { Self.key($0.text) }.first { $0.contains(where: \.isNumber) } ?? ""
            var hits = keys.indices.filter { keys[$0] == whole }
            if hits.isEmpty, name.count > 1 { hits = keys.indices.filter { keys[$0].contains(name) && (number.isEmpty || keys[$0].contains(number)) } }
            let all = Set(hits.isEmpty ? samples : hits.map { samples[$0] })
            // Welches Stück unsicher war, zeigt ohne passende Zeile nur der Text selbst. Einheiten stehen zu oft da.
            let isFaint = hits.isEmpty ? row.cells.enumerated().contains { index, cell in (index == 0 || cell.text.contains(where: \.isNumber)) && !row.isMisreadUnit(index) && faint.contains(Self.key(cell.text)) } : hits.contains { lines[$0].isFaint }
            // Steht dieselbe Zeile auch bei den Zielen, wird sie lieber nicht übernommen.
            let topic = hits.compactMap { index in lines[index].cells.first.flatMap { topics[index]($0.x) } }.first
            return (sample: all.count == 1 ? all.first ?? .unsure : .unsure, isFaint: isFaint, topic: topic)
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
        return parts.map(row.with)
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

    private func read(_ row: ReportRow, columns: ReportRow.Columns?, sample: Sample, topic: ReportLayout.Topic?, page: Int) -> Found? {
        var tokens = Self.withoutTemperature(row.tokens)
        // „1.“, „*“ oder ein Kästchen vor dem Namen.
        while let first = tokens.first, !first.text.contains(where: \.isLetter) { tokens.removeFirst() }
        guard let first = tokens.first else { return nil }
        // Eine Zahl in der nächsten Spalte ist der Wert: „Apolipoprotein B | 100“.
        let end = tokens.firstIndex { $0.cell != first.cell && ReportRow.number($0.text) != nil } ?? tokens.count
        var known = leading(tokens[..<end].map(\.text))
        if known?.targets == [.body(.basalRate)] { tokens = Self.inKilocalories(tokens) }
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
        let original = items, extra = words(in: items[..<start])
        let added = extra.flatMap(ReportNames.words), nameCell = first.cell
        let name = (tokens.prefix(known?.count ?? 0).map(\.text) + extra).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " :;,.-–"))
        let isBody = known?.targets.contains { if case .body = $0 { true } else { false } } == true, isDivisible = known?.targets.contains(where: ReportLayout.isDivisible) == true
        func skipped(_ reason: ReportReason, _ value: ReportRow.Reading = ReportRow.Reading()) -> Found { Found(targets: [], name: name, isExact: false, mayAssign: false, row: value, source: row.text, page: page, reason: reason) }
        var isUnsure = false
        if let targets = known?.targets, !isPressure {
            let sieve = ReportRow.sieved(items, columns: columns, cells: row.cells, isBody: isBody) { fit($0, $1, targets) }
            // Alles war Ziel, Veränderung oder früher.
            if let reason = sieve.reason, !sieve.items.contains(where: { $0.number != nil }) { return skipped(reason) }
            items = sieve.items; isUnsure = sieve.isUnsure
        }
        // Kilojoule kennt Lichtstand nicht. Ohne die Einheit sähe die Zahl wie Kilokalorien aus.
        if known?.targets == [.body(.basalRate)], original.allSatisfy({ $0.unit == nil }), row.text.lowercased().contains("kj") { return skipped(.unit) }
        guard var value = ReportRow.reading(items, columns: columns, nameCell: nameCell, isPressure: isPressure, cells: row.cells, isSame: { isSame($0, $1, $2, $3, known?.targets ?? []) }) else {
            // „23,5 - 23,3“: kein Bereich, denn der wäre aufsteigend. Vielleicht vorher und jetzt.
            let isBackwards = row.text.firstMatch(of: #/(\d+(?:[.,]\d+)?)\s*[-–—]\s*(\d+(?:[.,]\d+)?)/#).map { (Self.exact(String($0.output.1)) ?? 0) >= (Self.exact(String($0.output.2)) ?? .infinity) } == true
            return known != nil && ReportDates.without(row.text) == row.text && (row.isTile || isBackwards) ? skipped(.unclear) : nil
        }
        if row.isFaint, !value.doubts.contains(.unclear) { value.doubts.append(.unclear) }
        if sample == .unsure { value.doubts.append(.sample) }
        if row.isLoose { value.doubts.append(.layout) }
        if isUnsure, !value.doubts.contains(.severalNumbers) { value.doubts.append(.severalNumbers) }
        // „Körperfett - 2,4 %“: Gedankenstrich oder Minus?
        if isBody, let at = tokens.firstIndex(where: { ReportRow.number($0.text) != nil }), at > 0, tokens[at].cell == tokens[at - 1].cell, ["-", "–", "−"].contains(tokens[at - 1].text), !value.doubts.contains(.unclear) { value.doubts.append(.unclear) }
        value.candidates = items.indices.compactMap { index in
            guard let number = items[index].number, number.first.map({ "<≤>≥".contains($0) }) == false else { return nil }
            return ReportRow.Candidate(text: ReportRow.written(number), unit: items.indices.contains(index + 1) ? items[index + 1].unit : nil)
        }
        // Hinter dem Wert ist ein einzelnes „u“ kein Urin.
        let behind: [String] = words(in: original[start...]).flatMap(ReportNames.words).filter { $0.count > 2 }
        let source = row.text, urine: Bool = sample == .urine || ReportNames.isUrine(ReportNames.words(name) + behind, isName: true)
        let hasRange = !(value.low + value.high).isEmpty
        // Worum es geht, sagt zuerst der Name selbst, dann der Abschnitt. Arm und Bein stehen manchmal hinter der Einheit.
        let nameWords = ReportNames.words(name)
        // Ein Abschnitt mit Zielen oder Veränderungen gilt nur für Körperwerte. Beim Blut stehen solche Wörter in Hinweisen zwischen den Zeilen.
        var subject = (known != nil && added.isEmpty ? nil : ReportLayout.topic(nameWords)) ?? (isBody || known == nil && topic != .maybe ? topic : nil)
        if subject == .maybe { subject = nil; value.doubts.append(.goal) }
        // „Startgewicht“
        if known == nil, subject == nil, value.unit != nil, ReportLayout.isEarlier(nameWords) { return skipped(.earlier, value) }
        if isDivisible, subject == nil, ReportNames.words(row.text).contains(where: ReportLayout.isLimb) { subject = .segment }
        if let subject, subject != .segment || known == nil || isDivisible, value.unit != nil || known != nil { return skipped(ReportLayout.reason(subject), value) }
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
        guard value.unit != nil || isResult || row.isTile || ReportLayout.isDeviceAge(nameWords), name.filter(\.isLetter).count >= 3 else { return nil }
        // Absolute Lymphozyten statt des Anteils: Der Name ist klar, die Einheit passt nicht. Da hilft auch kein Modell.
        let isExtra = ReportLayout.isExtra(nameWords), reason: ReportReason = urine ? .sample : isExtra ? .notKept : isKnown || value.unit == nil ? .unit : .unknown
        let mayAssign: Bool = reason == .unknown && !ReportNames.isOther(nameWords.joined())
        return Found(targets: [], name: name, isExact: false, mayAssign: mayAssign, row: value, source: source, page: page, reason: reason)
    }

    /// „6.544 kJ 1.564 kcal“: Es zählen die Kilokalorien. „1 564 kcal“ ist eine Zahl.
    private static func inKilocalories(_ tokens: [ReportRow.Token]) -> [ReportRow.Token] {
        var kept: [ReportRow.Token] = []
        let hasBoth = tokens.contains { $0.text.lowercased().contains("kcal") }
        for token in tokens {
            if hasBoth, token.text.lowercased() == "kj", let last = kept.last, ReportRow.number(last.text) != nil { kept.removeLast(); continue }
            if let last = kept.last, last.cell == token.cell, last.text.count == 1, last.text.allSatisfy(\.isNumber), token.text.count == 3, token.text.allSatisfy(\.isNumber) { kept[kept.count - 1] = ReportRow.Token(text: last.text + token.text, cell: token.cell); continue }
            kept.append(token)
        }
        return kept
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
        func skip(_ item: Found, _ reason: ReportReason) {
            guard names.insert(ReportNames.words(item.source).joined()).inserted else { return }
            reading.unknown.append(ReportUnknown(id: reading.unknown.count, name: item.name, source: item.source, page: item.page, reason: reason, mayAssign: item.mayAssign, row: item.row, context: item.context))
        }
        for item in found {
            guard let target = item.targets.first else {
                let isKnown = !item.waiting.isEmpty && found.contains { !Set($0.targets).isDisjoint(with: item.waiting) }
                if !isKnown { skip(item, item.reason) }
                continue
            }
            if isRepeated(item, in: found) { skip(item, .repeated); continue }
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
            // Bloßes „Fett“ kann auch das im Essen sein.
            if !item.isExact || item.isBareFat { doubts.append(.name) }
            // Zwischen anderen Laborwerten ist „Blutzucker“ eher der aus der Blutabnahme.
            if hasLab, targets == [.body(.bloodGlucose)] { targets += [.lab("glucose"), .lab("glucose-random")] }
            if targets.count > 1 { doubts.append(.meaning) }
            // Blutdruck und Blutzucker stehen oft mehrmals da, das sind einzelne Messungen. Ein nur ähnlicher Name macht den richtigen nicht unsicher.
            let same = kept.filter { $0.targets[0] == target && ($0.isExact || !item.isExact) }
            if same.count > 1, !target.isMomentary { doubts.append(.severalRows) }
            // Die Zählung gilt für jede Bedeutung, sonst bekämen „Blutzucker“ und „Glukose“ dieselbe Kennung.
            let number = targets.map { counts[$0, default: 0] }.max() ?? 0
            guard let new = finding(item.row, id: index, targets: targets, number: number, source: item.source, page: item.page, context: item.context, doubts: doubts) else { skip(item, .impossible); continue }
            for choice in targets { counts[choice] = number + 1 }
            reading.findings.append(new)
        }
        return compared(reading)
    }

    /// Ein Verlauf nennt den Wert von oben noch einmal zwischen älteren. Und Skelettmuskeln sind nur ein Teil der Muskelmasse, wenn beides dasteht.
    private func isRepeated(_ item: Found, in found: [Found]) -> Bool {
        guard let target = item.targets.first, case .body(let kind) = target, !kind.isMomentary else { return false }
        func isPart(_ one: Found) -> Bool { ReportNames.words(one.name).contains { $0.hasPrefix("skelet") || $0 == "smm" } }
        if kind == .muscleMass, isPart(item), found.contains(where: { $0.targets.first == target && !isPart($0) && $0.row.doubts.isEmpty }) { return true }
        guard item.row.doubts.contains(.severalNumbers) else { return false }
        return found.contains { other in other.targets.first == target && other.isExact && other.row.doubts.isEmpty && item.row.candidates.contains { $0.text == other.row.text } }
    }

    /// Vergleicht die Körperwerte untereinander. Wer beteiligt ist, wird nicht von selbst ausgewählt, denn welcher falsch ist, weiß niemand.
    private func compared(_ reading: ReportReading) -> ReportReading {
        var next = reading, body = ReportLayout.Body()
        func isOpen(_ doubt: ReportDoubt) -> Bool { switch doubt { case .comma, .grouping, .severalRows, .conflict: true; default: false } }
        for index in next.findings.indices { next.findings[index].doubts.removeAll { if case .conflict = $0 { true } else { false } } }
        for item in next.findings where !item.doubts.contains(where: isOpen) {
            guard case .body(let kind) = item.target, let value = Self.exact(item.text) else { continue }
            let unit = item.unit.flatMap { ReportNames.unit($0, for: item.target, own: own) } ?? kind.units[0]
            switch kind {
            case .weight: body.weight = value
            case .bodyFat: body.fat = value
            case .leanMass: body.lean = value
            case .muscleMass: if unit == "%" { body.musclePart = value } else { body.muscle = value }
            case .bodyWater: if unit == "%" { body.waterPart = value } else { body.water = value }
            case .boneMass: body.bone = value
            case .bmi: body.bmi = value
            case .ffmi: body.ffmi = value
            case .muscleProtein: body.protein = value
            case .basalRate: body.basalRate = value
            case .visceralFat, .waist, .bloodPressure, .bloodGlucose: break
            }
        }
        for line in next.unknown where line.reason == .notKept && !line.row.doubts.contains(.severalNumbers) {
            let words = ReportNames.words(line.name)
            if line.row.unit == "kg", ReportLayout.isFatMass(words) { body.fatMass = Self.exact(line.row.text) }
            if line.row.unit == "cm", ReportLayout.isHeight(words) { body.height = Self.exact(line.row.text) }
        }
        for (conflict, kinds) in ReportLayout.conflicts(body) {
            for index in next.findings.indices {
                guard case .body(let kind) = next.findings[index].target, kinds.contains(kind), !next.findings[index].doubts.contains(.conflict(conflict)) else { continue }
                next.findings[index].doubts.append(.conflict(conflict))
            }
        }
        return next
    }

    private static func exact(_ text: String) -> Double? { if case .success(let number) = LabNumber.parse(text), number.bound == .exact { number.value } else { nil } }

    private func isRepeat(_ one: ReportRow.Reading, _ two: ReportRow.Reading, _ target: ReportTarget) -> Bool {
        if one.text == two.text, one.lower == two.lower, one.unit == two.unit { return true }
        guard let first = one.unit, let second = two.unit else { return false }
        return isSame(one.text, first, two.text, second, target)
    }

    /// `nil`: So kann es bei einem Menschen nicht stimmen, auch nicht mit einem Komma.
    private func finding(_ row: ReportRow.Reading, id: Int, targets: [ReportTarget], number: Int, source: String, page: Int, context: String, doubts: [ReportDoubt]) -> ReportFinding? {
        var doubts = doubts, row = row
        let target = targets[0]
        // „1.840 kcal“ kann nur 1840 heißen.
        if target == .body(.basalRate) { row.text = ReportComma.joined(row.text) }
        if row.unit == nil, Self.needsUnit(target) { doubts.append(.noUnit) }
        let limits = limits(target, unit: row.unit)
        if let better = ReportComma.grouping(row, limits: limits) { doubts.append(.grouping(better)) }
        else if ReportComma.isLost(row.text) {
            if let better = ReportComma.restored(row.text, limits: limits) { doubts.append(.comma(better)) } else if !doubts.contains(.unclear) { doubts.append(.unclear) }
        } else if let better = ReportComma.check(row, limits: limits, usual: usual(target, unit: row.unit)) { doubts.append(.comma(better)) }
        let isNumberOpen = doubts.contains { switch $0 { case .comma, .grouping: true; default: false } }
        if !isNumberOpen, !isPossible(row, target) { return nil }
        return ReportFinding(id: id, target: target, choices: targets, number: number, text: row.text, lower: row.lower, unit: row.unit, low: row.low, high: row.high, source: source, page: page, doubts: doubts, row: row, context: context)
    }

    private func isPossible(_ row: ReportRow.Reading, _ target: ReportTarget) -> Bool {
        guard case .success(let number) = LabNumber.parse(row.text) else { return true }
        if case .body(.bloodPressure) = target {
            guard let lower = Self.exact(row.lower) else { return true }
            return limits(target, unit: row.unit).contains(number.value) && BodyKind.lowerPressure.contains(lower) && lower < number.value
        }
        if limits(target, unit: row.unit).contains(number.value) { return true }
        // Beim Blut kann auch die Einheit falsch gelesen sein. Dann fragt das Eingabefeld nach ihr.
        guard case .lab(let id) = target, let marker = ReportNames.marker(id, own: own) else { return false }
        return marker.units.contains { (marker.low...marker.high).contains($0.toBase(number.value)) }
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
        case .body(let kind): return ReportLayout.limits(kind, unit: name ?? kind.units[0])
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
            // Ohne Bereich ist „0,6“ keine 6, nur weil 6 möglich wäre.
            let isNearTen = isOpen ? usual.map { abs(log(value * 10 / $0)) < log(3) } ?? false : range.isNear(value * 10)
            return number.digits > 0 && isNearTen ? written(10, number.digits - 1) : nil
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
