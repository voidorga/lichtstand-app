import Foundation

/// Eine Reihe aus dem Dokument, von links nach rechts.
struct ReportRow: Sendable {
    struct Cell: Sendable {
        var text: String
        /// Mitte der Zelle, in Tabellen die Nummer der Spalte.
        var x: Double
        var isFaint = false
        /// Linke Kante.
        var left: Double
        /// Höhe der Schrift, in Tabellen unbekannt.
        var height: Double?

        init(text: String, x: Double, isFaint: Bool = false, left: Double? = nil, height: Double? = nil) { self.text = text; self.x = x; self.isFaint = isFaint; self.left = left ?? x; self.height = height }
    }
    var cells: [Cell]
    /// Höhe auf der Seite.
    var y = 0.0
    /// Name und Zahl standen nicht in einer Zeile (`ReportGrid`). `isLoose`: Wie sie zusammengehören, zeigt sonst nichts auf der Seite.
    var isArranged = false, isLoose = false
    /// Aus einer Kachel (`ReportGrid.tiles`): Auch ohne Einheit ist es eine Messung.
    var isTile = false

    init(_ cells: [Cell]) { self.cells = cells }

    var text: String { cells.map(\.text).joined(separator: " ") }
    var isFaint: Bool { cells.indices.contains { cells[$0].isFaint && !isMisreadUnit($0) } }
    /// „49/l“ gleich hinter dem Wert: Dass die Texterkennung hier unsicher war, sagt über die Zeile nichts.
    func isMisreadUnit(_ index: Int) -> Bool {
        // Dieselbe Bedingung wie in `items`: Steht schon eine Einheit da oder davor mehr als der Wert, kann die 4 in „4g/dl“ eine Zahl sein.
        guard index > 1, ReportNames.microgram(cells[index].text) != nil, !cells[..<index].contains(where: { $0.text.contains("/") }) else { return false }
        let words = cells[index - 1].text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first, Self.number(first) != nil else { return false }
        return words.count == 1 || words.count == 2 && Self.mark(words[1].lowercased()) != nil
    }
    /// Dieselbe Reihe, schlecht zu lesen.
    var faded: ReportRow { with(cells.map { Cell(text: $0.text, x: $0.x, isFaint: true, left: $0.left, height: $0.height) }) }
    /// Andere Zellen, sonst gleich.
    func with(_ cells: [Cell]) -> ReportRow { var row = self; row.cells = cells; return row }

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

    /// Dieselben Stücke, als läge das Blatt gerade.
    static func straight(_ pieces: [ReportPiece], margin: Margin? = nil) -> [ReportPiece] {
        let angle = tilt(pieces, margin: margin), cosine = cos(angle), sine = sin(angle)
        return leaned(pieces, by: angle).map { piece in
            ReportPiece(piece.text, left: piece.left * cosine + piece.leftY * sine, leftY: piece.leftY * cosine - piece.left * sine,
                        right: piece.right * cosine + piece.rightY * sine, rightY: piece.rightY * cosine - piece.right * sine, height: piece.height, isFaint: piece.isFaint)
        }
    }

    /// Setzt einzeln erkannte Zeilenstücke zu Reihen zusammen, auch wenn das Blatt schief liegt.
    static func lines(_ pieces: [ReportPiece], margin: Margin? = nil) -> [ReportRow] {
        let angle = tilt(pieces, margin: margin), cosine = cos(angle), sine = sin(angle)
        let placed = leaned(pieces, by: angle).map { piece in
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
            var one = ReportRow(row.map { Cell(text: $0.piece.text, x: ($0.left + $0.right) / 2, isFaint: $0.piece.isFaint, left: $0.left, height: $0.piece.height) })
            one.y = height(row)
            return one
        }
    }

    /// Kurze Stücke meldet die Texterkennung auch auf einem schiefen Blatt genau waagrecht. Ihre Mitte stimmt, die Neigung kommt vom Blatt.
    private static func leaned(_ pieces: [ReportPiece], by angle: Double) -> [ReportPiece] {
        guard angle != 0 else { return pieces }
        return pieces.map { piece in
            guard isLevel(piece) else { return piece }
            let rise: Double = (piece.right - piece.left) / 2 * tan(angle)
            return ReportPiece(piece.text, left: piece.left, leftY: piece.leftY - rise, right: piece.right, rightY: piece.rightY + rise, height: piece.height, isFaint: piece.isFaint)
        }
    }
    /// Bis hierhin ist die gemeldete Neigung nur Rauschen: Auf einem deutlich schiefen Blatt lagen die Enden eines kurzen Stücks um 0,0013 auseinander, in die falsche Richtung.
    private static func isLevel(_ piece: ReportPiece) -> Bool { abs(piece.rightY - piece.leftY) < 0.002 }

