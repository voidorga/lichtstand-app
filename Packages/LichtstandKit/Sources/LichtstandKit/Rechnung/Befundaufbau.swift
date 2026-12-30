import Foundation

// Was die Lage auf der Seite über eine Zahl sagt: Abschnitt, Spalte, Kachel. Und was zusammen bei einem Menschen stimmen kann.

/// Warum eine Zeile nicht als Wert auf der Prüfseite steht.
public enum ReportReason: Hashable, Sendable {
    /// Der Name steht in keiner Liste.
    case unknown
    /// So gibt Lichtstand diesen Wert nicht an, oder die Einheit fehlt.
    case unit
    case sample
    /// Nur ein Arm, ein Bein oder der Rumpf.
    case segment
    case goal, change, earlier
    /// So kann es bei einem Menschen nicht stimmen.
    case impossible
    /// Steht im Dokument schon eindeutiger, etwa im Verlauf darunter.
    case repeated
    /// Eine bekannte Größe, für die Lichtstand keinen Platz hat.
    case notKept
}

/// Welche Werte aus demselben Dokument einander widersprechen.
public enum ReportConflict: Hashable, Sendable { case fat, lean, muscle, water, bone, bmi, ffmi, protein, basalRate }

enum ReportLayout {
    enum Topic: Sendable { case segment, goal, change }

    // MARK: Wörter

    private static func folded(_ words: String) -> Set<String> { Set(words.split(separator: " ").map { ReportNames.fold(String($0)) }) }
    private static let limbs = folded("arm arme bein beine rumpf torso oberkörper kopf links rechts arm arms leg legs trunk head left right android gynoid")
    private static let goalStarts = ["ziel", "ideal", "soll", "wunsch", "target", "goal", "optimal", "empfohl", "recommend", "normalgewicht"]
    private static let changeWords = folded("differenz diff delta change changes trend verlust loss gain")
    private static let earlierStarts = ["vorher", "vorwert", "vorig", "vorherig", "letzt", "zuletzt", "previous", "fruher"]
    private static let status = folded("normal standard hoch niedrig gut sehr erhöht optimal unter über high low under over good fair poor h l")
    private static let wholeEnds = ["analyse", "analysis", "zusammensetzung", "composition", "ubersicht", "overview", "messung", "messwerte", "korperwerte", "laborwerte", "ergebnis", "ergebnisse", "results", "parameter", "ganzkorper", "gesamtkorper"]
    static let totals = folded("gesamt total whole ganzkörper aktuell heute current")
    /// Gemessen, aber ohne Platz in Lichtstand. Gehen nicht an Apples Modell, es würde sie einem ähnlichen Wert zuschlagen.
    private static let extraStarts = ["fettmasse", "korperfettmasse", "bodyfatmass", "fatmass", "fettfreiemasseindex", "fatfreemassindex", "ffmi", "fettmasseindex", "fatmassindex", "fmi", "softleanmass", "muskelprotein", "muscleprotein", "biologischesalter", "biologicalage", "weichteil", "weichmager", "protein", "mineral", "knochenmineral",
                                      "bmc", "bmd", "icw", "ecw", "intrazellul", "extrazellul", "intracellular", "extracellular", "subkutan", "unterhautfett", "subcutaneous", "grundumsatz", "ruheumsatz", "bmr", "basalmetabolic", "stoffwechselalter", "metabol",
                                      "phasenwinkel", "phaseangle", "korpertyp", "taillehuft", "waisthip", "whr", "smi", "skelettmuskelindex", "skeletalmuscleindex", "korpergrosse", "grosse", "height", "impedan", "resistan", "reaktan", "reactan", "inbodyscore", "korperalter", "bodyage", "obesitydegree", "totalmass", "gesamtmasse"]
    private static let fatMass: Set<String> = ["fettmasse", "korperfettmasse", "bodyfatmass", "fatmass", "fettmassefm", "fatmassfm"], heights: Set<String> = ["grosse", "korpergrosse", "height"]

    static func isExtra(_ words: [String]) -> Bool { let name = words.joined(); return extraStarts.contains { name.hasPrefix($0) } }
    static func isFatMass(_ words: [String]) -> Bool { fatMass.contains(words.joined()) }
    static func isHeight(_ words: [String]) -> Bool { heights.contains(words.joined()) }
    static func isAdjusted(_ words: [String]) -> Bool { words.contains { word in ["normiert", "normalis", "normaliz", "adjust", "korrigiert"].contains { word.hasPrefix($0) } } }
    static func isStatus(_ words: [String]) -> Bool { !words.isEmpty && words.allSatisfy(status.contains) }
    static func isEarlier(_ words: [String]) -> Bool { words.contains { word in earlierStarts.contains { word.hasPrefix($0) } } }

