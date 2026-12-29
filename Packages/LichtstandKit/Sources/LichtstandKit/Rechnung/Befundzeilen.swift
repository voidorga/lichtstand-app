import Foundation

/// Eine Reihe aus dem Dokument, von links nach rechts.
struct ReportRow: Sendable {
    struct Cell: Sendable {
        var text: String
        /// Mitte der Zelle, in Tabellen die Nummer der Spalte.
        var x: Double
        var isFaint = false
    }
    var cells: [Cell]

    init(_ cells: [Cell]) { self.cells = cells }

    var text: String { cells.map(\.text).joined(separator: " ") }
    var isFaint: Bool { cells.contains(where: \.isFaint) }

    /// Aus einer erkannten Tabelle. Hat Vision zwei Reihen zu einer verschmolzen, ist unklar, was zusammengehört, dann zählt nur die Lage der Zeilen.
    static func table(_ rows: [[String]]) -> [ReportRow] {
        rows.compactMap { row -> ReportRow? in
            var cells: [Cell] = []
            for (index, text) in row.enumerated() {
                let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if index > 0, lines.count > 1 { return nil }
                if !lines.isEmpty { cells.append(Cell(text: lines.joined(separator: " "), x: Double(index))) }
            }
            return cells.isEmpty ? nil : ReportRow(cells)
        }
    }

    // MARK: Reihen nach der Lage

    private struct Placed {
        let piece: ReportPiece, left: Double, leftY: Double, right: Double, rightY: Double
        /// Rest der Neigung, wenn das Papier gewellt ist. Nur bei langen Stücken aussagekräftig.
        var slope: Double? { right - left > piece.height * 3 ? (rightY - leftY) / (right - left) : nil }
    }

    /// Setzt einzeln erkannte Zeilenstücke zu Reihen zusammen, auch wenn das Blatt schief liegt.
    static func lines(_ pieces: [ReportPiece]) -> [ReportRow] {
        let angle = tilt(pieces), cosine = cos(angle), sine = sin(angle)
        let placed = pieces.map { piece in
            Placed(piece: piece, left: piece.left * cosine + piece.leftY * sine, leftY: piece.leftY * cosine - piece.left * sine,
                   right: piece.right * cosine + piece.rightY * sine, rightY: piece.rightY * cosine - piece.right * sine)
        }
        var rows: [[Placed]] = []
        for piece in placed.sorted(by: { $0.left < $1.left }) {
            var best: (index: Int, distance: Double)?
            for (index, row) in rows.enumerated() {
                guard let last = row.last, piece.left >= last.right - piece.piece.height * 0.5 else { continue }
                let slopes = [last.slope, piece.slope].compactMap { $0 }
                let slope = slopes.isEmpty ? 0 : slopes.reduce(0, +) / Double(slopes.count)
                let distance = abs(piece.leftY - last.rightY - slope * (piece.left - last.right))
                guard distance < min(piece.piece.height, last.piece.height) * 0.6, distance < best?.distance ?? .infinity else { continue }
                best = (index, distance)
            }
            if let best { rows[best.index].append(piece) } else { rows.append([piece]) }
        }
        func height(_ row: [Placed]) -> Double { row.map { ($0.leftY + $0.rightY) / 2 }.reduce(0, +) / Double(row.count) }
        return rows.sorted { height($0) < height($1) }.map { row in
            ReportRow(row.map { Cell(text: $0.piece.text, x: ($0.left + $0.right) / 2, isFaint: $0.piece.isFaint) })
        }
    }

    /// Neigung des Blatts: der mittlere Winkel, lange Stücke zählen mehr.
    static func tilt(_ pieces: [ReportPiece]) -> Double {
        var long: [(angle: Double, weight: Double)] = [], total = 0.0
        for piece in pieces {
            let width: Double = piece.right - piece.left, rise: Double = piece.rightY - piece.leftY
            guard width > piece.height * 3 else { continue }
            long.append((angle: atan2(rise, width), weight: width)); total += width
        }
        var sum = 0.0
        for item in long.sorted(by: { $0.angle < $1.angle }) { sum += item.weight; if sum >= total / 2 { return item.angle } }
        return 0
    }

    // MARK: Spalten

    /// Was in den Spalten steht, aus der Kopfzeile der Tabelle.
    struct Columns: Sendable {
        enum Kind: Sendable { case result, reference, earlier, other }
        let all: [(kind: Kind, x: Double)]
        func kind(at x: Double) -> Kind? { all.min { abs($0.x - x) < abs($1.x - x) }?.kind }
    }