    /// Neigung nach den Rändern der Spalten: Auf einem gedrehten Blatt wandern sie von Zeile zu Zeile, auch wenn jedes Stück als waagrecht gemeldet ist.
    struct Margin { let angle: Double, error: Double }
    private struct Edge { let x: Double, angle: Double, error: Double }

    /// Gemessen an Namen und Werten zusammen. Bei einem gedrehten Blatt wandern beide gleich. Schaut die Kamera schräg von unten, laufen die Spalten aufeinander zu,
    /// und nur in der Mitte des Bilds steht die Neigung der Zeilen. Eingerückte Namen verschieben nur die eine Spalte.
    static func margin(_ names: [ReportPiece], _ values: [ReportPiece]) -> Margin? {
        guard let one = edge(column(names), \.left), let two = [edge(column(values), \.left), edge(column(values), \.right)].compactMap({ $0 }).min(by: { $0.error < $1.error }) else { return nil }
        let apart: Double = two.x - one.x, off: Double = two.angle - one.angle
        guard abs(apart) > 0.15 else { return Margin(angle: (one.angle + two.angle) / 2, error: max(one.error, two.error) + abs(off) / 2) }
        // Die Spalten streuen unabhängig voneinander.
        let share: Double = (0.5 - one.x) / apart, first: Double = (1 - share) * one.error, second: Double = share * two.error
        return Margin(angle: one.angle + share * off, error: (first * first + second * second).squareRoot() + 0.15 * abs(off))
    }

    /// Die linke von mehreren Spalten.
    private static func column(_ pieces: [ReportPiece]) -> [ReportPiece] {
        var columns: [[ReportPiece]] = []
        for piece in pieces.sorted(by: { $0.left < $1.left }) {
            if let last = columns.last?.last, piece.left - last.left < 0.05 { columns[columns.count - 1].append(piece) } else { columns.append([piece]) }
        }
        return columns.first { $0.count > 2 } ?? []
    }

    private static func edge(_ pieces: [ReportPiece], _ side: KeyPath<ReportPiece, Double>) -> Edge? {
        func y(_ piece: ReportPiece) -> Double { (piece.leftY + piece.rightY) / 2 }
        guard pieces.count > 2, let top = pieces.map(y).min(), let bottom = pieces.map(y).max(), bottom - top > 0.03 else { return nil }
        let height: Double = bottom - top
        var slopes: [Double] = []
        for one in pieces {
            for two in pieces where y(two) - y(one) > height / 3 {
                let slope: Double = (two[keyPath: side] - one[keyPath: side]) / (y(two) - y(one))
                if abs(slope) < 0.35 { slopes.append(slope) }
            }
        }
        guard slopes.count > 2 else { return nil }
        let middle: Double = slopes.sorted()[slopes.count / 2], spread: Double = slopes.map { abs($0 - middle) }.sorted()[slopes.count / 2]
        let x: Double = pieces.map { $0[keyPath: side] }.reduce(0, +) / Double(pieces.count)
        return Edge(x: x, angle: -atan(middle), error: 0.004 + 0.004 / height + spread)
    }

    /// Neigung des Blatts. Zeigen die Ränder deutlich etwas anderes als die Stücke selbst, gelten die Ränder, wenn dabei auch genug auf einer Höhe liegt:
    /// Auf einem schrägen Foto passen die Zeilen um eine verschoben oft fast genauso gut.
    static func tilt(_ pieces: [ReportPiece], margin: Margin?) -> Double {
        let angle = tilt(pieces)
        guard let margin, margin.error < 0.045, abs(margin.angle - angle) > 0.012 else { return angle }
        var best = (angle: margin.angle, score: evenness(pieces, at: margin.angle))
        for step in -5...5 where step != 0 {
            let near: Double = margin.angle + Double(step) * 0.002, score = evenness(pieces, at: near)
            if score > 1.02 * best.score { best = (angle: near, score: score) }
        }
        return best.score > 0.6 * evenness(pieces, at: angle) ? best.angle : angle
    }