    /// Worum es in einem Namen oder einer Überschrift geht. `nil`: um den ganzen Körper und um jetzt.
    static func topic(_ words: [String]) -> Topic? {
        if words.contains(where: isChange) { return .change }
        let isSteered = words.contains("control") && words.contains { ["weight", "fat", "muscle"].contains($0) }
        if isSteered || words.contains(where: isGoal) { return .goal }
        return words.contains(where: isLimb) ? .segment : nil
    }
    static func isChange(_ word: String) -> Bool { word.contains("veranderung") || word.contains("anderung") || changeWords.contains(word) }
    static func isGoal(_ word: String) -> Bool { word != "sollwert" && goalStarts.contains { word.hasPrefix($0) } || ["gewichtskontrolle", "fettkontrolle", "muskelkontrolle"].contains(word) }
    static func isLimb(_ word: String) -> Bool { limbs.contains(word) || word.hasPrefix("segment") || word.hasPrefix("linke") || word.hasPrefix("rechte") }

    /// Ab hier geht es wieder um den ganzen Körper.
    static func isWhole(_ words: [String]) -> Bool { ReportNames.isBloodHeading(words) || words.contains { word in wholeEnds.contains { word.hasSuffix($0) } } }

    static func reason(_ topic: Topic) -> ReportReason { switch topic { case .segment: .segment; case .goal: .goal; case .change: .change } }

    // MARK: Was möglich ist

    /// Enger als beim Eintippen: Auf einem Ausdruck ist „0,6 kg Knochenmasse“ fast immer eine Veränderung oder ein Körperteil. Von Hand geht beides weiterhin.
    static func limits(_ kind: BodyKind, unit: String) -> ClosedRange<Double> {
        switch kind {
        case .weight: 25...300
        case .bodyFat: 3...65
        case .leanMass: 15...150
        case .muscleMass: unit == "%" ? 15...90 : 8...110
        case .bodyWater: unit == "l" ? 10...90 : 25...80
        case .boneMass: 1...7
        case .visceralFat: unit == "cm²" ? 5...500 : 1...60
        case .waist: 40...220
        case .bmi: 10...80
        case .ffmi: 9...40
        case .muscleProtein: 3...35
        case .basalRate: 600...5000
        case .bloodPressure, .bloodGlucose: kind.limits(in: unit)
        }
    }
    /// Arme, Beine und Rumpf bekommen auf manchen Bögen eigene Werte.
    static func isDivisible(_ target: ReportTarget) -> Bool {
        switch target { case .body(.bodyFat), .body(.leanMass), .body(.muscleMass), .body(.bodyWater), .body(.boneMass): true; default: false }
    }

    // MARK: Werte gegeneinander

    /// Alles in kg, l, cm und %. Was fehlt, wird nicht geprüft.
    struct Body: Sendable { var weight, fat, fatMass, lean, muscle, musclePart, water, waterPart, bone, bmi, height, ffmi, protein, basalRate: Double? }