    private static let resultWords: Set<String> = ["ergebnis", "ergebnisse", "wert", "resultat", "messwert", "result", "results", "value", "aktuell", "istwert"]
    private static let otherWords: Set<String> = ["einheit", "einheiten", "unit", "units", "untersuchung", "untersuchungen", "parameter", "analyse", "analyt", "test", "bezeichnung", "messung", "name", "material", "flag", "kommentar", "korperzusammensetzung"]

    /// `nil`, wenn es keine Kopfzeile ist.
    var columns: Columns? {
        guard cells.count > 1, !text.contains(where: \.isNumber) else { return nil }
        let all = cells.map { cell in (kind: Self.kind(ReportNames.words(cell.text)), x: cell.x) }
        guard all.contains(where: { $0.kind == .result }), all.filter({ $0.kind != nil }).count > 1 else { return nil }
        return Columns(all: all.map { (kind: $0.kind ?? .other, x: $0.x) })
    }

    private static func kind(_ words: [String]) -> Columns.Kind? {
        if words.contains(where: { $0.hasPrefix("vor") || $0 == "previous" || $0.hasPrefix("letzt") }) { return .earlier }
        if words.contains(where: { $0.hasPrefix("ref") || $0.hasPrefix("norm") || $0.hasSuffix("bereich") || $0 == "range" || $0 == "sollwert" }) { return .reference }
        if words.contains(where: { resultWords.contains($0) }) { return .result }
        return words.contains(where: { otherWords.contains($0) }) ? .other : nil
    }

    // MARK: Wörter und Zahlen

    struct Token: Sendable { let text: String, cell: Int }
    var tokens: [Token] {
        cells.enumerated().flatMap { index, cell in cell.text.split(whereSeparator: \.isWhitespace).map { Token(text: String($0), cell: index) } }
    }

    struct Item: Sendable, Equatable {
        enum Kind: Sendable, Equatable { case number(String), range(String, String), pair(String, String), unit(String), dash, mark, word(String), other }
        var kind: Kind
        let cell: Int
        var isUnclear = false
        var number: String? { if case .number(let text) = kind { text } else { nil } }
    }

    private static let dashes: Set<String> = ["-", "–", "—", "−", "‐", "~", "bis", "to"]
    private static let marks: Set<String> = ["+", "++", "+++", "--", "*", "**", "!", "h", "hh", "l", "ll", "↑", "↓", "▲", "▼", "hoch", "niedrig", "high", "low", "(+)", "(-)", "+)", "-)"]
    private static let upTo: Set<String> = ["unter", "kleiner", "under", "below"], from: Set<String> = ["ab", "über", "größer", "over", "above"]

    /// Eine alleinstehende Zahl, auf Wunsch mit „<“ davor. Sonst `nil`.
    static func number(_ text: String) -> String? {
        var rest = text.trimmingCharacters(in: CharacterSet(charactersIn: "()[]{}:; "))
        for (from, to) in [("‹", "<"), ("›", ">"), ("<=", "≤"), (">=", "≥"), ("=", "")] { rest = rest.replacingOccurrences(of: from, with: to) }
        let figures = rest.first.map { "<≤>≥".contains($0) } == true ? rest.dropFirst() : Substring(rest)
        guard figures.count <= 12, figures.contains(where: isFigure), figures.allSatisfy({ isFigure($0) || $0 == "," || $0 == "." }) else { return nil }
        return rest
    }

    /// Nur 0 bis 9. „²“ gilt für Swift auch als Ziffer.
    private static func isFigure(_ character: Character) -> Bool { "0123456789".contains(character) }

    static func items(_ tokens: [Token], units: Set<String>, allowsLitre: Bool) -> [Item] {
        var items: [Item] = [], index = 0
        func unit(_ text: String) -> String? {
            let form = ReportNames.unitForm(text)
            return units.contains(form) && (form != "l" || allowsLitre) ? form : nil
        }
        while index < tokens.count {
            let token = tokens[index], cell = token.cell
            var size = 3, hit: String?
            while size > 0 {
                let part = tokens[index..<min(index + size, tokens.count)]
                // „6,2“ und „10^3/µl“ sind Wert und Einheit, nicht zusammen eine Einheit.
                if part.count == size, part.allSatisfy({ $0.cell == cell }), size == 1 || number(token.text) == nil || token.text == "10", let form = unit(part.map(\.text).joined()) { hit = form; break }
                size -= 1
            }
            if let hit { items.append(Item(kind: .unit(hit), cell: cell)); index += size; continue }
            index += 1
            items += single(token, unit: unit)
        }
        return joined(items)
    }