    /// Lange Zeilen, die deutlich anders geneigt sind als `angle`: Das Blatt ist gewellt oder von der Seite fotografiert.
    static func isWarped(_ pieces: [ReportPiece], from angle: Double, limit: Double) -> Bool {
        pieces.contains { piece in piece.right - piece.left > 0.3 && abs(atan2(piece.rightY - piece.leftY, piece.right - piece.left) - angle) > limit }
    }

    /// Neigung des Blatts nach den Stücken selbst: der Winkel, bei dem die meisten Stücke nebeneinander auf einer Höhe liegen. Zur Wahl stehen nur die Winkel der längsten Stücke und null.
    /// Eine einzelne schiefe Zeile auf einem geraden Blatt ändert so nichts. Liegt nirgends etwas nebeneinander, zählt der mittlere Winkel.
    static func tilt(_ pieces: [ReportPiece]) -> Double {
        var long: [(angle: Double, width: Double)] = [], total = 0.0
        for piece in pieces {
            let width: Double = piece.right - piece.left, rise: Double = piece.rightY - piece.leftY
            guard width > piece.height * 3 else { continue }
            long.append((angle: isLevel(piece) ? 0 : atan2(rise, width), width: width)); total += width
        }
        let measured = long.filter { $0.angle != 0 }.sorted { $0.width > $1.width }.prefix(12)
        guard !measured.isEmpty else { return 0 }
        var best = (angle: 0.0, score: evenness(pieces, at: 0))
        for item in measured {
            let score = evenness(pieces, at: item.angle)
            // Null gilt, solange nichts deutlich besser passt.
            if score > best.score * (best.angle == 0 ? 1.05 : 1.001) { best = (angle: item.angle, score: score) }
        }
        if best.score > 0 { return best.angle }
        var sum = 0.0
        for item in long.sorted(by: { $0.angle < $1.angle }) { sum += item.width; if sum >= total / 2 { return item.angle } }
        return 0
    }

    /// Wie gut die Stücke nebeneinander auf einer Höhe liegen, wenn das Blatt um `angle` geneigt ist. Es zählt nur ihre Mitte, die misst die Texterkennung immer richtig.
    private static func evenness(_ pieces: [ReportPiece], at angle: Double) -> Double {
        let cosine = cos(angle), sine = sin(angle)
        let heights = pieces.map { piece -> Double in
            let x: Double = (piece.left + piece.right) / 2, y: Double = (piece.leftY + piece.rightY) / 2
            return y * cosine - x * sine
        }
        var score = 0.0
        for one in pieces.indices {
            for two in pieces.indices where pieces[two].left > pieces[one].right {
                let slack: Double = 0.3 * min(pieces[one].height, pieces[two].height), off: Double = abs(heights[one] - heights[two])
                if off < slack { score += 1 - off / slack }
            }
        }
        return score
    }

    /// Kein Stück zeigt eine Neigung, aber bei einem anderen Winkel lägen viel mehr davon auf einer Höhe: Dann ist nicht sicher, welche Zahl zu welchem Namen gehört.
    static func isAskew(_ pieces: [ReportPiece]) -> Bool {
        guard pieces.count > 5, pieces.allSatisfy(isLevel) else { return false }
        let limit: Double = 1.5 * evenness(pieces, at: 0) + 2
        for step in 3...15 {
            let angle: Double = Double(step) / 100
            if evenness(pieces, at: angle) > limit || evenness(pieces, at: -angle) > limit { return true }
        }
        return false
    }

    // MARK: Spalten

    /// Was in den Spalten steht, aus der Kopfzeile der Tabelle.
    struct Columns: Sendable {
        enum Kind: Sendable { case result, reference, earlier, change, goal, other }
        let all: [(kind: Kind, x: Double)]
        func kind(at x: Double) -> Kind? { all.min { abs($0.x - x) < abs($1.x - x) }?.kind }
    }

