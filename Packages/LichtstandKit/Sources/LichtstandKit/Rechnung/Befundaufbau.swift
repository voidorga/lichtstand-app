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
    /// Es stehen Zahlen da, aber nicht, welche gilt.
    case unclear
    /// Der Name steht da, eine Zahl dazu nicht. Vielleicht hat die Texterkennung sie übersehen.
    case noNumber
}

/// Welche Werte aus demselben Dokument einander widersprechen.
public enum ReportConflict: Hashable, Sendable { case fat, lean, muscle, water, bone, bmi, ffmi, protein, basalRate }

enum ReportLayout {
    /// `maybe`: Darüber steht ein Satz mit „Ziel“ oder „Veränderung“. Was darunter steht, wird gezeigt, aber nicht ausgewählt.
    enum Topic: Sendable { case segment, goal, change, maybe }

    // MARK: Wörter

    private static func folded(_ words: String) -> Set<String> { Set(words.split(separator: " ").map { ReportNames.fold(String($0)) }) }
    private static let limbs = folded("arm arme bein beine rumpf torso oberkörper kopf links rechts arm arms leg legs trunk head left right android gynoid")
    private static let goalStarts = ["ziel", "ideal", "soll", "wunsch", "target", "goal", "optimal", "empfohl", "recommend", "normalgewicht"]
    private static let changeWords = folded("differenz diff delta unterschied change changes difference trend verlust loss gain")
    private static let earlierStarts = ["vorher", "vorwert", "vorig", "vorherig", "letzt", "zuletzt", "previous", "fruher", "start"]
    /// Sagt, wann gemessen wurde, und steht deshalb auch zwischen Name und Wert.
    private static let moments: Set<String> = ["vor", "seit", "heute", "gestern", "since", "today", "yesterday"]
    private static let foods = ["kohlenhydrat", "carb", "nahrstoff", "nahrwert", "makronahr", "macronutr"]
    /// „Dein Ziel: Muskelaufbau“ sagt, worauf jemand trainiert, nicht, was darunter steht.
    private static let plans = ["aufbau", "abbau", "abnehmen", "zunehmen", "halten", "fitness"]
    private static let status = folded("normal standard hoch niedrig gut sehr leicht stark deutlich erhöht optimal unter über high low under over slightly very good fair poor h l untergewicht normalgewicht übergewicht")
    private static let wholeEnds = ["analyse", "analysis", "zusammensetzung", "composition", "ubersicht", "overview", "messung", "messwerte", "korperwerte", "laborwerte", "ergebnis", "ergebnisse", "results", "parameter", "ganzkorper", "gesamtkorper"]
    static let totals = folded("gesamt total whole ganzkörper aktuell heute current")
    /// Gemessen, aber ohne Platz in Lichtstand. Gehen nicht an Apples Modell, es würde sie einem ähnlichen Wert zuschlagen.
    private static let extraStarts = ["fettmasse", "korperfettmasse", "bodyfatmass", "fatmass", "fettfreiemasseindex", "fatfreemassindex", "ffmi", "fettmasseindex", "fatmassindex", "fmi", "softleanmass", "muskelprotein", "muscleprotein", "biologischesalter", "biologicalage", "weichteil", "weichmager", "protein", "mineral", "knochenmineral",
                                      "bmc", "bmd", "icw", "ecw", "intrazellul", "extrazellul", "intracellular", "extracellular", "subkutan", "unterhautfett", "subcutaneous", "grundumsatz", "ruheumsatz", "bmr", "basalmetabolic", "stoffwechselalter", "metabol",
                                      "phasenwinkel", "phaseangle", "korpertyp", "taillehuft", "waisthip", "whr", "smi", "skelettmuskelindex", "skeletalmuscleindex", "korpergrosse", "grosse", "height", "impedan", "resistan", "reaktan", "reactan", "inbodyscore", "korperalter", "bodyage", "obesitydegree", "totalmass", "gesamtmasse"]
    private static let fatMass: Set<String> = ["fettmasse", "korperfettmasse", "bodyfatmass", "fatmass", "fettmassefm", "fatmassfm"], heights: Set<String> = ["grosse", "korpergrosse", "height"]