    private static func single(_ token: Token, unit: (String) -> String?) -> [Item] {
        let cell = token.cell, bare = token.text.trimmingCharacters(in: CharacterSet(charactersIn: "()[]{};:"))
        func item(_ kind: Item.Kind) -> Item { Item(kind: kind, cell: cell) }
        if marks.contains(token.text.lowercased()) { return [item(.mark)] }
        if dashes.contains(token.text.lowercased()) { return [item(.dash)] }
        if let found = number(token.text) {
            // Ein Datum ist keine Zahl.
            if found.filter({ $0 == "." || $0 == "," }).count > 1, case .failure(.notANumber) = LabNumber.parse(found) { return [item(.other)] }
            return [item(.number(found))]
        }
        if ["<", ">", "≤", "≥", "<=", ">="].contains(bare) { return [item(.word(bare))] }
        // „30-400“, „128/82“
        for sign in bare where "-–—−/".contains(sign) {
            let halves = bare.split(separator: sign, omittingEmptySubsequences: false).map(String.init)
            guard halves.count == 2, let one = number(halves[0]), let two = number(halves[1]) else { break }
            return sign == "/" ? [item(.pair(one, two))] : [item(.number(one)), item(.dash), item(.number(two))]
        }
        // „82,4kg“, „18,5%“, „88+“
        let figures = bare.prefix { "<≤>≥0123456789.,".contains($0) }, rest = String(bare.dropFirst(figures.count))
        if !rest.isEmpty, let found = number(String(figures)) {
            if let form = unit(rest) { return [item(.number(found)), item(.unit(form))] }
            if marks.contains(rest.lowercased()) || rest == "-" { return [item(.number(found)), item(.mark)] }
        }
        // „09:41“ und Befundnummern
        return [item(bare.contains(where: isFigure) && !bare.contains(where: \.isLetter) ? .other : .word(bare))]
    }

    /// Fügt zusammen, was zusammengehört: „<“ und Zahl, „48,“ und „5“, „30“, „-“ und „400“.
    private static func joined(_ items: [Item]) -> [Item] {
        var merged: [Item] = []
        for var item in items {
            if let text = item.number, let last = merged.last {
                if case .word(let word) = last.kind, let sign = bound(word), !isBounded(text) { item.kind = .number(sign + text); merged.removeLast() }
                else if let before = last.number, last.cell == item.cell, before.hasSuffix(",") || before.hasSuffix(".") || text.hasPrefix(",") || text.hasPrefix(".") {
                    item.kind = .number(before + text); item.isUnclear = true; merged.removeLast()
                } else if last.kind == .dash, last.cell == item.cell, merged.dropLast().last?.number == nil, !isBounded(text) {
                    // „bis 5,0“ und „- 5,0“ ohne Zahl davor.
                    item.kind = .number("≤" + text); merged.removeLast()
                }
            }
            merged.append(item)
        }
        for index in merged.indices {
            guard var text = merged[index].number else { continue }
            while text.hasSuffix(",") || text.hasSuffix(".") { text.removeLast(); merged[index].isUnclear = true }
            merged[index].kind = .number(text)
        }
        // Bereiche. „12 - 30 - 400“ ist ein Wert mit der Markierung „zu niedrig“ und sein Bereich.
        var result: [Item] = [], index = 0
        func isDash(_ at: Int) -> Bool { merged.indices.contains(at) && merged[at].kind == .dash }
        func figure(_ at: Int) -> String? { merged.indices.contains(at) ? merged[at].number : nil }
        while index < merged.count {
            if let one = figure(index), isDash(index + 1), let two = figure(index + 2), !isBounded(two) {
                if isDash(index + 3), figure(index + 4) != nil { result += [merged[index], Item(kind: .mark, cell: merged[index].cell)]; index += 2; continue }
                result.append(range(one, two, cell: merged[index].cell)); index += 3; continue
            }
            // Ein Strich hinter der Zahl ohne zweite Zahl heißt „zu niedrig“.
            result.append(isDash(index) ? Item(kind: .mark, cell: merged[index].cell) : merged[index]); index += 1
        }
        return result
    }

    private static func bound(_ word: String) -> String? {
        switch word {
        case "<", ">", "≤", "≥": return word
        case "<=": return "≤"
        case ">=": return "≥"
        default: return upTo.contains(word.lowercased()) ? "≤" : from.contains(word.lowercased()) ? "≥" : nil
        }
    }
    private static func isBounded(_ text: String) -> Bool { text.first.map { "<≤>≥".contains($0) } == true }