    /// Die Spannen lassen Platz für Rundung und dafür, dass die Hersteller Muskeln, Magermasse und Wasser verschieden abgrenzen.
    static func conflicts(_ body: Body) -> [(conflict: ReportConflict, kinds: Set<BodyKind>)] {
        var found: [(conflict: ReportConflict, kinds: Set<BodyKind>)] = []
        /// Magermasse nach Abzug des Fetts. Manche zählen die Knochen nicht mit.
        func isOff(_ rest: Double, _ lean: Double, _ weight: Double) -> Bool { rest - lean < -0.015 * weight || rest - lean > 0.06 * weight }
        if let weight = body.weight {
            if let fat = body.fat, let mass = body.fatMass, abs(mass - weight * fat / 100) > 0.012 * weight { found.append((.fat, [.weight, .bodyFat])) }
            if let mass = body.fatMass, mass > 0.7 * weight { found.append((.fat, [.weight])) }
            if let lean = body.lean {
                if lean > weight { found.append((.lean, [.weight, .leanMass])) }
                else if let mass = body.fatMass, isOff(weight - mass, lean, weight) { found.append((.lean, [.weight, .leanMass])) }
                else if let fat = body.fat, isOff(weight * (1 - fat / 100), lean, weight) { found.append((.lean, [.weight, .leanMass, .bodyFat])) }
            }
            let free = body.fat.map { weight * (1 - $0 / 100) }
            if let muscle = body.muscle {
                if muscle > (free ?? weight) + 0.015 * weight { found.append((.muscle, free == nil ? [.weight, .muscleMass] : [.weight, .muscleMass, .bodyFat])) }
                else if muscle < 0.15 * weight { found.append((.muscle, [.weight, .muscleMass])) }
            }
            if let water = body.water, water > 0.8 * weight || water < 0.25 * weight || free.map({ water > 0.85 * $0 + 0.5 }) == true { found.append((.water, free == nil ? [.weight, .bodyWater] : [.weight, .bodyWater, .bodyFat])) }
            if let bone = body.bone, bone > 0.09 * weight || bone < 0.012 * weight { found.append((.bone, [.weight, .boneMass])) }
            if let bmi = body.bmi {
                let height = body.height.map { $0 / 100 } ?? (weight / bmi).squareRoot()
                if !(1.1...2.4).contains(height) || abs(weight / (height * height) - bmi) > 0.6 { found.append((.bmi, [.weight, .bmi])) }
            }
        }
        // FFMI durch BMI ist Magermasse durch Gewicht. Platz bleibt für die normierte Fassung mancher Geräte. Beide Formeln dürfen abweichen, nur Unsinn fällt auf.
        let lean = body.lean ?? body.weight.flatMap { weight in body.fat.map { weight * (1 - $0 / 100) } }
        if let lean, let ffmi = body.ffmi {
            let height = body.height.map { $0 / 100 } ?? body.weight.flatMap { weight in body.bmi.map { (weight / $0).squareRoot() } }
            if let height, height > 1, abs(lean / (height * height) - ffmi) > 3 { found.append((.ffmi, [.ffmi])) }
        }
        if let ffmi = body.ffmi, let bmi = body.bmi, ffmi > bmi + 2 { found.append((.ffmi, [.ffmi])) }
        if let lean, let protein = body.protein, !(0.08...0.32).contains(protein / lean) { found.append((.protein, [.muscleProtein])) }
        if let lean, let rate = body.basalRate, !(0.65...1.5).contains(rate / BodyFormula.basalRate(leanKg: lean)) { found.append((.basalRate, [.basalRate])) }
        if let lean = body.lean, let muscle = body.muscle, muscle > lean * 1.015 { found.append((.muscle, [.leanMass, .muscleMass])) }
        if let fat = body.fat, let muscle = body.musclePart, fat + muscle > 101.5 { found.append((.muscle, [.bodyFat, .muscleMass])) }
        if let fat = body.fat, let water = body.waterPart, water > 0.85 * (100 - fat) + 1 || water < 0.5 * (100 - fat) { found.append((.water, [.bodyFat, .bodyWater])) }
        return found
    }

    /// Weit weg vom letzten eigenen Wert. Das kann echt sein, deshalb nur eine Rückfrage.
    static func isFar(_ value: Double, from last: Double, _ kind: BodyKind) -> Bool {
        guard last > 0 else { return false }
        let part = abs(value - last) / last
        switch kind {
        case .weight, .bmi: return part > 0.12
        case .bodyFat: return abs(value - last) > 8
        case .leanMass, .waist: return part > 0.15
        case .muscleMass, .bodyWater, .muscleProtein, .basalRate: return part > 0.2
        case .ffmi: return part > 0.15
        case .boneMass: return part > 0.3
        case .visceralFat: return part > 0.6 && abs(value - last) > 3
        case .bloodPressure, .bloodGlucose: return false
        }
    }
}

// MARK: Zahlen einer Zeile

extension ReportRow {
    enum Fit: Sendable { case fits, impossible, wrongUnit }

    struct Sieve: Sendable {
        var items: [Item]
        /// Warum Zahlen wegfielen, die der Wert hätten sein können.
        var reason: ReportReason?
        /// Weggefallen ist etwas, das sich nicht klar erklären lässt.
        var isUnsure = false
    }