    static func isExtra(_ words: [String]) -> Bool { let name = words.joined(); return extraStarts.contains { name.hasPrefix($0) } }
    /// Das biologische Alter einer Waage steht oft ohne Einheit da und bleibt trotzdem nicht still weg.
    static func isDeviceAge(_ words: [String]) -> Bool { ["biologischesalter", "biologicalage"].contains(words.joined()) }
    static func isFatMass(_ words: [String]) -> Bool { fatMass.contains(words.joined()) }
    static func isHeight(_ words: [String]) -> Bool { heights.contains(words.joined()) }
    static func isAdjusted(_ words: [String]) -> Bool { words.contains { word in ["normiert", "normalis", "normaliz", "adjust", "korrigiert"].contains { word.hasPrefix($0) } } }
    static func isStatus(_ words: [String]) -> Bool { !words.isEmpty && words.allSatisfy(status.contains) }
    static func isEarlier(_ words: [String]) -> Bool { words.contains { word in earlierStarts.contains { word.hasPrefix($0) } || ["erste", "erstes", "first"].contains(word) } }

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
    static func isWhole(_ words: [String]) -> Bool { ["aktuell", "current"].map(ReportNames.fold).contains { words.first?.hasPrefix($0) == true } || ReportNames.isBloodHeading(words) || words.contains { word in wholeEnds.contains { word.hasSuffix($0) } } }

    static func isArrow(_ text: String) -> Bool { ["→", "➔", "➜", "➞", "⇒", "->", "=>"].contains(text) }
    static func isMoment(_ text: String) -> Bool {
        let rest = ReportDates.without(text)
        // „01.06.2026 - 14.06.2026“ ist ein Zeitraum, dann steht darunter ein Mittel.
        if rest != text, !rest.contains(where: { $0.isLetter || $0.isNumber || "-–—~".contains($0) }) { return true }
        return ReportNames.words(text).first.map(moments.contains) == true
    }
    static func isFood(_ words: [String]) -> Bool { words.contains { word in foods.contains { word.hasPrefix($0) } } }

    /// Eine Überschrift, kein Satz: „Zielwerte“ und „Veränderung seit der letzten Messung“, nicht „Keine Änderung der Medikation nötig“ oder „Ziel: Abnehmen“.
    static func isHeading(_ text: String, _ words: [String], _ topic: Topic) -> Bool {
        guard topic != .segment else { return true }
        if ["kein", "keine", "no"].contains(words.first ?? "") || words.contains(where: { word in plans.contains { word.hasSuffix($0) } }) { return false }
        return text.lastIndex(of: ":").map { !text[$0...].contains(where: \.isLetter) } ?? true
    }

    static func reason(_ topic: Topic) -> ReportReason { switch topic { case .segment: .segment; case .goal: .goal; case .change: .change; case .maybe: .unclear } }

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

        func isBeforeArrow(_ index: Int) -> Bool {
            let next = (unit(of: index) ?? index) + 1
            guard items.indices.contains(next + 1), case .word(let text) = items[next].kind else { return false }
            return ReportLayout.isArrow(text) && items[next + 1].number?.first?.isNumber == true
        }