    private static func range(_ one: String, _ two: String, cell: Int) -> Item {
        guard case .success(let low) = LabNumber.parse(one), case .success(let high) = LabNumber.parse(two), low.bound == .exact, high.bound == .exact, low.value < high.value else { return Item(kind: .other, cell: cell) }
        return Item(kind: .range(written(one), written(two)), cell: cell)
    }

    /// Mit Komma, wie es in Lichtstand im Eingabefeld steht. Mehrdeutiges bleibt, wie es gedruckt ist.
    static func written(_ text: String) -> String {
        guard case .success(let number) = LabNumber.parse(text) else { return text }
        return number.bound.sign + LabText.input(number.value, digits: number.digits)
    }

    // MARK: Wert, Einheit und Bereich

    struct Reading: Sendable, Equatable {
        var text = "", lower = "", unit: String?, low = "", high = "", isMarked = false, doubts: [ReportDoubt] = []
    }

    /// `nil`, wenn in der Reihe kein Wert steht. Der Bereich allein ist nie einer.
    static func reading(_ items: [Item], columns: Columns?, nameCell: Int, isPressure: Bool, cells: [Cell]) -> Reading? {
        var reading = Reading()
        reading.isMarked = items.contains { $0.kind == .mark }
        if isPressure { return pressure(items, reading) }

        let numbers = items.indices.filter { items[$0].number != nil }
        let exact = numbers.filter { !isBounded(items[$0].number ?? "") }, bounded = numbers.filter { isBounded(items[$0].number ?? "") }
        var limits: (low: String, high: String)?
        for item in items { if limits == nil, case .range(let low, let high) = item.kind { limits = (low: low, high: high) } }
        let isUnit = { (item: Item) -> Bool in if case .unit = item.kind { true } else { false } }

        let place: Int
        if let first = exact.first {
            place = pick(exact, items, columns, cells) ?? first
            if exact.count > 1, pick(exact, items, columns, cells) == nil { reading.doubts.append(.severalNumbers) }
            if exact.count == 1, let columns, let kind = columns.kind(at: cells[items[first].cell].x), kind == .reference || kind == .earlier, cells.count > 2 { reading.doubts.append(.unclear) }
        } else if let first = bounded.first {
            place = first
            if bounded.count == 1, limits == nil {
                // „mg/l < 5,0“: Hinter der Einheit steht der Bereich, die Zahl davor fehlt.
                if items[..<first].contains(where: { isUnit($0) && $0.cell != nameCell }) { return nil }
                reading.doubts.append(.unclear)
            }
        } else { return nil }

        if limits == nil, let limit = bounded.first(where: { $0 != place }), let text = items[limit].number {
            let bare = written(String(text.dropFirst()))
            limits = "<≤".contains(text.first ?? " ") ? (low: "", high: bare) : (low: bare, high: "")
        }
        reading.text = written(items[place].number ?? "")
        if items[place].isUnclear { reading.doubts.append(.unclear) }
        reading.low = limits?.low ?? ""; reading.high = limits?.high ?? ""
        let after = items[place...].first(where: isUnit) ?? items.first(where: isUnit)
        if case .unit(let form)? = after?.kind { reading.unit = form }
        return reading
    }

    /// Die eine Zahl in der Spalte „Ergebnis“.
    private static func pick(_ numbers: [Int], _ items: [Item], _ columns: Columns?, _ cells: [Cell]) -> Int? {
        guard numbers.count > 1 else { return numbers.first }
        guard let columns else { return nil }
        let under = numbers.filter { columns.kind(at: cells[items[$0].cell].x) == .result }
        return under.count == 1 ? under[0] : nil
    }

    private static func pressure(_ items: [Item], _ start: Reading) -> Reading? {
        var reading = start, pairs: [(String, String)] = []
        for item in items { if case .pair(let upper, let lower) = item.kind { pairs.append((upper, lower)) } }
        // „128 / 82“ in drei Stücken.
        for index in items.indices.dropLast(2) { if items[index + 1].kind == .word("/"), let upper = items[index].number, let lower = items[index + 2].number { pairs.append((upper, lower)) } }
        guard let first = pairs.first else { return nil }
        if pairs.count > 1 { reading.doubts.append(.severalNumbers) }
        reading.text = written(first.0); reading.lower = written(first.1)
        for item in items { if reading.unit == nil, case .unit(let form) = item.kind { reading.unit = form } }
        return reading
    }
}