    /// Nimmt heraus, was der Wert nicht sein kann: Veränderung, Ziel, Skala eines Balkens, falsche Einheit und Unmögliches, wenn etwas Mögliches danebensteht.
    static func sieved(_ items: [Item], columns: Columns?, cells: [Cell], isBody: Bool, fits: (String, String?) -> Fit) -> Sieve {
        var sieve = Sieve(items: items), dropped: Set<Int> = []
        func kind(_ index: Int) -> Columns.Kind? { columns?.kind(at: cells[items[index].cell].x) }
        func unit(of index: Int) -> Int? {
            var next = index + 1
            while items.indices.contains(next) { if items[next].unit != nil { return next }; guard case .mark = items[next].kind else { return nil }; next += 1 }
            return nil
        }
        func value(_ index: Int) -> Double? {
            guard let text = items[index].number, case .success(let number) = LabNumber.parse(text), number.bound == .exact else { return nil }
            return number.value
        }
        func drop(_ index: Int, _ reason: ReportReason?) { dropped.insert(index); if let unit = unit(of: index) { dropped.insert(unit) }; if let reason { sieve.reason = reason } }

        let exact = items.indices.filter { items[$0].number?.first.map { "<≤>≥".contains($0) } == false }
        for index in exact {
            if kind(index) == .change { drop(index, .change); continue }
            if kind(index) == .goal { drop(index, .goal); continue }
            guard index > 0 else { continue }
            if case .word(let text) = items[index - 1].kind {
                let words = ReportNames.words(text)
                if words.contains(where: ReportLayout.isGoal) { drop(index, .goal) } else if words.contains(where: ReportLayout.isChange) { drop(index, .change) } else if ReportLayout.isEarlier(words) { drop(index, .earlier) }
            } else if isBody, items[index].isUnclear, items[index - 1].kind == .mark(.high) { drop(index, .change) }
        }
        // „55 70 85 100 115 130“: die Skala unter einem Balken.
        if isBody {
            var run: [Int] = []
            func close() { if run.count >= 5 { for index in run { drop(index, nil) } }; run = [] }
            for index in items.indices {
                guard let number = value(index) else { if items[index].number != nil || unit(of: index - 1) != index { close() }; continue }
                if let last = run.last, let before = value(last), index != last + 1 || number <= before { close() }
                run.append(index)
            }
            close()
        }
        func open() -> [Int] { exact.filter { !dropped.contains($0) } }
        func fit(_ index: Int) -> Fit { fits(items[index].number ?? "", unit(of: index).flatMap { items[$0].unit } ?? items.compactMap(\.unit).first) }
        // „15,2 kg | 18,4 %“: Nur eines davon ist Körperfett in Prozent.
        if open().contains(where: { unit(of: $0) != nil && fit($0) != .wrongUnit }) { for index in open() where unit(of: index) != nil && fit(index) == .wrongUnit { drop(index, nil) } }
        // Steht die Zahl unter „Ergebnis“, tritt kein Nachbar an ihre Stelle.
        if !open().contains(where: { kind($0) == .result }) {
            let possible = open().filter { fit($0) == .fits }
            if let best = possible.compactMap(value).min(), possible.count < open().count {
                for index in open() where fit(index) == .impossible { if let number = value(index), number * 5 > best { sieve.isUnsure = true }; drop(index, nil) }
                // Beim Blut kann eine unmögliche Zahl auch der falsch gelesene Wert sein.
                if !isBody { sieve.isUnsure = true }
            }
        }
        // Nur der frühere Wert steht da, der jetzige fehlt.
        if columns?.all.contains(where: { $0.kind == .result }) == true, !open().isEmpty, open().allSatisfy({ kind($0) == .earlier }) { for index in open() { drop(index, .earlier) } }
        // „63,8 kg | 77,4 %“: dieselbe Größe in zwei Einheiten.
        if isBody {
            let own = open().filter { unit(of: $0) != nil }, forms = Set(own.compactMap { unit(of: $0).flatMap { items[$0].unit } })
            if own.count == 2, forms.count == 2, open().count == 2 { drop(own[1], nil) }
            // Was hinter „-0,4“ steht, ist nicht die Einheit des Werts.
            if let first = open().first, unit(of: first) != nil {
                let kept = Set(open().compactMap(unit(of:)))
                for index in items.indices where items[index].unit != nil && !kept.contains(index) { dropped.insert(index) }
            }
        }
        sieve.items = items.indices.filter { !dropped.contains($0) }.map { items[$0] }
        return sieve
    }
}

// MARK: Kacheln und Tabellen, in denen die Namen oben stehen

