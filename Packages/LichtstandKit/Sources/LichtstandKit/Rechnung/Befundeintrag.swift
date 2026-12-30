import Foundation

/// Kennung eines Werts aus einem Dokument. Liest jemand dasselbe Dokument noch einmal, entsteht dieselbe, und nichts steht doppelt da,
/// auch wenn Datum, Uhrzeit oder Zahl inzwischen geändert sind. Gespeichert wird dafür nichts Neues, alte Dateien bleiben, wie sie sind.
public enum ReportID {
    public static func make(document: UUID, target: ReportTarget, number: Int) -> UUID {
        // FNV-1a. `Hasher` ergäbe bei jedem Start etwas anderes.
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(target.key)#\(number)".utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        let old = document.uuid
        var bytes: [UInt8] = [old.0, old.1, old.2, old.3, old.4, old.5, old.6, old.7, old.8, old.9, old.10, old.11, old.12, old.13, old.14, old.15]
        for index in bytes.indices { bytes[index] ^= UInt8(truncatingIfNeeded: hash >> UInt64((index % 8) * 8)) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

/// Eine Zeile der Prüfseite: der gefundene Wert, wie er eingetragen würde.
public struct ReportEntry: Sendable, Identifiable {
    public enum Draft: Sendable, Equatable { case lab(LabDraft), body(BodyDraft) }

    /// Was von diesem Wert schon eingetragen ist.
    public enum Standing: Equatable, Sendable {
        case new
        /// Schon da, aus diesem Dokument oder mit demselben Wert am selben Tag. Lässt sich nicht noch einmal eintragen.
        case known
        /// Am selben Tag steht ein anderer Laborwert, den das Sichern ersetzt.
        case replaces(String)
        /// Blutdruck oder Blutzucker: gleicher Wert am selben Tag zu einer anderen Uhrzeit.
        case similar
    }

    public let finding: ReportFinding
    public private(set) var target: ReportTarget
    public private(set) var draft: Draft
    public private(set) var doubts: [ReportDoubt]
    /// Was die Person selbst angetippt hat. `nil`: noch nichts.
    public var choice: Bool?
    private let own: [LabMarker]
    public var id: Int { finding.id }

    /// `nil`, wenn es den Wert in der Liste nicht mehr gibt.
    public init?(_ finding: ReportFinding, own: [LabMarker]) {
        guard let draft = Self.draft(finding, finding.target, own: own) else { return nil }
        self.finding = finding; self.own = own; self.draft = draft
        target = finding.target; doubts = finding.doubts
    }

    private static func draft(_ finding: ReportFinding, _ target: ReportTarget, own: [LabMarker]) -> Draft? {
        let unit = finding.unit.flatMap { ReportNames.unit($0, for: target, own: own) }
        switch target {
        case .lab(let id):
            guard let marker = ReportNames.marker(id, own: own) else { return nil }
            var draft = LabDraft(marker: marker)
            if let unit { draft.unit = unit }
            draft.text = finding.text; draft.lowText = finding.low; draft.highText = finding.high
            return .lab(draft)
        case .body(let kind):
            var draft = BodyDraft(kind)
            if let unit { draft.unit = unit }
            draft.text = finding.text; draft.lowerText = finding.lower
            return .body(draft)
        }
    }

    public var title: String { switch draft { case .lab(let draft): draft.marker.name; case .body(let draft): draft.kind.title } }

    /// Getippt oder in einem Menü gewählt: Dann gilt, was die Person geschrieben hat, und ein Zweifel am Gelesenen ist erledigt.
    public mutating func edit(_ new: Draft) {
        guard new != draft else { return }
        draft = new; doubts = []; choice = true
    }

    /// „18,5 nehmen“.
    public mutating func take(_ number: String) {
        switch draft {
        case .lab(var new):
            new.text = number
            // „1,050“ als 1050: Dann sind auch „1,000 - 2,000“ Tausender.
            if doubts.contains(.grouping(number)), !number.contains(",") { new.lowText = ReportComma.joined(new.lowText); new.highText = ReportComma.joined(new.highText) }
            draft = .lab(new)
        case .body(var new): new.text = number; draft = .body(new)
        }
        doubts.removeAll { switch $0 { case .comma, .grouping: true; default: false } }
        choice = true
    }

    /// Eine andere Bedeutung desselben Namens.
    public mutating func choose(_ new: ReportTarget) {
        guard finding.choices.contains(new), let other = Self.draft(finding, new, own: own) else { return }
        target = new; draft = other; choice = true
        doubts.removeAll { $0 == .meaning }
    }

    /// Lässt sich so nicht sichern. `last`: letzter eigener Laborwert mit genauer Zahl.
    public func isBlocked(last: LabResult?) -> Bool {
        switch draft {
        case .lab(let draft): draft.isEmpty || draft.issue(last: last) != nil
        case .body(let draft): draft.isEmpty || draft.issue != nil
        }
    }

    /// Eine Rückfrage aus dem Eingabefeld, die sich mit „Stimmt so“ bestätigen lässt, etwa zur Einheit.
    public func question(last: LabResult?) -> LabIssue? {
        guard case .lab(let draft) = draft, let issue = draft.issue(last: last), issue.canKeep else { return nil }
        return issue
    }

    /// Mit Komma, wenn das besser passt.
    public var suggestion: String? {
        for doubt in doubts { switch doubt { case .comma(let number), .grouping(let number): return number; default: break } }
        guard case .body(let draft) = self.draft else { return nil }
        return draft.issue?.maybe ?? (choice == nil ? draft.doubt : nil)
    }

    /// Von selbst ausgewählt ist nur, woran es keinen Zweifel gibt.
    /// `previous`: letzter eigener Körperwert derselben Art.
    public func isSelected(_ standing: Standing, last: LabResult?, previous: BodyResult? = nil) -> Bool {
        guard standing != .known, !isBlocked(last: last) else { return false }
        return choice ?? (standing == .new && doubts.isEmpty && suggestion == nil && !isFar(last: last, previous: previous))
    }

    /// Weit weg vom letzten eigenen Wert. Das kann echt sein, vor allem beim Blut: Die Zeile bleibt stehen, nur auswählen muss die Person sie selbst.
    public func isFar(last: LabResult?, previous: BodyResult?) -> Bool {
        switch draft {
        case .lab(let draft):
            guard let last, last.bound == .exact, last.value > 0, case .success(let number) = LabNumber.parse(draft.text), number.bound == .exact, number.value > 0,
                  let old = draft.marker.convert(last.value, from: last.unit, to: draft.unit), old > 0 else { return false }
            return abs(log(number.value / old)) > log(4)
        case .body(let draft):
            guard let previous, previous.kind == draft.kind, previous.unit == draft.unit, case .success(let number) = LabNumber.parse(draft.text) else { return false }
            return ReportLayout.isFar(number.value, from: previous.value, draft.kind)
        }
    }

    /// `date`: gewählter Tag, `nil` solange er fehlt.
    public func standing(document: UUID, date: Date?, results: [LabResult], body: [BodyEntry]) -> Standing {
        let ids = Set(finding.choices.map { ReportID.make(document: document, target: $0, number: finding.number) })
        if results.contains(where: { ids.contains($0.id) }) || body.contains(where: { ids.contains($0.id) }) { return .known }
        guard let date else { return .new }
        switch draft {
        case .lab(let draft):
            guard let old = results.first(where: { $0.markerID == draft.marker.id && $0.day == DayKey(date) }) else { return .new }
            let new = result(document: document, date: date, last: nil).lab
            return new.map { $0.value == old.value && $0.bound == old.bound && $0.unit == old.unit } == true ? .known : .replaces("\(LabText.value(old)) \(old.unit)")
        case .body(let draft):
            guard let new = draft.result(at: date) else { return .new }
            if body.contains(where: { new.isSameMeasurement(as: $0.result) }) { return .known }
            guard draft.kind.isMomentary else { return .new }
            var shifted = new
            return body.contains { entry in shifted.date = entry.result.date; return entry.result.day == new.day && shifted.isSameMeasurement(as: entry.result) } ? .similar : .new
        }
    }

    /// Was gesichert wird. Genau eines von beiden, `nil` bei einem Problem.
    public func result(document: UUID, date: Date, last: LabResult?) -> (lab: LabResult?, body: BodyResult?) {
        let id = ReportID.make(document: document, target: target, number: finding.number)
        switch draft {
        case .lab(let draft): return (draft.result(on: DayKey(date), id: id, last: last), nil)
        case .body(let draft): return (nil, draft.result(id: id, at: date))
        }
    }
}