    private static let resultWords: Set<String> = Set(["ergebnis", "ergebnisse", "wert", "resultat", "messwert", "result", "results", "value", "aktuell", "istwert", "heute", "jetzt", "neu", "current", "today", "now"].map(ReportNames.fold))
    private static let firstWords: Set<String> = ["erste", "start", "anfang", "first"]
    private static let otherWords: Set<String> = Set(["einheit", "einheiten", "unit", "units", "untersuchung", "untersuchungen", "parameter", "analyse", "analyt", "test", "bezeichnung", "messung", "name", "material", "flag", "kommentar", "korperzusammensetzung"].map(ReportNames.fold))

    /// `nil`, wenn es keine Kopfzeile ist. „Vorwert 12.01.26“ gehört dazu, dann müssen aber drei Spalten bekannt sein.
    var columns: Columns? {
        guard cells.count > 1 else { return nil }
        let isDated = text.contains(where: \.isNumber), bare = isDated ? cells.map { ReportDates.without($0.text) } : cells.map(\.text)
        guard !bare.contains(where: { $0.contains(where: \.isNumber) }) else { return nil }
        if isDated, let dated = datedColumns(bare) { return dated }
        var all = zip(cells, bare).map { cell, text in (kind: Self.kind(ReportNames.words(text)), x: cell.x) }
        // „Erste Messung | Letzte Messung“: Hier ist die letzte die jetzige.
        let first = bare.indices.filter { ReportNames.words(bare[$0]).contains(where: Self.firstWords.contains) }, last = bare.indices.filter { ReportNames.words(bare[$0]).contains { $0.hasPrefix("letzt") || $0 == "last" } }
        if first.count == 1, last.count == 1, !all.contains(where: { $0.kind == .result }) { all[first[0]].kind = .earlier; all[last[0]].kind = .result }
        // „Ergebnis | Einheit | 12.01.2026“: Neben dem Ergebnis steht unter einem bloßen Datum die Messung von damals.
        if isDated, all.contains(where: { $0.kind == .result }) {
            for index in all.indices where all[index].kind == nil && ReportNames.words(bare[index]).isEmpty && !ReportDates.days(in: cells[index].text).isEmpty { all[index].kind = .earlier }
        }
        guard all.contains(where: { $0.kind == .result }), all.filter({ $0.kind != nil }).count > (isDated ? 2 : 1) else { return nil }
        return Columns(all: all.map { (kind: $0.kind ?? .other, x: $0.x) })
    }

    /// Mehrere Messungen nebeneinander, darüber nur ihr Tag: Die neueste ist das Ergebnis.
    private func datedColumns(_ bare: [String]) -> Columns? {
        let days = zip(cells, bare).map { cell, text in ReportNames.words(text).isEmpty ? ReportDates.days(in: cell.text) : [] }
        guard days.filter({ !$0.isEmpty }).count > 1, days.allSatisfy({ $0.count < 2 }), let last = days.compactMap(\.first).max(), days.filter({ $0.first == last }).count == 1 else { return nil }
        return Columns(all: cells.indices.map { index in (kind: days[index].first.map { $0 == last ? .result : .earlier } ?? Self.kind(ReportNames.words(bare[index])) ?? .other, x: cells[index].x) })
    }

    private static func kind(_ words: [String]) -> Columns.Kind? {
        if words.contains(where: ReportLayout.isChange) { return .change }
        if words.contains(where: { $0.hasPrefix("vor") || $0 == "previous" || $0.hasPrefix("letzt") }) { return .earlier }
        if words.contains(where: { $0.hasPrefix("ref") || $0.hasPrefix("norm") || $0.hasSuffix("bereich") || $0 == "range" || $0 == "sollwert" }) { return .reference }
        if words.contains(where: ReportLayout.isGoal) { return .goal }
        if words.contains(where: { resultWords.contains($0) }) { return .result }
        return words.contains(where: { otherWords.contains($0) }) ? .other : nil
    }

    // MARK: Wörter und Zahlen

    struct Token: Sendable { let text: String, cell: Int }
    var tokens: [Token] {
        cells.enumerated().flatMap { index, cell in cell.text.split(whereSeparator: \.isWhitespace).map { Token(text: String($0), cell: index) } }
    }

    /// Wie das Labor einen Wert auszeichnet. Ein Stern kann auch eine Fußnote sein.
    enum Mark: Sendable, Equatable { case high, low, other }