/// Ordnet Namen und Zahlen einander zu, die nicht in derselben Zeile stehen. Heraus kommen gewöhnliche Zeilen: Name, Zahl, Einheit.
struct ReportGrid {
    /// Ein Name ohne Zahl. `targets` ist leer bei Größen, die Lichtstand nicht führt.
    struct Label { let cell: ReportRow.Cell, name: String, targets: [ReportTarget], unit: String?, hasForeignUnit: Bool }
    /// Eine Zahl mit allem, was zu ihr gehört.
    struct Group { var cells: [ReportRow.Cell]; let isSigned: Bool; var left: Double { cells[0].left } ; var x: Double { cells[0].x } }

    let units: Set<String>, isTable: Bool
    let label: (ReportRow.Cell) -> Label?
    /// Passen Zahl und Einheit zu einem der Werte?
    let fits: (String, String?, [ReportTarget]) -> ReportRow.Fit

    func arranged(_ rows: [ReportRow]) -> [ReportRow] {
        var next = reversed(columnNames(rows)), replaced: [Int: [ReportRow]] = [:], gone: Set<Int> = []
        // Namen ohne Zahl, darüber oder darunter die Zahlen.
        let names: [(index: Int, labels: [Label])] = next.indices.compactMap { index in
            guard !next[index].isArranged, next[index].columns == nil, let labels = labels(next[index]), labels.contains(where: { !$0.targets.isEmpty }) else { return nil }
            return (index, labels)
        }
        let below = names.map { pairs($0.labels, next, at: $0.index + 1) }, above = names.map { pairs($0.labels, next, at: $0.index - 1) }
        let down = below.reduce(0) { $0 + score($1) }, up = above.reduce(0) { $0 + score($1) }
        guard max(down, up) > 0, down != up else { return next }
        let isDown = down > up, isLoose = abs(down - up) < 2
        for (place, found) in zip(names, isDown ? below : above) where !found.isEmpty {
            replaced[place.index] = found.map { joined($0.label, $0.group.cells, y: next[place.index].y, isLoose: isLoose) }
            gone.insert(place.index + (isDown ? 1 : -1))
        }
        next = next.indices.flatMap { index in replaced[index] ?? (gone.contains(index) ? [] : [next[index]]) }
        return next
    }

    // MARK: Kacheln aus einer App

    /// Name, daneben klein die Veränderung, darunter groß der Messwert, darunter eine Skala. Welche Zahl gilt, zeigen Lage und Schriftgröße, nicht die Zeile:
    /// Dort steht neben dem Namen nur die Veränderung. `rest`: was zu keiner Kachel gehört.
    func tiles(_ pieces: [ReportPiece]) -> (rows: [ReportRow], rest: [ReportPiece]) {
        func y(_ index: Int) -> Double { (pieces[index].leftY + pieces[index].rightY) / 2 }
        func isLevel(_ one: Int, _ two: Int) -> Bool { abs(y(one) - y(two)) < 0.5 * max(pieces[one].height, pieces[two].height) }
        var found: [(name: Int, label: Label, value: Int, isLoose: Bool)] = []
        for name in pieces.indices {
            guard let label = tileName(pieces[name]) else { continue }
            let high = pieces[name].height
            let below = pieces.indices.filter { $0 != name && abs(pieces[$0].left - pieces[name].left) < max(0.04, high) && y($0) > y(name) + 0.6 * high && y($0) - y(name) < 6 * high }.sorted { y($0) < y($1) }
            // Bis zum nächsten Namen in derselben Spalte.
            let own = below.prefix { figure(pieces[$0].text) != nil }
            if let value = own.first(where: { pieces[$0].height >= 1.3 * high }) { found.append((name, label, value, false)); continue }
            // Gleich große Schrift: Auch dann ist unklar, welche der beiden Zahlen gilt. Es bleibt bei der unteren, aber nicht ausgewählt.
            guard let value = own.first, !label.targets.isEmpty, y(value) - y(name) < 3 * high, let number = figure(pieces[value].text), number.count == 1, fits(number.text, (number.unit ?? label.unit).map(ReportNames.unitForm), label.targets) == .fits,
                  pieces.indices.contains(where: { $0 == name ? pieces[$0].text.contains(where: \.isNumber) : isLevel($0, name) && pieces[$0].left > pieces[name].right && pieces[$0].left - pieces[name].right < 0.12 && figure(pieces[$0].text) != nil }) else { continue }
            found.append((name, label, value, true))
        }
        guard found.contains(where: { !$0.label.targets.isEmpty }) else { return ([], pieces) }
        var used: Set<Int> = [], rows: [ReportRow] = []
        for tile in found {
            let name = pieces[tile.name], value = pieces[tile.value]
            let end = found.filter { pieces[$0.name].left > name.left + 0.15 && abs(y($0.name) - y(tile.name)) < 5 * value.height }.map { pieces[$0.name].left - 0.02 }.min() ?? .infinity
            let bottom = found.filter { abs(pieces[$0.name].left - name.left) < 0.1 && y($0.name) > y(tile.name) }.map { y($0.name) }.min() ?? .infinity
            let inside = pieces.indices.filter { pieces[$0].left > name.left - 0.02 && pieces[$0].left < end && y($0) < bottom - 0.3 * name.height && y($0) > y(tile.name) - 0.6 * name.height }
            guard let number = figure(value.text) else { continue }
            var unit = number.unit
            if unit == nil { unit = inside.filter { isLevel($0, tile.value) && pieces[$0].left >= value.right - 0.01 }.sorted { pieces[$0].left < pieces[$1].left }.first.map { pieces[$0].text }.flatMap { units.contains(ReportNames.unitForm($0)) || Self.energy.contains($0.lowercased()) ? $0 : nil } }
            var row = joined(tile.label, [ReportRow.Cell(text: [number.text, unit].compactMap { $0 }.joined(separator: " "), x: value.left, isFaint: value.isFaint)], y: y(tile.name), isLoose: tile.isLoose)
            row.isTile = true
            rows.append(row)
            used.formUnion([tile.name, tile.value])
            // Veränderung und Einstufung stehen auf Höhe von Name und Wert, die Skala darunter.
            for index in inside where isLevel(index, tile.name) || isLevel(index, tile.value) || y(index) - y(tile.value) < 3 * max(value.height, name.height) && figure(pieces[index].text) != nil && pieces[index].height < value.height { used.insert(index) }
        }
        return (rows, pieces.indices.filter { !used.contains($0) }.map { pieces[$0] })
    }