// MARK: Datum

/// Sucht das Datum der Entnahme oder Messung. Im Zweifel bleibt es leer, heute wird nie angenommen.
enum ReportDates {
    private enum Label: Int { case born, drawn, received, printed }
    /// Mehrere Tage: „03/04/2026“ kann beides sein. Keiner: Den Tag gibt es nicht.
    private struct Stamp { var days: [DayKey], minutes: Int?, label: Label? }

    static func find(_ rows: [ReportRow], today: DayKey) -> (ReportDate?, [ReportSuggestion]) {
        var stamps: [Stamp] = [], waiting: [Label] = []
        for row in rows {
            let (found, labels) = read(row.text)
            var here = found
            // Beschriftung in der Reihe darüber.
            if labels.isEmpty, !here.isEmpty, waiting.count == here.count { for index in here.indices { here[index].label = waiting[index] } }
            // „Untersuchung 12.01.2026 03.02.2026“: Die Überschrift gilt nicht nur für das erste.
            if here.contains(where: { $0.label == nil }) { for index in here.indices where here[index].label != .born { here[index].label = nil } }
            waiting = here.isEmpty ? labels : []
            stamps += here
        }
        let first = DayKey(year: 1950, month: 1, day: 1)
        for index in stamps.indices { stamps[index].days.removeAll { $0 > today || $0 < first } }
        let useful = stamps.filter { $0.label != .born }
        // Ein Geburtsdatum ohne Beschriftung steht oft ein zweites Mal mit da.
        let born = Set(stamps.filter { $0.label == .born }.flatMap(\.days))
        let suggestions = suggested(useful, without: born)
        let drawn = useful.filter { $0.label == .drawn }, days = Set(drawn.flatMap(\.days))
        guard days.count == 1, let day = days.first, drawn.allSatisfy({ $0.days.count == 1 }) else { return (nil, suggestions) }
        // Blut kommt nicht vor der Entnahme an: Dann ist eines von beiden falsch gelesen.
        let later = useful.filter { ($0.label == .received || $0.label == .printed) && $0.days.count == 1 }.flatMap(\.days)
        guard later.allSatisfy({ $0 >= day }) else { return (nil, suggestions) }
        return (ReportDate(day: day, minutes: drawn.compactMap(\.minutes).first), suggestions)
    }

    /// Entnahme vor Eingang vor Ausdruck, zuletzt was ohne Beschriftung dasteht. Jeder Tag nur einmal.
    private static func suggested(_ stamps: [Stamp], without born: Set<DayKey>) -> [ReportSuggestion] {
        var found: [ReportSuggestion] = []
        let groups: [(label: Label?, source: ReportSuggestion.Source?)] = [(.drawn, .drawn), (.received, .received), (.printed, .printed), (nil, nil)]
        for group in groups {
            let days = Set(stamps.filter { $0.label == group.label }.flatMap(\.days)).subtracting(born)
            for day in days.sorted(by: >) where !found.contains(where: { $0.day == day }) { found.append(ReportSuggestion(day: day, source: group.source)) }
        }
        return Array(found.prefix(3))
    }

    private static func label(_ words: [String]) -> Label? {
        words.compactMap { word -> Label? in
            if word.hasPrefix("geb") || ["dob", "birth", "born", "birthdate", "birthday"].contains(word) { return .born }
            if word.contains("entnahme") || word.contains("abnahme") || word.hasPrefix("collect") || drawn.contains(word) { return .drawn }
            if word.contains("eingang") || word.contains("eingegangen") || word == "received" || word.hasPrefix("auftrag") { return .received }
            if printed.contains(word) || word.contains("ausdruck") || word.hasPrefix("gedruckt") || word.hasPrefix("befund") || word.hasPrefix("bericht") { return .printed }
            return nil
        }.min { $0.rawValue < $1.rawValue }
    }
    private static let drawn: Set<String> = ["drawn", "messung", "messdatum", "messzeit", "gemessen", "measured", "measurement", "testdatum", "test", "specimen", "sampled", "probendatum", "untersuchungsdatum"]
    private static let printed: Set<String> = ["datum", "date", "druckdatum", "druck", "printed", "ausgang", "report", "reported"]