    struct Item: Sendable, Equatable {
        enum Kind: Sendable, Equatable { case number(String), range(String, String), pair(String, String), unit(String), dash, upTo, mark(Mark), word(String), other }
        var kind: Kind
        let cell: Int
        var isUnclear = false
        var number: String? { if case .number(let text) = kind { text } else { nil } }
        var unit: String? { if case .unit(let form) = kind { form } else { nil } }
        var isMeasure: Bool { switch kind { case .number, .range, .unit: true; default: false } }
    }

    private static let dashes: Set<String> = ["-", "–", "—", "−", "‐", "~"], until: Set<String> = ["bis", "to"]
    private static let highMarks: Set<String> = ["+", "++", "+++", "h", "hh", "↑", "▲", "hoch", "high", "(+)", "+)"]
    private static let lowMarks: Set<String> = ["--", "l", "ll", "↓", "▼", "niedrig", "low", "(-)", "-)"]
    private static func mark(_ text: String) -> Mark? { highMarks.contains(text) ? .high : lowMarks.contains(text) ? .low : ["*", "**", "!"].contains(text) ? .other : wrapped(text) }
    /// „(H)“, „*H“, „*+“, „(*)“
    private static func wrapped(_ text: String) -> Mark? {
        let core = text.filter { !"()[]*".contains($0) }
        guard core != text else { return nil }
        return highMarks.contains(core) ? .high : lowMarks.contains(core) || core == "-" ? .low : core.isEmpty && text.contains("*") ? .other : nil
    }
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
            // Direkt hinter dem Wert ist „49/l“ die Einheit. In „3,5 - 4g/l“ ist die 4 eine Grenze.
            if let last = items.last, last.number != nil || isMark(last), !items.contains(where: { $0.unit != nil }), items.contains(where: { $0.number != nil }), let form = ReportNames.microgram(token.text), units.contains(form) {
                items.append(Item(kind: .unit(form), cell: cell)); index += 1; continue
            }
            index += 1
            items += single(token, unit: unit, isFirst: !items.contains { $0.number != nil })
        }
        // „48,2 L | %“: Steht gleich dahinter die Einheit, heißt „L“ zu niedrig und nicht Liter.
        for index in items.indices.dropLast() where items[index].unit == "l" {
            if let next = items[index + 1].unit, next != "l" { items[index].kind = .mark(.low) }
        }
        return joined(items)
    }

    private static func isMark(_ item: Item) -> Bool { if case .mark = item.kind { true } else { false } }

    private static func single(_ token: Token, unit: (String) -> String?, isFirst: Bool) -> [Item] {
        let cell = token.cell, bare = token.text.trimmingCharacters(in: CharacterSet(charactersIn: "()[]{};:"))
        func item(_ kind: Item.Kind) -> Item { Item(kind: kind, cell: cell) }
        if let mark = mark(token.text.lowercased()) { return [item(.mark(mark))] }
        if until.contains(token.text.lowercased()) { return [item(.upTo)] }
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
            if let mark = rest == "-" ? Mark.low : mark(rest.lowercased()) { return [item(.number(found)), item(.mark(mark))] }
        }
        // „↑128“ und „+128“. Mit Plus kann es auch eine Veränderung sein, hinter dem Wert („82,4 kg +1,2 kg“) ist es sicher keiner.
        if isFirst, let sign = bare.first, "+*↑▲↓▼".contains(sign), let mark = mark(String(sign)), let found = number(String(bare.dropFirst())) {
            var figure = item(.number(found))
            figure.isUnclear = sign == "+"
            return [item(.mark(mark)), figure]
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
                } else if last.kind == .dash || last.kind == .upTo, last.cell == item.cell, merged.dropLast().last?.number == nil, !isBounded(text) {
                    // „bis 5,0“ und „1,2 mg/l - 5,0“ sind Grenzen. „Ferritin – 88“ ist ein Gedankenstrich.
                    if last.kind == .upTo || merged.dropLast().contains(where: \.isMeasure) { item.kind = .number("≤" + text) }
                    merged.removeLast()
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
        func isDash(_ at: Int) -> Bool { merged.indices.contains(at) && (merged[at].kind == .dash || merged[at].kind == .upTo) }
        func figure(_ at: Int) -> String? { merged.indices.contains(at) ? merged[at].number : nil }
        while index < merged.count {
            if let one = figure(index), isDash(index + 1), let two = figure(index + 2), !isBounded(two) {
                if isDash(index + 3), figure(index + 4) != nil { result += [merged[index], Item(kind: .mark(.low), cell: merged[index].cell)]; index += 2; continue }
                result.append(range(one, two, cell: merged[index].cell)); index += 3; continue
            }
            // Ein Strich hinter der Zahl ohne zweite Zahl heißt „zu niedrig“.
            result.append(isDash(index) ? Item(kind: merged[index].kind == .dash ? .mark(.low) : .other, cell: merged[index].cell) : merged[index]); index += 1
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

    struct Candidate: Sendable, Equatable { let text: String, unit: String? }

    struct Reading: Sendable, Equatable {
        var text = "", lower = "", unit: String?, low = "", high = "", isHigh = false, isLow = false, doubts: [ReportDoubt] = []
        /// Alle genauen Zahlen der Reihe, aus denen Apples Modell wählen darf.
        var candidates: [Candidate] = []
    }

    /// `nil`, wenn in der Reihe kein Wert steht. Der Bereich allein ist nie einer.
    /// `isSame`: Zwei Zahlen mit ihren Einheiten meinen dasselbe, etwa HbA1c in % und mmol/mol.
    static func reading(_ items: [Item], columns: Columns?, nameCell: Int, isPressure: Bool, cells: [Cell], isSame: (Item, Item, Item, Item) -> Bool = { _, _, _, _ in false }) -> Reading? {
        var reading = Reading()
        reading.isHigh = items.contains { $0.kind == .mark(.high) }; reading.isLow = items.contains { $0.kind == .mark(.low) }
        if isPressure { return pressure(items, reading) }

        let numbers = items.indices.filter { items[$0].number != nil }
        var limits: (low: String, high: String)?
        for item in items { if limits == nil, case .range(let low, let high) = item.kind { limits = (low: low, high: high) } }
        func kind(_ index: Int) -> Columns.Kind? { columns?.kind(at: cells[items[index].cell].x) }
        func isBound(_ index: Int) -> Bool { isBounded(items[index].number ?? "") }

        // Was in der Spalte „Ergebnis“ steht, sonst alles.
        let under = numbers.filter { kind($0) == .result }, pool = under.isEmpty ? numbers : under
        guard var place = pool.first else { return nil }
        if isBound(place), under.isEmpty, items[..<place].contains(where: { $0.unit != nil && $0.cell != nameCell }) {
            // „mg/l < 5,0“: Hinter der Einheit steht der Bereich, die Zahl davor fehlt.
            if let exact = pool.first(where: { !isBound($0) }) { place = exact } else if pool.count == 1, limits == nil { return nil }
        }
        // Dieselbe Messung in einer zweiten Einheit.
        func isTwin(_ index: Int) -> Bool {
            guard index != place, items.indices.contains(place + 1), items.indices.contains(index + 1) else { return false }
            return isSame(items[place], items[place + 1], items[index], items[index + 1])
        }
        let others = pool.filter { $0 != place && !isTwin($0) }
        // Eine einzelne Schranke hinter der Einheit oder in ihrer Spalte ist der Bereich. Alles andere könnte auch der Wert sein.
        var isRange = false
        if others.count == 1, limits == nil, isBound(others[0]), others[0] > place { isRange = kind(others[0]) == .reference || items[..<others[0]].contains { $0.unit != nil } }
        if !others.isEmpty, !isRange { reading.doubts.append(.severalNumbers) }
        else if under.isEmpty, cells.count > 2, let kind = kind(place), kind == .reference || kind == .earlier { reading.doubts.append(.unclear) }
        else if under.isEmpty, numbers.count == 1, isBound(place), limits == nil { reading.doubts.append(.unclear) }
        // „TSH | mU/l | 4,0“: Die einzige Zahl steht dort, wo sonst der Bereich steht.
        else if columns == nil, numbers.count == 1, limits == nil, items[..<place].contains(where: { $0.unit != nil && $0.cell != nameCell }) { reading.doubts.append(.unclear) }

        func isLimit(_ index: Int) -> Bool {
            guard index != place, isBound(index) else { return false }
            return switch kind(index) { case .reference: true; case .earlier, .result, .change, .goal: false; case .other, nil: index > place }
        }
        if limits == nil, let limit = isRange ? others[0] : numbers.first(where: isLimit), let text = items[limit].number {
            let bare = written(String(text.dropFirst()))
            limits = "<≤".contains(text.first ?? " ") ? (low: "", high: bare) : (low: bare, high: "")
        }
        let printed = items[place].number ?? ""
        // „03“ hat sein Komma verloren. Als 3 geschrieben fiele das nicht mehr auf.
        reading.text = ReportComma.isLost(printed) ? printed : written(printed)
        if items[place].isUnclear, !reading.doubts.contains(.unclear) { reading.doubts.append(.unclear) }
        reading.low = limits?.low ?? ""; reading.high = limits?.high ?? ""
        reading.unit = items[place...].compactMap(\.unit).first ?? items.compactMap(\.unit).first
        return reading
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
    /// `other`: die letzte oder nächste Messung, nicht diese.
    private enum Label { case born, drawn, received, printed, other }
    /// Mehrere Tage: „03/04/2026“ kann beides sein. Keiner: Den Tag gibt es nicht.
    private struct Stamp { var days: [DayKey], minutes: Int?, label: Label? }

    static func find(_ rows: [ReportRow], today: DayKey) -> (ReportDate?, [ReportSuggestion]) {
        var stamps: [Stamp] = [], waiting: [Label] = []
        for row in rows {
            let (found, labels) = read(row.cells.map(\.text).joined(separator: " | "))
            var here = found
            // Beschriftung in der Reihe darüber.
            if labels?.isEmpty == true, !here.isEmpty, waiting.count == here.count { for index in here.indices { here[index].label = waiting[index] } }
            // „Untersuchung 12.01.2026 03.02.2026“: Die Überschrift gilt nicht nur für das erste.
            if here.contains(where: { $0.label == nil }) { for index in here.indices where here[index].label != .born && here[index].label != .other { here[index].label = nil } }
            waiting = here.isEmpty ? labels ?? [] : []
            stamps += here
        }
        let first = DayKey(year: 1950, month: 1, day: 1)
        for index in stamps.indices { stamps[index].days.removeAll { $0 > today || $0 < first } }
        let useful = stamps.filter { $0.label != .born && $0.label != .other }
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

    // MARK: Beschriftung

    private struct Word { let text: String, label: Label?, isGeneric: Bool, isGlue: Bool, isSeparated: Bool }

    private static let drawn: Set<String> = ["drawn", "messung", "messdatum", "messzeit", "gemessen", "messwerte", "measured", "measurement", "testdatum", "testzeit", "test", "specimen", "sampled", "probendatum", "probenahme", "probennahme", "untersuchungsdatum"]
    private static let printed: Set<String> = ["datum", "date", "druckdatum", "druck", "printed", "ausgang", "report", "reported"]
    private static let born: Set<String> = ["dob", "birth", "born", "birthdate", "birthday"]
    private static let apart: [String] = ["letzt", "nachst", "vorherig", "vorig", "vorbefund", "vorwert", "fruher", "last", "next", "previous", "prior"]
    /// Darf zwischen Beschriftung und Datum stehen.
    private static let glue: Set<String> = Set("am vom der des den die of on at the zeit uhrzeit time uhr zeitpunkt tag probe proben blut blood sample material und and mo di mi do fr sa so mon tue wed thu fri sat sun montag dienstag mittwoch donnerstag freitag samstag sonntag monday tuesday wednesday thursday friday saturday sunday pm".split(separator: " ").map(String.init))

    private static func label(_ word: String) -> Label? {
        if word.hasPrefix("geb") || born.contains(word) { return .born }
        if apart.contains(where: { word.hasPrefix($0) }) { return .other }
        if word.contains("entnahme") || word.contains("abnahme") && !word.contains("gewicht") || word.hasPrefix("collect") || drawn.contains(word) { return .drawn }
        if word.contains("eingang") || word.contains("eingegangen") || word == "received" || word.hasPrefix("auftrag") { return .received }
        if printed.contains(word) || word.contains("ausdruck") || word.hasPrefix("gedruckt") || word.hasPrefix("befund") || word.hasPrefix("bericht") { return .printed }
        return nil
    }

    private static func words(_ text: String) -> [Word] {
        var words: [Word] = [], current = "", isSeparated = false, spaces = 0
        func close() {
            guard !current.isEmpty else { return }
            let isGeneric = current == "datum" || current == "date"
            words.append(Word(text: current, label: label(current), isGeneric: isGeneric, isGlue: isGeneric || glue.contains(current) || current.count <= 2 && current.allSatisfy(\.isNumber), isSeparated: isSeparated))
            current = ""; isSeparated = false
        }
        for character in ReportNames.fold(text) {
            if character.isLetter || character.isNumber { current.append(character); spaces = 0; continue }
            close()
            spaces = character.isWhitespace ? spaces + 1 : 0
            if spaces > 1 || ":;,|/·•()".contains(character) { isSeparated = true }
        }
        close()
        return words
    }

    /// Was unmittelbar vor `index` steht und zum selben Ausdruck gehört, höchstens zwei Wörter davor.
    private static func partner(of index: Int, in words: [Word]) -> Int? {
        var at = index
        while at > 0, index - at < 2, !words[at].isSeparated {
            at -= 1
            if words[at].label != nil, !words[at].isGeneric { return at }
        }
        return nil
    }

    /// Beschriftung eines Datums: die letzte davor. Im Zweifel keine.
    private static func label(before text: String) -> Label? {
        let words = words(text)
        guard var index = words.lastIndex(where: { $0.label != nil }), var label = words[index].label else { return nil }
        // „Bitte zur Entnahme nüchtern erscheinen“ und „Entnahme: unbekannt“.
        if label != .born, label != .other, !words[(index + 1)...].allSatisfy(\.isGlue) { return nil }
        // „Entnahme Datum“
        if words[index].isGeneric, let before = partner(of: index, in: words), let better = words[before].label { index = before; label = better }
        // „letzte Messung“, „Ausdruck der Messung“
        if let before = partner(of: index, in: words), let other = words[before].label, other != label {
            if other == .other { return .other }
            if label == .drawn { return nil }
        }
        return label
    }

    /// Beschriftungen einer Reihe, in der sonst nichts steht: „Entnahme Eingang Ausdruck“.
    private static func labels(_ text: String) -> [Label] {
        let words = words(text)
        guard words.allSatisfy({ $0.label != nil || $0.isGlue }) else { return [] }
        var labels: [Label] = []
        for index in words.indices {
            guard let label = words[index].label else { continue }
            if words[index].isGeneric {
                let next = words.indices.first { $0 > index && words[$0].label != nil }
                if partner(of: index, in: words) != nil || next.map({ partner(of: $0, in: words) == nil && !words[(index + 1)...$0].contains(where: \.isSeparated) }) == true { continue }
            }
            if let before = partner(of: index, in: words), words[before].label == .other { continue }
            labels.append(label)
        }
        return labels
    }

    /// Alle Daten einer Reihe mit der Beschriftung davor. `labels`: Beschriftungen, zu denen in der Reihe kein Datum steht.
    private static func read(_ text: String) -> (stamps: [Stamp], labels: [Label]?) {
        let found = dates(in: text)
        guard !found.isEmpty else { return ([], labels(text)) }
        var stamps: [Stamp] = [], start = text.startIndex
        for item in found {
            let before = item.range.lowerBound > start ? label(before: String(text[start..<item.range.lowerBound])) : nil
            stamps.append(Stamp(days: item.days, minutes: minutes(after: text[item.range.upperBound...]), label: before))
            start = item.range.upperBound
        }
        // Nur unter einer Reihe aus lauter Daten gilt die Beschriftung darüber.
        return (stamps, words(without(text)).allSatisfy { $0.isGlue && !$0.isGeneric } ? [] : nil)
    }

    /// Der Text ohne Daten und Uhrzeiten, auch ohne „12.01.“.
    static func without(_ text: String) -> String {
        var rest = text
        for item in dates(in: text).reversed() { rest.replaceSubrange(item.range, with: " ") }
        return rest.replacing(#/\d{1,2}:\d{2}(?::\d{2})?|\d{1,2}\.\d{1,2}\.(?!\d)/#, with: " ")
    }

    /// Jeder eindeutige Tag im Text. Leer, wenn einer davon zweierlei heißen kann.
    static func days(in text: String) -> [DayKey] {
        let found = dates(in: text)
        return found.allSatisfy { $0.days.count == 1 } ? found.compactMap(\.days.first) : []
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