    private static let energy: Set<String> = ["kj"]

    /// „82,4 kg“, auch mit der Einstufung dahinter. `nil`, wenn der Text nicht mit einer Zahl beginnt.
    private func figure(_ text: String) -> (text: String, unit: String?, count: Int)? {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first(where: { word in word.contains { $0.isLetter || $0.isNumber } }), first.contains(where: \.isNumber) else { return nil }
        let count = words.filter { bare($0) != nil }.count
        if let number = bare(first) {
            let next = words.drop { $0 != first }.dropFirst().first
            return (number, next.flatMap { units.contains(ReportNames.unitForm($0)) || Self.energy.contains($0.lowercased()) ? $0 : nil }, max(count, 1))
        }
        // „82,4kg“
        let figures = String(first.prefix { "0123456789.,".contains($0) }), unit = String(first.dropFirst(figures.count))
        guard let number = bare(figures), units.contains(ReportNames.unitForm(unit)) || Self.energy.contains(unit.lowercased()) else { return nil }
        return (number, unit, count + 1)
    }

    /// Der Name einer Kachel, ohne Dreieck und Veränderung dahinter. Das Dreieck liest die Texterkennung auch als „A“ oder „V“.
    private func tileName(_ piece: ReportPiece) -> Label? {
        var words = piece.text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.first?.contains(where: \.isLetter) == true else { return nil }
        words = Array(words.prefix { word in word.contains(where: \.isLetter) && !word.contains(where: \.isNumber) || units.contains(ReportNames.unitForm(word.filter { !"()[]".contains($0) })) })
        while words.count > 1, let last = words.last, last.filter(\.isLetter).count == 1, !units.contains(ReportNames.unitForm(last)), !"()[]".contains(last.first ?? " ") { words.removeLast() }
        let cell = ReportRow.Cell(text: words.joined(separator: " "), x: (piece.left + piece.right) / 2, isFaint: piece.isFaint, left: piece.left)
        if let known = label(cell) { return known }
        guard cell.text.filter(\.isLetter).count > 2, words.count < 5, !ReportLayout.isStatus(ReportNames.words(cell.text)) else { return nil }
        return Label(cell: cell, name: cell.text, targets: [], unit: nil, hasForeignUnit: false)
    }

    private func joined(_ label: Label, _ cells: [ReportRow.Cell], y: Double, isLoose: Bool) -> ReportRow {
        var all = [ReportRow.Cell(text: label.name, x: label.cell.x, isFaint: label.cell.isFaint)] + cells
        if let unit = label.unit, self.unit(cells) == nil { all.append(ReportRow.Cell(text: unit, x: cells.last?.x ?? label.cell.x)) }
        var row = ReportRow(all)
        row.y = y; row.isLoose = isLoose; row.isArranged = true
        return row
    }