        let exact = items.indices.filter { items[$0].number?.first.map { "<≤>≥".contains($0) } == false }
        for index in exact {
            if kind(index) == .change { drop(index, .change); continue }
            if kind(index) == .goal { drop(index, .goal); continue }
            // „72,0 → 71,3 kg“: Vor dem Pfeil steht der frühere Wert.
            if isBeforeArrow(index) { drop(index, .earlier); continue }
            guard index > 0 else { continue }
            if case .word(let text) = items[index - 1].kind {
                let words = ReportNames.words(text)
                if words.contains(where: ReportLayout.isGoal) { drop(index, .goal) } else if words.contains(where: ReportLayout.isChange) { drop(index, .change) } else if ReportLayout.isEarlier(words) { drop(index, .earlier) }
            } else if isBody, items[index].isUnclear, items[index - 1].kind == .mark(.high) { drop(index, .change) }
            // „71,3 kg ▼ 0,7 kg“: Hinter dem Wert zeigt das Dreieck auf die Veränderung.
            else if isBody, items[index - 1].kind == .mark(.high) || items[index - 1].kind == .mark(.low), let first = exact.first, first < index, let one = value(first), let two = value(index), two < one { drop(index, .change) }
        }
        // „25,9 % > 22,4 %“: vielleicht ein Pfeil, vielleicht eine Grenze.
        if isBody, let first = exact.first, items.indices.contains(where: { $0 > first && items[$0].number?.first.map { ">≥".contains($0) } == true }) { sieve.isUnsure = true }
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
        var next = reversed(columnNames(histories(rows))), replaced: [Int: [ReportRow]] = [:], gone: Set<Int> = []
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
            // Folgt gleich noch eine Zahl, die genauso passt, ist es ein Verlauf ohne Datum. Welche gilt, steht nirgends.
            let isSeries = isDown && found.count == 1 && next.indices.contains(place.index + 2) && groups(next[place.index + 2].cells).map { $0.count == 1 && fit(found[0].label, $0[0]) == .fits } == true
            replaced[place.index] = found.map { joined($0.label, $0.group.cells, y: next[place.index].y, isLoose: isLoose || isSeries) }
            // Eine einzelne Ziffer übersieht die Texterkennung manchmal. Der Name bleibt stehen, dann fehlt der Wert nicht still.
            for label in place.labels where !label.targets.isEmpty && !found.contains(where: { $0.label.cell.left == label.cell.left }) {
                var row = ReportRow([label.cell]); row.y = next[place.index].y
                replaced[place.index]?.append(row)
            }
            gone.insert(place.index + (isDown ? 1 : -1))
        }
        next = next.indices.flatMap { index in replaced[index] ?? (gone.contains(index) ? [] : [next[index]]) }
        return next
    }

    // MARK: Kacheln aus einer App

    /// Name, daneben klein die Veränderung, darunter groß der Messwert, darunter eine Skala. Welche Zahl gilt, zeigen Lage und Schriftgröße, nicht die Zeile:
    /// Dort steht neben dem Namen nur die Veränderung. Manche Apps setzen die große Zahl über den Namen. `rest`: was zu keiner Kachel gehört.
    func tiles(_ all: [ReportPiece]) -> (rows: [ReportRow], rest: [ReportPiece]) {
        let pieces = parted(united(all)), names = pieces.map(tileName)
        func y(_ index: Int) -> Double { (pieces[index].leftY + pieces[index].rightY) / 2 }
        func isLevel(_ one: Int, _ two: Int) -> Bool { abs(y(one) - y(two)) < 0.5 * max(pieces[one].height, pieces[two].height) }
        /// Die Veränderung gleich rechts neben dem Namen.
        func beside(_ name: Int) -> Int? {
            pieces.indices.filter { $0 != name && isLevel($0, name) && pieces[$0].left > pieces[name].right && pieces[$0].left - pieces[name].right < 0.12 && figure(pieces[$0].text) != nil }.min { pieces[$0].left < pieces[$1].left }
        }
        func isLeading(_ index: Int, _ name: Int) -> Bool { abs(pieces[index].left - pieces[name].left) < max(0.04, pieces[name].height) }
        /// Der sichtbare Abstand zwischen zwei Stücken übereinander.
        func gap(_ upper: Int, _ lower: Int) -> Double { max(y(lower) - y(upper) - (pieces[lower].height + pieces[upper].height) / 2, 0.1 * pieces[lower].height) }
        /// Linksbündig oder mittig unter Name und Veränderung.
        func isAligned(_ index: Int, _ name: Int) -> Bool {
            let slack = max(0.04, pieces[name].height), middle: Double = (pieces[index].left + pieces[index].right) / 2
            if isLeading(index, name) { return true }
            func isCentered(_ right: Double) -> Bool { let center: Double = (pieces[name].left + right) / 2; return abs(center - middle) < slack }
            return isCentered(pieces[name].right) || beside(name).map { isCentered(pieces[$0].right) } == true
        }
        func isBig(_ index: Int, _ name: Int) -> Bool { pieces[index].height >= 1.3 * pieces[name].height }

        struct Tile { let name: Int, label: Label, value: Int, upper: Int?; var isLoose: Bool }
        var down: [Tile] = [], up: [Tile] = [], votes = (down: 0, up: 0)
        for name in pieces.indices {
            guard var label = names[name] else { continue }
            var isUnsure = false
            let high = pieces[name].height, column = pieces.indices.filter { $0 != name && isAligned($0, name) }
            // „Viszerales“ und darunter „Fett“: ein Name in zwei Zeilen.
            var upper: Int?
            if let above = column.filter({ y($0) < y(name) - 0.6 * high && y(name) - y($0) < 1.7 * high && abs(pieces[$0].height - high) < 0.2 * high }).max(by: { y($0) < y($1) }), let whole = twoLines(pieces[above], pieces[name]) { label = whole; upper = above }
            else if let above = column.filter({ y($0) < y(name) - 0.6 * high }).max(by: { y($0) < y($1) }), y(name) - y(above) < 1.7 * high, figure(pieces[above].text) == nil, abs(pieces[above].height - high) < 0.2 * high { isUnsure = true }
            let below = column.filter { y($0) > y(name) + 0.6 * high && y($0) - y(name) < 6 * high }.sorted { y($0) < y($1) }
            // Bis zum nächsten Namen in derselben Spalte. „vor 3 Tagen“ und die Einstufung „Gut“ dürfen dazwischenstehen.
            var isUpper = false
            let open = below.filter { !ReportLayout.isMoment(pieces[$0].text) && !ReportLayout.isStatus(ReportNames.words(pieces[$0].text)) }
            // Ein Wort, das nur mittig passt, gehört eher zum Wert daneben. Welche Zahl dahinter kommt, ist dann nicht mehr sicher.
            let own = open.filter { figure(pieces[$0].text) != nil || isLeading($0, name) || names[$0]?.targets.isEmpty == false }.prefix { figure(pieces[$0].text) != nil }
            if let last = own.first(where: { isBig($0, name) }), open.contains(where: { y($0) < y(last) - 0.5 * high && figure(pieces[$0].text) == nil }) { isUnsure = true }
            let under = own.first { isBig($0, name) }
            if let over = column.filter({ y($0) < y(name) - 0.6 * high }).max(by: { y($0) < y($1) }), isBig(over, name), y(name) - y(over) < 1.5 * high + 1.2 * pieces[over].height, let number = figure(pieces[over].text), number.count == 1 {
                up.append(Tile(name: name, label: label, value: over, upper: upper, isLoose: isUnsure))
                let isNearer = under.map { gap(over, name) < 0.7 * gap(name, $0) } ?? true
                // Fast gleich weit weg: Dann sagt die Lage nichts.
                if let under, !isNearer, gap(name, under) >= 0.7 * gap(over, name) { isUnsure = true }
                if isNearer, !label.targets.isEmpty, fits(number.text, (number.unit ?? label.unit).map(ReportNames.unitForm), label.targets) == .fits { isUpper = true; votes.up += 1 }
            }
            if let under { down.append(Tile(name: name, label: label, value: under, upper: upper, isLoose: isUnsure)); if !label.targets.isEmpty, !isUpper { votes.down += 1 }; continue }
            // Gleich große Schrift: Auch dann ist unklar, welche der beiden Zahlen gilt. Es bleibt bei der unteren, aber nicht ausgewählt.
            guard let value = own.first, !label.targets.isEmpty, y(value) - y(name) < 3 * high, let number = figure(pieces[value].text), number.count == 1, fits(number.text, (number.unit ?? label.unit).map(ReportNames.unitForm), label.targets) == .fits,
                  let near = pieces[name].text.contains(where: \.isNumber) ? name : beside(name), pieces[value].height >= 0.85 * pieces[near].height else { continue }
            down.append(Tile(name: name, label: label, value: value, upper: upper, isLoose: true))
        }
        // Zahl über oder unter dem Namen: Auf einer Seite gilt für alle Kacheln dasselbe.
        var found = down
        if votes.up > 0, votes.up >= votes.down {
            found = up
            if votes.up - votes.down < 2 { for index in found.indices { found[index].isLoose = true } }
        }
        /// Unter dem Namen steht eine große Zahl, die zu keiner Kachel wurde. Dann ist die kleine daneben wahrscheinlich nur die Veränderung.
        func doubted(_ index: Int) -> ReportPiece {
            let one = pieces[index]
            guard names[index]?.targets.isEmpty == false, !found.contains(where: { $0.name == index }) else { return one }
            let right = beside(index).map { pieces[$0].right } ?? one.right
            // Auf einer Seite mit großen Werten: Hier fehlt er, und die kleine Zahl gleich beim Namen ist die Veränderung.
            let isNear = one.text.contains(where: \.isNumber) || beside(index) != nil
            let isLeft = found.contains { isBig($0.value, $0.name) && (isLevel($0.name, index) || isNear && abs(pieces[$0.name].height - one.height) < 0.2 * one.height) }
            let isOpen = isLeft || pieces.indices.contains { isBig($0, index) && figure(pieces[$0].text) != nil && y($0) > y(index) + 0.6 * one.height && y($0) - y(index) < 6 * one.height && pieces[$0].left < right && pieces[$0].right > one.left }
            return isOpen ? ReportPiece(one.text, left: one.left, leftY: one.leftY, right: one.right, rightY: one.rightY, height: one.height, isFaint: true) : one
        }
        guard found.contains(where: { !$0.label.targets.isEmpty || $0.upper != nil }) else { return ([], pieces.count == all.count ? pieces.indices.map(doubted) : all) }
        func left(_ tile: Tile) -> Double { min(pieces[tile.name].left, pieces[tile.value].left) }
        func top(_ tile: Tile) -> Double { min(y(tile.name) - 0.6 * pieces[tile.name].height, y(tile.value) - 0.6 * pieces[tile.value].height) }
        // Name oder Wert einer Kachel gehört nie zur Nachbarin. Ein bekannter Name ohne Kachel bleibt für die Zeilen übrig.
        let taken = Set(found.flatMap { [$0.name, $0.value] } + pieces.indices.filter { names[$0]?.targets.isEmpty == false })
        var used: Set<Int> = [], rows: [ReportRow] = []
        for tile in found {
            let name = pieces[tile.name]
            var value = pieces[tile.value]
            guard var number = figure(value.text) else { continue }
            let end = found.filter { left($0) > left(tile) + 0.15 && abs(y($0.name) - y(tile.name)) < 5 * value.height }.map { left($0) - 0.02 }.min() ?? .infinity
            let bottom = found.filter { top($0) > top(tile) + 0.5 * name.height && left($0) > left(tile) - 0.1 && left($0) < min(end, left(tile) + 0.15) }.map(top).min() ?? .infinity
            let inside = pieces.indices.filter { !taken.contains($0) && pieces[$0].left > left(tile) - 0.02 && pieces[$0].left < end && y($0) < bottom && y($0) > top(tile) }
            let behind = inside.filter { isLevel($0, tile.value) && pieces[$0].left >= value.right - 0.01 }.sorted { pieces[$0].left < pieces[$1].left }
            // Noch eine große Zahl derselben Art in der Kachel: vorher und jetzt. Mit einem Pfeil dazwischen gilt die dahinter, ausgewählt wird keine.
            let rivals = inside.filter { index in
                guard pieces[index].height >= 0.75 * value.height, y(index) > y(tile.value) - 0.5 * value.height, let other = figure(pieces[index].text) else { return false }
                return fits(other.text, (other.unit ?? number.unit ?? tile.label.unit).map(ReportNames.unitForm), tile.label.targets) == .fits
            }
            if let last = rivals.filter({ isLevel($0, tile.value) }).max(by: { pieces[$0].left < pieces[$1].left }), let other = figure(pieces[last].text),
               inside.contains(where: { isLevel($0, tile.value) && pieces[$0].left < pieces[last].left && ReportLayout.isArrow(pieces[$0].text) }) || ReportLayout.isArrow(String(pieces[last].text.prefix(1))) {
                number = (other.text, other.unit ?? number.unit, other.count); value = pieces[last]
            }
            var unit = number.unit
            if unit == nil { unit = behind.first.map { pieces[$0].text }.flatMap { isUnit($0) ? $0 : nil } }
            // Klebt klein noch eine Ziffer am Wert, fehlt ihm wahrscheinlich das Komma.
            let isCut = behind.first.map { pieces[$0].left - value.right < 0.02 && pieces[$0].text.first?.isNumber == true } == true
            // Mehrere Zahlen im großen Text: Was davon gilt, entscheidet die Zeile, nicht die Lage.
            let text = number.count > 1 ? value.text : [number.text, unit].compactMap { $0 }.joined(separator: " ")
            var row = joined(tile.label, [ReportRow.Cell(text: text, x: value.left, isFaint: value.isFaint)], y: y(tile.name), isLoose: tile.isLoose || isCut || !rivals.isEmpty)
            row.isTile = true
            rows.append(row)
            used.formUnion([tile.name, tile.value] + [tile.upper].compactMap { $0 })
            // Veränderung und Einstufung stehen auf Höhe von Name und Wert, die Skala darunter.
            let base = max(y(tile.name), y(tile.value))
            for index in inside where isLevel(index, tile.name) || isLevel(index, tile.value) || y(index) - base < 3 * max(value.height, name.height) && figure(pieces[index].text) != nil && pieces[index].height < value.height { used.insert(index) }
        }
        return (rows, pieces.indices.filter { !used.contains($0) }.map(doubted))
    }

    // MARK: Zerteiltes und Zusammengeklebtes

    /// „71“ groß und „,3 kg“ klein daneben: eine Zahl in zwei Stücken. Nachsehen soll trotzdem jemand.
    private func united(_ pieces: [ReportPiece]) -> [ReportPiece] {
        var next = pieces
        for tail in pieces where tail.text.first.map({ ",.".contains($0) }) == true && tail.text.dropFirst().first?.isNumber == true {
            guard let head = next.firstIndex(where: { $0.text.count < 5 && $0.text.allSatisfy(\.isNumber) && abs(($0.rightY - tail.leftY)) < 0.7 * $0.height && tail.left - $0.right > -0.5 * $0.height && tail.left - $0.right < 0.5 * $0.height }) else { continue }
            let one = next[head]
            next[head] = ReportPiece(one.text + tail.text, left: one.left, leftY: one.leftY, right: tail.right, rightY: one.rightY, height: one.height, isFaint: true)
            next.removeAll { $0 == tail }
        }
        return next
    }

    /// „Gewicht ▼ 0,7 kg Körperfett ▼ 3,4 %“ und darunter „71,3 kg 22,4 %“: zwei Kacheln, als ein Stück gelesen.
    private func parted(_ pieces: [ReportPiece]) -> [ReportPiece] {
        var next: [ReportPiece] = [], cuts: [(piece: ReportPiece, lefts: [Double])] = []
        func cut(_ piece: ReportPiece, _ starts: [Int], _ words: [String], lefts: [Double]?) -> [ReportPiece] {
            let bounds = [0] + starts + [words.count], width = (piece.right - piece.left) / Double(max(piece.text.count, 1))
            return zip(bounds, bounds.dropFirst()).enumerated().map { place, range in
                let text = words[range.0..<range.1].joined(separator: " "), left = lefts?[place] ?? piece.left + width * Double(words[..<range.0].joined(separator: " ").count + min(range.0, 1))
                return ReportPiece(text, left: left, leftY: piece.leftY, right: left + width * Double(text.count), rightY: piece.rightY, height: piece.height, isFaint: piece.isFaint)
            }
        }
        for piece in pieces {
            let words = piece.text.split(whereSeparator: \.isWhitespace).map(String.init)
            guard words.count > 3, known(words) != nil else { next.append(piece); continue }
            var starts: [Int] = [], last = 0
            for index in words.indices.dropFirst(2) where words[(last + 1)..<index].contains(where: { bare($0) != nil }) && words[index].contains(where: \.isLetter) && known(Array(words[index...])) != nil { starts.append(index); last = index }
            guard !starts.isEmpty else { next.append(piece); continue }
            let parts = cut(piece, starts, words, lefts: nil)
            next += parts; cuts.append((piece, parts.map(\.left)))
        }
        guard !cuts.isEmpty else { return pieces }
        return next.flatMap { piece -> [ReportPiece] in
            let words = piece.text.split(whereSeparator: \.isWhitespace).map(String.init), starts = words.indices.filter { bare(words[$0]) != nil }
            guard starts.first == 0, let names = cuts.first(where: { $0.lefts.count == starts.count && abs($0.piece.left - piece.left) < 0.04 && piece.leftY > $0.piece.leftY && piece.leftY - $0.piece.leftY < 6 * $0.piece.height && piece.height >= 1.3 * $0.piece.height }) else { return [piece] }
            return cut(piece, Array(starts.dropFirst()), words, lefts: names.lefts)
        }
    }

    private static let energy: Set<String> = ["kj"]
    private func isUnit(_ text: String) -> Bool { units.contains(ReportNames.unitForm(text)) || Self.energy.contains(text.lowercased()) }

    /// „82,4 kg“, auch mit der Einstufung dahinter. `nil`, wenn der Text nicht mit einer Zahl beginnt.
    private func figure(_ text: String) -> (text: String, unit: String?, count: Int)? {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first(where: { word in word.contains { $0.isLetter || $0.isNumber } }), first.contains(where: \.isNumber), ReportDates.without(text) == text else { return nil }
        let count = words.filter { bare($0) != nil }.count, next = words.drop { $0 != first }.dropFirst().first
        // „124/79 mmHg“
        let halves = first.split(separator: "/", omittingEmptySubsequences: false)
        if halves.count == 2, halves.allSatisfy({ (2...3).contains($0.count) && $0.allSatisfy(\.isNumber) }) { return (first, next.flatMap { isUnit($0) ? $0 : nil }, count + 1) }
        if let number = bare(first) { return (number, next.flatMap { isUnit($0) ? $0 : nil }, max(count, 1)) }
        // „82,4kg“
        let figures = String(first.prefix { "0123456789.,".contains($0) }), unit = String(first.dropFirst(figures.count))
        guard let number = bare(figures), isUnit(unit) else { return nil }
        return (number, unit, count + 1)
    }

    /// Der bekannte Name am Anfang, so lang wie möglich: „Vitamin D“, „Vitamin B12“.
    private func known(_ words: [String], _ piece: ReportPiece? = nil) -> Label? {
        for count in stride(from: min(words.count, 5), to: 0, by: -1) {
            // „Body Fat Mass“ ist nicht „Body Fat“. Dahinter darf nur ein Zeichen oder die Veränderung stehen.
            if words.indices.contains(count), words[count].filter(\.isLetter).count > 1, !words[count].contains(where: \.isNumber) { continue }
            let cell = ReportRow.Cell(text: words[..<count].joined(separator: " "), x: piece.map { ($0.left + $0.right) / 2 } ?? 0, isFaint: piece?.isFaint ?? false, left: piece?.left, height: piece?.height)
            if let label = label(cell), !label.targets.isEmpty { return label }
        }
        return nil
    }

    /// Der Name einer Kachel, ohne Dreieck und Veränderung dahinter. Das Dreieck liest die Texterkennung auch als „A“ oder „V“.
    private func tileName(_ piece: ReportPiece) -> Label? {
        var words = piece.text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.first?.contains(where: \.isLetter) == true else { return nil }
        // Ein Symbol vor dem Namen wird zu einem einzelnen Buchstaben.
        // „Ø Gewicht“ ist kein Symbol, sondern ein Mittel aus mehreren Tagen.
        if words.count > 1, let sign = words.firstIndex(where: { ["Ø", "ø", "⌀", "∅"].contains($0.filter { !"()[]".contains($0) }) }) {
            words.remove(at: sign)
            let name = "Durchschnitt " + words.joined(separator: " ")
            return Label(cell: ReportRow.Cell(text: name, x: (piece.left + piece.right) / 2, isFaint: piece.isFaint, left: piece.left, height: piece.height), name: name, targets: [], unit: nil, hasForeignUnit: false)
        }
        if let known = known(words, piece) ?? (words[0].count == 1 ? known(Array(words.dropFirst()), piece) : nil) { return known }
        words = Array(words.prefix { word in word.contains(where: \.isLetter) && !word.contains(where: \.isNumber) || units.contains(ReportNames.unitForm(word.filter { !"()[]".contains($0) })) })
        while words.count > 1, let last = words.last, last.filter(\.isLetter).count == 1, !units.contains(ReportNames.unitForm(last)), !"()[]".contains(last.first ?? " ") { words.removeLast() }
        let cell = ReportRow.Cell(text: words.joined(separator: " "), x: (piece.left + piece.right) / 2, isFaint: piece.isFaint, left: piece.left, height: piece.height)
        if let extra = label(cell) { return extra }
        guard cell.text.filter(\.isLetter).count > 2, words.count < 5, !ReportLayout.isStatus(ReportNames.words(cell.text)) else { return nil }
        return Label(cell: cell, name: cell.text, targets: [], unit: nil, hasForeignUnit: false)
    }

    /// „Viszerales | Fett“, „Ideales | Gewicht“. Nur, wenn beides zusammen etwas anderes heißt als die untere Zeile allein.
    private func twoLines(_ upper: ReportPiece, _ lower: ReportPiece) -> Label? {
        let above = upper.text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard above.count < 3, !above.isEmpty, !upper.text.contains(where: \.isNumber), tileName(upper)?.targets.isEmpty != false, let below = tileName(lower) else { return nil }
        let name = above.joined(separator: " ") + " " + below.name, words = ReportNames.words(name)
        let cell = ReportRow.Cell(text: name, x: below.cell.x, isFaint: upper.isFaint || lower.isFaint, left: lower.left, height: lower.height)
        if let label = label(cell), !label.targets.isEmpty { return Label(cell: cell, name: label.name, targets: label.targets, unit: label.unit ?? below.unit, hasForeignUnit: label.hasForeignUnit) }
        // „Protein“ über „Fett“ sind zwei Zeilen einer Liste, „Subkutanes“ gehört zum Wort darunter.
        let isAdjective = above.last.map { word in ["es", "-", "ous", "al"].contains { word.hasSuffix($0) } } == true
        // „Start“ und „Ziel“ allein über einem einzigen Namen gehören ebenfalls dazu.
        let isWord = above.count == 1 && (ReportLayout.isEarlier(ReportNames.words(above[0])) || ReportNames.fold(above[0]) == "ziel")
        guard isAdjective || isWord, !below.targets.isEmpty, ReportLayout.isExtra(words) || ReportLayout.topic(words) != nil || ReportLayout.isEarlier(words) else { return nil }
        return Label(cell: cell, name: name, targets: [], unit: below.unit, hasForeignUnit: false)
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
                // „82,4kg“ und „59,7%“
                let core = word.drop { Self.signs.contains($0) }, figures = core.prefix { "0123456789.,".contains($0) }
                if !figures.isEmpty, units.contains(ReportNames.unitForm(String(core.dropFirst(figures.count)))) {
                    if !hasNumber { isSigned = core.count < word.count || cell.text.first.map { Self.signs.contains($0) } == true }
                    hasNumber = true; continue
                }
                if !word.contains(where: \.isLetter) || units.contains(ReportNames.unitForm(word)) || ReportLayout.isStatus(ReportNames.words(word)) { continue }
                return nil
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
        guard rows.indices.contains(index), !rows[index].isArranged, let all = groups(rows[index].cells) else { return [] }
        // Deutlich kleiner als der eigene Name: die Achse einer Kurve oder die Veränderung. Die Nachbarn zählen nicht, iOS misst jedes Stück etwas anders hoch.
        let groups = all.filter { group in
            let own = labels.min { abs($0.cell.left - group.left) < abs($1.cell.left - group.left) }
            let height: Double = group.cells[0].height ?? 1, tallest: Double = labels.compactMap(\.cell.height).max() ?? 0
            return height >= 0.75 * (own?.cell.height ?? 0) && height >= 0.6 * tallest
        }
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

    // MARK: Verlauf unter einem Namen

    /// „Gewicht“ und darunter je Zeile ein Tag mit seinem Wert, egal in welcher Reihenfolge. Es zählt der neueste.
    private func histories(_ rows: [ReportRow]) -> [ReportRow] {
        var next: [ReportRow] = [], index = 0
        while index < rows.count {
            let head = rows[index]
            index += 1
            next.append(head)
            guard head.cells.count == 1, let label = labels(head)?.first else { continue }
            var lines: [(days: [DayKey], cells: [ReportRow.Cell])] = []
            while index < rows.count {
                let cells = rows[index].cells.compactMap { cell -> ReportRow.Cell? in
                    let text = ReportDates.without(cell.text).trimmingCharacters(in: .whitespaces)
                    return text.contains { $0.isLetter || $0.isNumber } ? ReportRow.Cell(text: text, x: cell.x, isFaint: cell.isFaint, left: cell.left, height: cell.height) : nil
                }
                // Je Zelle, sonst wird aus „12.01. | 74,1 kg“ das Jahr 2074. Hinter dem Wert dürfen Veränderung und Bereich stehen.
                guard rows[index].cells.contains(where: { ReportDates.without($0.text) != $0.text }), let groups = groups(cells) else { break }
                lines.append((rows[index].cells.flatMap { ReportDates.days(in: $0.text) }, groups.filter { !$0.isSigned }.flatMap(\.cells))); index += 1
            }
            guard lines.contains(where: { !$0.cells.isEmpty }) else { continue }
            // Ohne Jahr oder mit zwei Werten vom selben Tag ist offen, welcher der neueste ist.
            let last = lines.flatMap(\.days).max(), newest = lines.filter { $0.days.first == last }, isClear = lines.count == 1 || lines.allSatisfy { $0.days.count == 1 } && newest.count == 1
            next.removeLast()
            next.append(joined(label, (isClear ? newest.first ?? lines[0] : lines[0]).cells, y: head.y, isLoose: !isClear))
        }
        return next
    }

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