    /// Alle Daten einer Reihe mit der Beschriftung davor. `labels`: Beschriftungen, zu denen in der Reihe kein Datum steht.
    private static func read(_ text: String) -> (stamps: [Stamp], labels: [Label]) {
        let found = dates(in: text)
        guard !found.isEmpty else { return ([], text.split(whereSeparator: \.isWhitespace).compactMap { label(ReportNames.words(String($0))) }) }
        var stamps: [Stamp] = [], start = text.startIndex, labels: [Label] = []
        for item in found {
            let before = item.range.lowerBound > start ? label(ReportNames.words(String(text[start..<item.range.lowerBound]))) : nil
            if let before { labels.append(before) }
            stamps.append(Stamp(days: item.days, minutes: minutes(after: text[item.range.upperBound...]), label: before))
            start = item.range.upperBound
        }
        return (stamps, labels)
    }

    private static func dates(in text: String) -> [(range: Range<String.Index>, days: [DayKey])] {
        var found: [(range: Range<String.Index>, days: [DayKey])] = []
        func add(_ range: Range<String.Index>, _ days: [DayKey?]) {
            // Mitten in einer längeren Zahl ist es kein Datum.
            if range.lowerBound > text.startIndex, "0123456789-./".contains(text[text.index(before: range.lowerBound)]) { return }
            guard !found.contains(where: { $0.range.overlaps(range) }) else { return }
            var clear: [DayKey] = []
            for day in days { if let day, !clear.contains(day) { clear.append(day) } }
            found.append((range, clear))
        }
        for match in text.matches(of: #/(\d{4})-(\d{2})-(\d{2})(?!\d)/#) { add(match.range, [day(Int(match.output.1), Int(match.output.2), Int(match.output.3))]) }
        for match in text.matches(of: #/(\d{1,2})\s?\.\s?(\d{1,2})\s?\.\s?(\d{4}|\d{2})(?!\d)/#) { add(match.range, [day(Int(match.output.3), Int(match.output.2), Int(match.output.1))]) }
        for match in text.matches(of: #/(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4}|\d{2})(?!\d)/#) {
            let year = Int(match.output.3), one = Int(match.output.1), two = Int(match.output.2)
            add(match.range, [day(year, two, one), day(year, one, two)])
        }
        for match in text.matches(of: #/(\d{1,2})\.?\s*(\p{L}{3,9})\.?,?\s+(\d{4})(?!\d)/#) {
            guard let number = month(String(match.output.2)) else { continue }
            add(match.range, [day(Int(match.output.3), number, Int(match.output.1))])
        }
        for match in text.matches(of: #/(\p{L}{3,9})\.?\s+(\d{1,2}),?\s+(\d{4})(?!\d)/#) {
            guard let number = month(String(match.output.1)) else { continue }
            add(match.range, [day(Int(match.output.3), number, Int(match.output.2))])
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static let months = ["jan", "feb", "mar", "apr", "mai", "jun", "jul", "aug", "sep", "okt", "nov", "dez"]
    private static let allMonths: Set<String> = ["januar", "janner", "january", "februar", "february", "marz", "march", "april", "may", "juni", "june", "juli", "july", "august", "september", "sept", "oktober", "october", "oct", "november", "dezember", "december", "dec"]
    private static func month(_ name: String) -> Int? {
        let word = ReportNames.fold(name)
        guard months.contains(word) || allMonths.contains(word) else { return nil }
        let short = ["may": "mai", "oct": "okt", "dec": "dez"][String(word.prefix(3))] ?? String(word.prefix(3))
        return months.firstIndex(of: short).map { $0 + 1 }
    }

    /// `nil` bei einem Tag, den es nicht gibt.
    private static func day(_ year: Int?, _ month: Int?, _ day: Int?) -> DayKey? {
        guard var year, let month, let day, (1...12).contains(month), day >= 1 else { return nil }
        if year < 100 { year += 2000 }
        let isLeap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let lengths = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return day <= lengths[month - 1] ? DayKey(year: year, month: month, day: day) : nil
    }

    /// „09:41“ gleich hinter dem Datum, auch „9:41 PM“.
    private static func minutes(after text: Substring) -> Int? {
        guard let match = text.prefixMatch(of: #/[\s,·|]*(?:um\s+)?(\d{1,2}):(\d{2})(?::\d{2})?(?!\d)/#), var hour = Int(match.output.1), let minute = Int(match.output.2), hour < 24, minute < 60 else { return nil }
        let half = text[match.range.upperBound...].trimmingCharacters(in: .whitespaces).prefix(2).lowercased()
        if half == "pm", hour < 12 { hour += 12 } else if half == "am", hour == 12 { hour = 0 }
        return hour * 60 + minute
    }
}