    /// Alle Namen einer Zeile, in der keine Zahl steht.
    private func labels(_ row: ReportRow) -> [Label]? {
        guard !row.tokens.contains(where: { bare($0.text) != nil }) else { return nil }
        let all = row.cells.compactMap(label)
        return all.isEmpty ? nil : all
    }

    private static let signs: Set<Character> = ["+", "-", "−", "–", "±", "↑", "↓", "▲", "▼"]
    /// Die Zahl ohne Vorzeichen.
    private func bare(_ text: String) -> String? { ReportRow.number(String(text.drop { Self.signs.contains($0) || $0 == "(" })) }

    /// Die Zahlen einer Zeile, in der sonst nichts steht. Einheiten in einer eigenen Zelle gehören zur Zahl davor.
    func groups(_ cells: [ReportRow.Cell]) -> [Group]? {
        var groups: [Group] = []
        for cell in cells {
            var hasNumber = false, isSigned = false
            for word in cell.text.split(whereSeparator: \.isWhitespace).map(String.init) {
                if bare(word) != nil { if !hasNumber { isSigned = word.first.map { Self.signs.contains($0) } == true || cell.text.first.map { Self.signs.contains($0) } == true }; hasNumber = true; continue }
                if !word.contains(where: \.isLetter) || units.contains(ReportNames.unitForm(word)) || ReportLayout.isStatus(ReportNames.words(word)) { continue }
                // „82,4kg“
                let figures = word.prefix { "0123456789.,".contains($0) }
                guard !figures.isEmpty, units.contains(ReportNames.unitForm(String(word.dropFirst(figures.count)))) else { return nil }
                hasNumber = true
            }
            if hasNumber { groups.append(Group(cells: [cell], isSigned: isSigned)) } else if !groups.isEmpty { groups[groups.count - 1].cells.append(cell) }
        }
        return groups.isEmpty ? nil : groups
    }

    private func items(_ cells: [ReportRow.Cell]) -> [ReportRow.Item] { ReportRow.items(ReportRow(cells).tokens, units: units, allowsLitre: true) }
    private func unit(_ cells: [ReportRow.Cell]) -> String? { items(cells).compactMap(\.unit).first }
    private func fit(_ label: Label, _ group: Group) -> ReportRow.Fit {
        guard !group.isSigned, !label.hasForeignUnit, let number = items(group.cells).compactMap(\.number).first else { return .impossible }
        return fits(number, unit(group.cells) ?? label.unit.map(ReportNames.unitForm), label.targets)
    }

    /// Je Name die nächste Zahl der Zeile `index`, jede Zahl nur einmal.
    private func pairs(_ labels: [Label], _ rows: [ReportRow], at index: Int) -> [(label: Label, group: Group)] {
        guard rows.indices.contains(index), !rows[index].isArranged, let groups = groups(rows[index].cells) else { return [] }
        if labels.count == 1, let first = groups.first, abs(first.left - labels[0].cell.left) < (isTable ? 0.5 : 0.3) {
            return [(labels[0], groups.count == 1 ? first : Group(cells: rows[index].cells, isSigned: first.isSigned))]
        }
        return matched(labels, groups)
    }

    private func matched(_ labels: [Label], _ groups: [Group]) -> [(label: Label, group: Group)] {
        let lefts = labels.map(\.cell.left).sorted(), gap = zip(lefts, lefts.dropFirst()).map { $1 - $0 }.min() ?? (isTable ? 1 : 0.4)
        func distance(_ label: Label, _ group: Group) -> Double { min(abs(label.cell.left - group.left), abs(label.cell.x - group.x)) }
        return labels.compactMap { label in
            guard let group = groups.min(by: { distance(label, $0) < distance(label, $1) }), distance(label, group) < gap / 2,
                  !labels.contains(where: { $0.cell.left != label.cell.left && distance($0, group) < distance(label, group) }) else { return nil }
            return (label, group)
        }
    }

    private func score(_ pairs: [(label: Label, group: Group)]) -> Int { pairs.reduce(0) { $0 + ($1.label.targets.isEmpty ? 0 : fit($1.label, $1.group) == .fits ? 1 : -1) } }

    // MARK: Namen als Überschrift der Spalten

