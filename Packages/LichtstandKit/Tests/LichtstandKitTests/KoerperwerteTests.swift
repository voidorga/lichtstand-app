import Foundation
import Testing
@testable import LichtstandKit

/// Körperwerte von Hand: Eingabe, Tagesverlauf und der Weg nach Apple Health.
@Suite struct KoerperwerteTests {
    private let noon = DayKey(year: 2026, month: 3, day: 10).start().addingTimeInterval(43_200)
    private func draft(_ kind: BodyKind, _ text: String, _ lower: String = "", unit: String? = nil) -> BodyDraft {
        var draft = BodyDraft(kind); draft.text = text; draft.lowerText = lower; if let unit { draft.unit = unit }
        return draft
    }

    @Test func eingabe() {
        #expect(draft(.bodyFat, "18,5").result(at: noon)?.value == 18.5 && draft(.bodyFat, "18.5").result(at: noon)?.value == 18.5)
        #expect(draft(.bodyFat, " ").isEmpty && draft(.bodyFat, "").issue == nil && draft(.bodyFat, "").result(at: noon) == nil)
        for text in ["viel", "<18", "1.850", "18,555", "-3"] { #expect(draft(.bodyFat, text).issue == .notANumber && draft(.bodyFat, text).result(at: noon) == nil, "\(text)") }
        // Unmögliches wird nie gespeichert, egal bei welcher Art.
        for kind in BodyKind.allCases where kind != .bloodPressure {
            for unit in kind.units {
                let limits = kind.limits(in: unit)
                #expect(draft(kind, "100000", unit: unit).result(at: noon) == nil && draft(kind, "0", unit: unit).result(at: noon) == nil)
                #expect(draft(kind, BodyText.number((limits.lowerBound + limits.upperBound) / 2, digits: 1), unit: unit).issue == nil)
            }
        }
    }

    /// 18,5 wird ohne Komma zu 185. Vorgeschlagen wird nur, was dann auch passt.
    @Test func vergessenesKomma() {
        #expect(draft(.bodyFat, "185").issue == .implausible(maybe: "18,5"))
        #expect(draft(.weight, "784").issue == .implausible(maybe: "78,4"))
        #expect(draft(.bodyFat, "1850").issue == .implausible(maybe: nil))
        #expect(draft(.bodyFat, "185,0").issue == .implausible(maybe: nil))
        #expect(draft(.bodyFat, "18,5").issue == nil)
        #expect(draft(.boneMass, "34").issue == .implausible(maybe: "3,4"))
        // Möglich, aber selten: lässt sich sichern, die Frage nach dem Komma steht trotzdem da.
        #expect(draft(.bodyFat, "65").doubt == "6,5" && draft(.bodyFat, "65").result(at: noon)?.value == 65)
        #expect(draft(.bloodGlucose, "33", unit: "mmol/l").doubt == "3,3" && draft(.visceralFat, "55").doubt == "5,5")
        for quiet in [draft(.bodyFat, "38"), draft(.bodyFat, "65,0"), draft(.bodyFat, "185"), draft(.weight, "184"), draft(.bloodGlucose, "184")] { #expect(quiet.doubt == nil) }
    }

    @Test func blutdruck() {
        #expect(draft(.bloodPressure, "128", "82").result(at: noon).map { BodyText.value($0) } == "128/82\u{a0}mmHg")
        #expect(draft(.bloodPressure, "128").issue == .incomplete && draft(.bloodPressure, "", "82").issue == .incomplete)
        #expect(draft(.bloodPressure, "82", "128").issue == .reversed && draft(.bloodPressure, "128", "8").issue == .implausible(maybe: nil))
    }

    @Test func einheiten() throws {
        let sugar = try #require(draft(.bloodGlucose, "5,4", unit: "mmol/l").result(at: noon))
        #expect(sugar.standard.value == 97 && sugar.standard.unit == "mg/dl" && BodyText.value(sugar) == "5,4\u{a0}mmol/l")
        #expect(BodyText.value(BodyResult(kind: .visceralFat, value: 6, date: noon)) == "Stufe\u{a0}6" && BodyText.value(BodyResult(kind: .bmi, value: 23.4, date: noon)) == "23,4")
        // Zum Ändern steht im Feld, was eingetragen wurde.
        let again = BodyDraft(sugar)
        #expect(again.text == "5,4" && again.unit == "mmol/l" && BodyDraft(BodyResult(kind: .weight, value: 80, date: noon)).text == "80")
        // Auch beide Nachkommastellen, sonst rundete schon ein neues Datum den Wert.
        #expect(BodyDraft(BodyResult(kind: .weight, value: 80.45, date: noon)).text == "80,45" && BodyDraft(BodyResult(kind: .bodyFat, value: 0.185 * 100, date: noon)).text == "18,5")
    }

    @Test func tagesverlauf() {
        let later = noon.addingTimeInterval(3600), day = DayKey(noon)
        var records: [DayKey: DayRecord] = [:]
        records.add([
            BodyResult(kind: .weight, value: 80.4, date: later), BodyResult(kind: .weight, value: 81, date: noon), BodyResult(kind: .bodyFat, value: 18.5, date: noon),
            BodyResult(kind: .bloodPressure, value: 120, lower: 80, date: noon), BodyResult(kind: .bloodPressure, value: 130, lower: 90, date: later),
            BodyResult(kind: .bloodGlucose, value: 5.4, unit: "mmol/l", date: noon), BodyResult(kind: .muscleMass, value: 38, date: noon),
        ])
        // Beim Gewicht gilt der letzte Stand, beim Blutdruck der Schnitt.
        #expect(records[day]?.weightKg == 80.4 && records[day]?.bodyFat == 0.185 && records[day]?.systolic == 125 && records[day]?.diastolic == 85 && records[day]?.bloodGlucose == 97)
        // Misst außerdem ein Gerät, zählen beide.
        var measured: [DayKey: DayRecord] = [day: DayRecord(day: day)]
        measured[day]?.systolic = 120; measured[day]?.diastolic = 80
        measured.add([BodyResult(kind: .bloodPressure, value: 150, lower: 96, date: noon)])
        #expect(measured[day]?.systolic == 135 && measured[day]?.diastolic == 88)
        var empty: [DayKey: DayRecord] = [:]
        empty.add([BodyResult(kind: .muscleMass, value: 38, date: noon)])
        #expect(empty.isEmpty)
    }

    @Test func gleicheMessung() {
        let fat = BodyResult(kind: .bodyFat, value: 18.5, date: noon), evening = noon.addingTimeInterval(7 * 3600)
        #expect(fat.isSameMeasurement(as: BodyResult(kind: .bodyFat, value: 18.5, date: evening)))
        #expect(!fat.isSameMeasurement(as: BodyResult(kind: .bodyFat, value: 18.6, date: noon)) && !fat.isSameMeasurement(as: BodyResult(kind: .bodyFat, value: 18.5, date: noon.addingTimeInterval(86_400))))
        let pressure = BodyResult(kind: .bloodPressure, value: 120, lower: 80, date: noon)
        #expect(pressure.isSameMeasurement(as: BodyResult(kind: .bloodPressure, value: 120, lower: 80, date: noon)))
        #expect(!pressure.isSameMeasurement(as: BodyResult(kind: .bloodPressure, value: 120, lower: 80, date: evening)))
    }

    /// Das Beispiel zeigt in Liste und Verlauf dieselbe Zahl.
    @Test func beispielStimmtUeberein() {
        let demo = DemoData.make(), own = UserCollections(demo: demo)
        #expect(own.bodyResults.contains { $0.kind == .bodyFat } && Set(own.bodyResults.map(\.id)).count == own.bodyResults.count)
        var records = demo.input.records
        records.add(own.bodyResults)
        for result in own.bodyResults where [.weight, .bodyFat].contains(result.kind) {
            #expect(records[result.day]?.weightKg == demo.input.records[result.day]?.weightKg)
            #expect(abs((records[result.day]?.bodyFat ?? 0) - (demo.input.records[result.day]?.bodyFat ?? 1)) < 1e-12)
        }
        for result in own.bodyResults { #expect(result.kind.limits(in: result.unit).contains(result.value)) }
    }
}

/// Der Weg nach Apple Health gegen einen Ersatz.
@MainActor @Suite struct KoerperspeicherTests {
    private let noon = DayKey(year: 2026, month: 3, day: 10).start().addingTimeInterval(43_200)
    private func setUp(_ access: FakeBodyStore.Access = .granted) -> (FakeBodyStore, BodyPhone, BodyBook) {
        let store = FakeBodyStore(access), phone = BodyPhone()
        return (store, phone, BodyBook(store: store, host: phone))
    }
    private func fat(_ value: Double = 18.5, id: UUID = UUID()) -> BodyResult { BodyResult(id: id, kind: .bodyFat, value: value, date: noon) }

    /// Danach liegt der Wert nur noch in Apple Health. Was es dort nicht gibt, bleibt hier.
    @Test func ziehtNachHealthUm() async throws {
        let (store, phone, book) = setUp()
        let muscle = BodyResult(kind: .muscleMass, value: 38, date: noon), fat = fat()
        let outcome = try await book.add([fat, muscle])
        #expect(outcome.problem == nil && phone.phoneBody == [muscle])
        #expect(await store.saved.keys.sorted { $0.uuidString < $1.uuidString } == [fat.id])
        let list = await book.entries()
        #expect(Set(list.entries) == [BodyEntry(fat, .health), BodyEntry(muscle, .phone)] && list.problem == nil)
        #expect(phone.openWrites == 0)
    }

    /// Gefragt wird erst beim ersten Eintrag, nur nach dieser Art und nie beim Nachreichen.
    @Test func fragtErstBeimEintragen() async throws {
        let (store, phone, book) = setUp(.unasked)
        #expect(await store.asked.isEmpty)
        let quiet = try await book.add([fat()])
        await book.handOver()
        #expect(await store.asked.isEmpty && quiet.problem == nil && phone.phoneBody.count == 1)
        #expect(await book.ask(for: [BodyResult(kind: .muscleMass, value: 38, date: noon)]) == nil)
        #expect(await store.asked.isEmpty)
        #expect(await book.ask(for: [BodyResult(kind: .bloodGlucose, value: 95, date: noon)]) == nil)
        #expect(await store.asked == [[.bloodGlucose]])
        #expect(await book.ask(for: [BodyResult(kind: .bloodGlucose, value: 99, date: noon)]) == nil)
        #expect(await store.asked.count == 1)
    }

    @Test func abgelehntBleibtInLichtstand() async throws {
        let (store, phone, book) = setUp(.denied)
        let fat = fat()
        let outcome = try await book.add([fat])
        #expect(outcome.problem != nil && phone.phoneBody == [fat])
        // Erlaubt die Person es später, zieht der Wert beim nächsten Laden um.
        await store.set(.granted); await book.handOver()
        #expect(phone.phoneBody.isEmpty)
        #expect(await store.saved[fat.id] == fat)
    }

    /// Derselbe Befund noch einmal: kein zweiter Eintrag, auch wenn der erste aus einer anderen App stammt.
    @Test func keinWertZweimal() async throws {
        let (store, phone, book) = setUp()
        _ = try await book.add([fat()])
        let again = try await book.add([fat(), fat()])
        #expect(again.known.count == 2)
        #expect(await store.saved.count == 1)
        await store.add(other: BodyResult(kind: .weight, value: 80, date: noon))
        let scale = try await book.add([BodyResult(kind: .weight, value: 80, date: noon.addingTimeInterval(600))])
        #expect(scale.known.count == 1)
        // Auch zwei gleiche Zeilen auf einmal und Werte, die nur hier liegen.
        let muscle = BodyResult(kind: .muscleMass, value: 38, date: noon)
        let twice = try await book.add([muscle, BodyResult(kind: .muscleMass, value: 38, date: noon)])
        #expect(twice.known.count == 1 && phone.phoneBody == [muscle])
    }

    /// Vor dem ersten Fragen ist Apple Health leer zu sehen. Verglichen wird deshalb erst danach.
    @Test func gleicherWertAusEinerAnderenApp() async throws {
        let (store, phone, book) = setUp(.unasked)
        await store.add(other: BodyResult(kind: .bodyFat, value: 18.5, date: noon.addingTimeInterval(-3600)))
        let fat = fat()
        _ = await book.ask(for: [fat])
        let outcome = try await book.add([fat])
        #expect(outcome.known == [fat] && phone.phoneBody.isEmpty)
        #expect(await store.saved.isEmpty)
    }

    /// Steht ein Nachreichen vorn in der Reihe, nimmt es den neuen Wert nicht mit, bevor er verglichen ist.
    @Test func nachreichenWartetAufDenVergleich() async throws {
        let (store, phone, book) = setUp()
        await store.add(other: BodyResult(kind: .bodyFat, value: 18.5, date: noon))
        phone.phoneBody = [BodyResult(kind: .weight, value: 80, date: noon)]
        async let hand: Void = book.handOver()
        async let outcome = book.add([fat()])
        let known = try await outcome.known
        await hand
        #expect(known.count == 1 && phone.phoneBody.isEmpty)
        #expect(await store.saved.values.map(\.kind) == [.weight])
    }

    /// Beginnt das Beispiel, während der Wert noch auf Apple Health wartet, bleibt er bei den eigenen Daten.
    @Test func wechselZumBeispielVerliertNichts() async throws {
        let (store, phone, book) = setUp()
        let fat = fat(), example = BodyResult(kind: .waist, value: 83, date: noon)
        await store.beforeReading { await phone.showDemo([example]) }
        let outcome = try await book.add([fat])
        #expect(outcome.known.isEmpty && outcome.problem == nil && phone.phoneBody == [example] && phone.own == [fat])
        #expect(await store.saved.isEmpty)
        phone.hideDemo(); await book.handOver()
        #expect(phone.phoneBody.isEmpty)
        #expect(await store.saved[fat.id] == fat)
    }

    /// Nach „Alle eigenen Daten löschen“ taucht ein wartender Wert nicht wieder auf.
    @Test func loeschenAllerDatenGewinnt() async throws {
        let (store, phone, book) = setUp()
        await store.beforeReading { await phone.erase() }
        _ = try await book.add([fat()])
        #expect(phone.phoneBody.isEmpty)
        #expect(await store.saved.isEmpty)
    }

    /// Nachgereicht wird nichts, was eine andere App inzwischen gebracht hat.
    @Test func nachreichenVerdoppeltNichts() async throws {
        let (store, phone, book) = setUp(.denied)
        _ = try await book.add([fat()])
        await store.add(other: BodyResult(kind: .bodyFat, value: 18.5, date: noon.addingTimeInterval(600)))
        await store.set(.granted); await book.handOver()
        #expect(phone.phoneBody.isEmpty)
        #expect(await store.saved.isEmpty)
    }

    /// Lässt sich nichts sichern, etwa bei voller Platte, stimmt trotzdem, was die Meldung sagt.
    @Test func sichernScheitert() async throws {
        let (store, phone, book) = setUp()
        let muscle = BodyResult(kind: .muscleMass, value: 38, date: noon), fat = fat()
        _ = try await book.add([muscle, fat])
        phone.isFull = true
        var other = muscle; other.value = 39
        let changed = other
        await #expect(throws: BodyPhone.Full.self) { try await book.change(muscle.id, to: changed) }
        await #expect(throws: BodyPhone.Full.self) { try await book.remove(muscle) }
        #expect(phone.phoneBody == [muscle])
        // Was nur in Apple Health liegt, ist nach dem Löschen dort wirklich weg.
        try await book.remove(fat)
        #expect(await store.saved.isEmpty)
    }

    /// Zwei Einträge kurz hintereinander kommen beide an.
    @Test func zweiSchnellHintereinander() async throws {
        let (store, phone, book) = setUp()
        let fat = fat(), weight = BodyResult(kind: .weight, value: 80, date: noon)
        async let one = book.add([fat])
        async let two = book.add([weight])
        _ = try await (one, two)
        #expect(await Set(store.saved.keys) == [fat.id, weight.id])
        #expect(phone.phoneBody.isEmpty)
    }

    /// Gewicht aus älteren Versionen zieht mit seiner Kennung um. Beim zweiten Versuch entsteht kein zweites.
    @Test func altesGewichtZiehtUm() {
        var data = UserData()
        let old = LocalValue(kind: .weight, amount: 80.4, date: noon), water = LocalValue(kind: .water, amount: 300, date: noon)
        data.change(\.localValues) { $0 = [old, water] }
        #expect(data.copyOldWeights() == [old.id])
        #expect(data.copyOldWeights() == [old.id])
        #expect(data.own.bodyResults.map(\.id) == [old.id] && data.own.bodyResults.first?.value == 80.4 && data.own.localValues.count == 2)
        data.handedOver(old.id)
        #expect(data.own.localValues == [water])
    }

    @Test func aendernUndLoeschenZiehenNach() async throws {
        let (store, phone, book) = setUp()
        let fat = fat()
        _ = try await book.add([fat])
        try await book.change(fat.id, to: self.fat(17.9, id: fat.id))
        #expect(await store.saved[fat.id]?.value == 17.9)
        #expect(await store.saved.count == 1)
        try await book.remove(fat)
        #expect(await store.saved.isEmpty && phone.phoneBody.isEmpty)
        #expect(await book.entries().entries.isEmpty && phone.openWrites == 0)
    }

    /// Ohne Recht bleibt der alte Stand, und die App sagt es.
    @Test func aendernOhneRechtLaesstDenAltenStehen() async throws {
        let (store, phone, book) = setUp()
        let fat = fat()
        _ = try await book.add([fat])
        await store.set(.denied)
        await #expect(throws: FakeBodyStore.Problem.self) { try await book.change(fat.id, to: self.fat(17.9, id: fat.id)) }
        await #expect(throws: FakeBodyStore.Problem.self) { try await book.remove(fat) }
        #expect(await store.saved[fat.id] == fat && phone.phoneBody.isEmpty && phone.openWrites == 0)
    }

    /// Endet die App nach dem Schreiben, steht der Eintrag kurz an beiden Orten. Er zählt einmal, und Löschen erwischt beide.
    @Test func abbruchVerdoppeltNichts() async throws {
        let (store, phone, book) = setUp()
        let fat = fat()
        _ = try await book.add([fat])
        phone.phoneBody = [fat]
        #expect(await book.entries().entries.map(\.id) == [fat.id])
        await book.handOver()
        #expect(phone.phoneBody.isEmpty)
        #expect(await store.saved.count == 1)
        phone.phoneBody = [fat]
        try await book.remove(fat)
        #expect(await store.saved.isEmpty && phone.phoneBody.isEmpty)
    }

    /// Löscht jemand, während das Nachreichen läuft, taucht der Wert nicht wieder auf.
    @Test func loeschenWaehrendDesNachreichens() async throws {
        let (store, phone, book) = setUp(.unasked)
        let fat = fat()
        _ = try await book.add([fat])
        await store.set(.granted)
        async let hand: Void = book.handOver()
        async let gone: Void = book.remove(fat)
        _ = try await (hand, gone)
        #expect(await store.saved.isEmpty && phone.phoneBody.isEmpty)
    }

    @Test func beispieldatenBleibenHier() async throws {
        let (store, phone, book) = setUp(.unasked)
        phone.isBodyDemo = true
        let fat = fat()
        _ = await book.ask(for: [fat]); _ = try await book.add([fat]); await book.handOver()
        try await book.change(fat.id, to: self.fat(17, id: fat.id))
        #expect(phone.phoneBody.map(\.value) == [17])
        #expect(await book.entries().entries.map(\.place) == [.phone])
        try await book.remove(fat)
        #expect(phone.phoneBody.isEmpty)
        #expect(await store.asked.isEmpty)
        #expect(await store.calls == 0)
    }

    /// Ist Apple Health nicht lesbar, fehlt nur dessen Teil, und der Grund steht da.
    @Test func unlesbaresHealth() async throws {
        let (store, phone, book) = setUp()
        let muscle = BodyResult(kind: .muscleMass, value: 38, date: noon)
        _ = try await book.add([muscle])
        await store.breakReading()
        let list = await book.entries()
        #expect(list.entries == [BodyEntry(muscle, .phone)] && list.problem != nil && phone.phoneBody == [muscle])
    }
}

@MainActor final class BodyPhone: BodyHost {
    var isBodyDemo = false, phoneBody: [BodyResult] = [], openWrites = 0, bodyGeneration = 0
    /// Die eigenen, solange das Beispiel zu sehen ist.
    private(set) var own: [BodyResult] = []
    func showDemo(_ example: [BodyResult]) { own = phoneBody; phoneBody = example; isBodyDemo = true; bodyGeneration += 1 }
    func hideDemo() { phoneBody = own; own = []; isBodyDemo = false; bodyGeneration += 1 }
    func erase() { phoneBody = []; bodyGeneration += 1 }
    private var cache = RecordCache()
    struct Full: Error {}
    /// Wie in der App: Erst ändert sich der Speicher, dann scheitert die Platte.
    var isFull = false
    func changePhoneBody(_ change: (inout [BodyResult]) -> Void) async throws { change(&phoneBody); if isFull { throw Full() } }
    func beginBodyWrite() -> RecordCache.Ticket { openWrites += 1; return cache.beginWrite() }
    func endBodyWrite(_ ticket: RecordCache.Ticket, _ result: BodyResult?, changed: Bool) { openWrites -= 1; cache.endWrite(ticket, nil) }
}

actor FakeBodyStore: BodyStore {
    enum Access { case unasked, granted, denied }
    enum Problem: BodyAccessProblem { case unasked, denied, broken; var isNeverAsked: Bool { self == .unasked } }
    private(set) var saved: [UUID: BodyResult] = [:], asked: [Set<BodyKind.HealthGroup>] = [], calls = 0
    private var other: [BodyResult] = [], access: Access, isBroken = false
    init(_ access: Access) { self.access = access }
    func set(_ access: Access) { self.access = access }
    func add(other result: BodyResult) { other.append(result) }
    func breakReading() { isBroken = true }

    func needsBodyAccess(_ groups: Set<BodyKind.HealthGroup>) -> Bool { calls += 1; return access == .unasked }
    func requestBodyAccess(_ groups: Set<BodyKind.HealthGroup>) { asked.append(groups); access = .granted }
    func ownBody() throws -> [BodyResult] { calls += 1; if isBroken { throw Problem.broken }; return Array(saved.values) }
    private var hook: (@Sendable () async -> Void)?
    /// Läuft einmal, während die App auf Apple Health wartet.
    func beforeReading(_ work: @escaping @Sendable () async -> Void) { hook = work }
    func body(like result: BodyResult) async -> [BodyResult] {
        calls += 1
        if let work = hook { hook = nil; await work() }
        return access == .unasked ? [] : (Array(saved.values) + other).filter { $0.kind == result.kind && $0.day == result.day }
    }
    func saveBody(_ result: BodyResult) async throws { calls += 1; await Task.yield(); try check(); saved[result.id] = result }
    func deleteBody(_ result: BodyResult) throws { calls += 1; guard saved[result.id] != nil else { return }; try check(); saved[result.id] = nil }
    private func check() throws { switch access { case .unasked: throw Problem.unasked; case .denied: throw Problem.denied; case .granted: break } }
}

/// FFMI und Grundumsatz: Lichtstand rechnet selbst, neben dem Wert vom Gerät.
@Suite struct BerechneteKoerperwerteTests {
    private let day = DayKey(year: 2026, month: 6, day: 12)
    private func result(_ kind: BodyKind, _ value: Double, _ day: DayKey? = nil) -> BodyResult { BodyResult(kind: kind, value: value, date: (day ?? self.day).start().addingTimeInterval(36_000)) }
    private func profile(height: Double? = 180) -> UserProfile { var one = UserProfile(); one.heightCm = height; one.sex = .male; one.birthDate = DayKey(year: 1996, month: 6, day: 12).start(); return one }

    @Test func ausDerMagermasse() {
        let all = BodyEstimate.all([result(.leanMass, 66.7), result(.weight, 78.6), result(.bodyFat, 20)], record: nil, on: day, profile: profile())
        #expect(all.map(\.text) == ["20,6", "1811\u{a0}kcal"] && all.allSatisfy { $0.basis == .leanMass })
    }

    @Test func ausGewichtUndFett() {
        var record = DayRecord(day: day); record.weightKg = 80; record.bodyFat = 0.2
        let all = BodyEstimate.all([], record: record, on: day, profile: profile())
        #expect(all.map(\.text) == ["19,8", "1752\u{a0}kcal"] && all.allSatisfy { $0.basis == .weightAndFat })
    }

    /// Ohne Magermasse gilt Mifflin-St Jeor: 10 × 80 + 6,25 × 180 − 5 × 30 + 5.
    @Test func nurGewicht() {
        let all = BodyEstimate.all([result(.weight, 80)], record: nil, on: day, profile: profile())
        #expect(all.map(\.kind) == [.basalRate] && all[0].basis == .weight && abs(all[0].value - 1780) < 1)
        #expect(BodyEstimate.all([result(.weight, 80)], record: nil, on: day, profile: profile(height: nil)).isEmpty)
    }

    /// Ohne Größe kein FFMI, und nie Werte eines anderen Tags.
    @Test func wasFehlt() {
        #expect(BodyEstimate.all([result(.leanMass, 66.7)], record: nil, on: day, profile: profile(height: nil)).map(\.kind) == [.basalRate])
        #expect(BodyEstimate.all([result(.leanMass, 66.7, day.adding(-1))], record: nil, on: day, profile: profile()).isEmpty)
    }

    /// Sie bleiben in Lichtstand und ändern weder Tageswerte noch Verbrauch.
    @Test func bleibenHier() {
        var records: [DayKey: DayRecord] = [:]
        records.add([result(.ffmi, 20.6), result(.muscleProtein, 12.1), result(.basalRate, 1840)])
        #expect(records.isEmpty && [BodyKind.ffmi, .muscleProtein, .basalRate].allSatisfy { $0.healthGroup == nil && $0.isDeviceEstimate })
        var draft = BodyDraft(.basalRate); draft.text = "1.840"
        #expect(draft.result(at: day.start())?.value == 1840)
    }
}