    /// „Datum | Gewicht | Körperfett“ und darunter Messungen, oder „Region | Fett | Muskeln“ und darunter Körperteile. Es zählt die neueste Messung oder die Zeile „Gesamt“.
    private func columnNames(_ rows: [ReportRow]) -> [ReportRow] {
        var next: [ReportRow] = [], index = 0
        while index < rows.count {
            defer { index += 1 }
            let head = rows[index]
            next.append(head)
            guard let labels = labels(head), labels.count > 1, labels.contains(where: { !$0.targets.isEmpty }), let start = labels.map(\.cell.left).min() else { continue }
            var lines: [(first: ReportRow.Cell, groups: [Group])] = []
            for row in rows[(index + 1)...] {
                guard row.cells.count > 1, let first = row.cells.first, first.left < start - (isTable ? 0.5 : 0.05), label(first)?.targets.isEmpty != false, let groups = groups(Array(row.cells.dropFirst())) else { break }
                lines.append((first, groups))
            }
            guard let line = current(lines) else { continue }
            next.removeLast()
            next += matched(labels, line.groups).filter { !$0.label.hasForeignUnit }.map { joined($0.label, $0.group.cells, y: head.y, isLoose: false) }
            // Die übrigen Messungen sind älter, Körperteile fallen beim Lesen von selbst weg.
        }
        return next
    }

    private func current(_ lines: [(first: ReportRow.Cell, groups: [Group])]) -> (first: ReportRow.Cell, groups: [Group])? {
        let days = lines.map { ReportDates.days(in: $0.first.text) }
        if !lines.isEmpty, days.allSatisfy({ $0.count == 1 }) { return zip(days, lines).max { $0.0[0] < $1.0[0] }?.1 }
        let whole = lines.filter { ReportNames.words($0.first.text).contains(where: ReportLayout.totals.contains) }
        return whole.count == 1 ? whole[0] : nil
    }

    // MARK: Zahl vor dem Namen

    /// „82,4 kg Gewicht“. Nur, wenn die Zeile mit einer Zahl beginnt, mit einem Namen endet und jede Einheit passt.
    private func reversed(_ rows: [ReportRow]) -> [ReportRow] {
        let turned = rows.map(turned), count = turned.reduce(0) { $0 + ($1?.count ?? 0) }
        return zip(rows, turned).flatMap { row, new in new.map { all in all.map { var one = $0; one.isLoose = count < 2; one.y = row.y; return one } } ?? [row] }
    }

    /// Ein Wort, das weder Zahl noch Einheit ist.
    private func isName(_ word: String) -> Bool { word.contains(where: \.isLetter) && groups([ReportRow.Cell(text: "1 " + word, x: 0)]) == nil }

    private func turned(_ row: ReportRow) -> [ReportRow]? {
        guard !row.isArranged, let first = row.tokens.first, bare(first.text) != nil || first.text.first?.isNumber == true else { return nil }
        // „82,4 kg Gewicht“ in einem Stück.
        let cells = row.cells.flatMap { cell -> [ReportRow.Cell] in
            let words = cell.text.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let cut = words.firstIndex(where: isName), cut > 0 else { return [cell] }
            return [words[..<cut], words[cut...]].map { ReportRow.Cell(text: $0.joined(separator: " "), x: cell.x, isFaint: cell.isFaint, left: cell.left) }
        }
        var found: [ReportRow] = [], waiting: [ReportRow.Cell] = []
        for cell in cells {
            if let label = label(cell) {
                guard let group = groups(waiting), group.count == 1, unit(waiting) != nil, label.targets.isEmpty || fit(label, group[0]) == .fits else { return nil }
                found.append(joined(label, waiting, y: row.y, isLoose: true)); waiting = []
            } else { waiting.append(cell) }
        }
        return waiting.isEmpty && !found.isEmpty ? found : nil
    }
}

// MARK: Fragen an Apples Modell auf dem iPhone

/// Eine Zeile samt Umgebung, die die festen Regeln nicht sicher lesen. Das Modell wählt daraus nur: welcher Messwert, welche der gedruckten Zahlen.
public struct ReportQuestion: Sendable, Identifiable, Equatable {
    public let id: Int
    public let text: String
    /// Wie viele Zahlen zur Wahl stehen, gezählt ab 1.
    public let choices: Int
}

/// Eine Antwort nennt nie eine Zahl aus dem Befund, nur deren Platz in der Liste.
public struct ReportAnswer: Sendable, Equatable {
    public let target: ReportTarget?, choice: Int?
    public init(target: ReportTarget?, choice: Int? = nil) { self.target = target; self.choice = choice }
}
