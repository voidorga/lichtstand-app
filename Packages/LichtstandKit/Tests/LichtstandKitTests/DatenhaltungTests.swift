import Foundation
import Testing
@testable import LichtstandKit

/// Eigene Daten und Beispieldaten: Was gespeichert, gezeigt und exportiert wird.
@Suite struct DatenhaltungTests {
    /// Die App bleibt über Mitternacht offen, oder sie wird Tage später wieder geöffnet.
    @Test func tageswechsel() {
        let evening = DayKey(at(lastDay, 23.99), calendar: berlin), morning = DayKey(at(lastDay, 24.01), calendar: berlin), chosen = lastDay.adding(-1)
        #expect(evening == lastDay && morning == lastDay.adding(1))
        #expect(evening.following(from: evening, to: morning) == morning)
        #expect(evening.following(from: evening, to: lastDay.adding(3)) == lastDay.adding(3))
        #expect(chosen.following(from: evening, to: morning) == chosen)
    }

    /// iOS startet die App am Vorabend im Hintergrund, geöffnet wird sie erst am Morgen: Schon der erste Blick muss den neuen Tag bringen.
    @Test func startAmVorabend() {
        let morning = lastDay.adding(1)
        var days = ShownDays(today: lastDay)
        // `#expect` nimmt keinen Aufruf, der etwas ändert.
        let same = days.move(to: lastDay), moved = days.move(to: morning)
        #expect(!same && moved && days.today == morning && days.selected == morning)
        let again = days.move(to: morning)
        days.selected = lastDay.adding(-3)
        let later = days.move(to: lastDay.adding(2))
        #expect(!again && later && days.today == lastDay.adding(2) && days.selected == lastDay.adding(-3))
    }

    /// Trainingsblatt um 23:50 Uhr geöffnet, am Morgen die Dauer geändert: Das Training bleibt am alten Tag.
    @Test func trainingsblattUeberMitternacht() {
        let opened = at(lastDay, 23.0 + 50.0 / 60), first = lastDay.trainingStart(minutes: 60, now: opened, keeping: opened, calendar: berlin)
        #expect(first == opened.addingTimeInterval(-3600))
        #expect(lastDay.trainingStart(minutes: 45, now: opened.addingTimeInterval(300), keeping: first, calendar: berlin) == opened.addingTimeInterval(300 - 2700))
        #expect(lastDay.trainingStart(minutes: 45, now: at(lastDay.adding(1), 7), keeping: first, calendar: berlin) == first)
    }

    /// Die App sieht kurz nach Mitternacht selbst nach, auch an den Tagen mit Zeitumstellung.
    @Test func naechsterBlickAufDenTag() {
        for day in [lastDay, DayKey(year: 2026, month: 3, day: 29), DayKey(year: 2026, month: 10, day: 25), DayKey(year: 2026, month: 12, day: 31)] {
            let midnight = day.adding(1, calendar: berlin).start(berlin)
            for left in [0.5, 90, 1800] {
                let now = midnight.addingTimeInterval(-left), wait = DayKey.nextCheck(after: now, calendar: berlin)
                #expect(abs(wait - left - 1) < 0.01)
                #expect(DayKey(now, calendar: berlin) == day && DayKey(now.addingTimeInterval(wait), calendar: berlin) == day.adding(1, calendar: berlin))
            }
            #expect(DayKey.nextCheck(after: midnight, calendar: berlin) == 3600)
            #expect(DayKey.nextCheck(after: midnight.addingTimeInterval(-7200), calendar: berlin) == 3600)
        }
    }

    private let noon = at(lastDay, 12)

    private func meal(_ name: String) -> MealEntry { MealEntry(date: noon, slot: .lunch, food: Food(id: name, name: name, per100g: Nutrients(kcal: 100)), grams: 100) }

    /// Inhalt der Dateien, so wie `LocalStore` ihn schreibt.
    private func files(_ data: UserData) throws -> [String: Data] {
        try Dictionary(uniqueKeysWithValues: UserCollections.files.map { ($0.file, try $0.encode(data.own)) })
    }

    private func ownData() -> UserData {
        var data = UserData()
        data.change(\.settings) { $0.onboardingDone = true }
        data.change(\.profile) { $0.name = "Eigen"; $0.waterGoalMl = 3000 }
        data.change(\.journal) { $0.append(JournalEntry(day: lastDay, tagID: "alcohol", value: 2, updated: self.noon)) }
        data.change(\.meals) { $0.append(self.meal("Eigenes")) }
        data.change(\.sessions) { $0.append(session()) }
        data.change(\.labResults) { $0.save([LabResult(markerID: "ldl", day: lastDay, value: 99, unit: "mg/dl")]) }
        return data
    }

    private func startSamples(_ data: inout UserData) {
        data.useSamples()
        let demo = DemoData.make(days: 20, now: at(lastDay, 19), calendar: berlin)
        data.show(sample: UserCollections(demo: demo), for: lastDay)
    }

    @Test func eigeneDatenUeberlebenDasBeispiel() throws {
        var data = ownData()
        let before = try files(data)
        startSamples(&data)
        #expect(data.isDemo && data.shown.meals.count > 1 && !data.shown.meals.contains { $0.food.name == "Eigenes" })
        // Im Beispiel eintragen und löschen.
        data.change(\.meals) { $0 = [self.meal("Beispiel")] }
        data.change(\.journal) { $0.removeAll() }
        data.change(\.sessions) { $0.removeAll() }
        data.change(\.profile) { $0.name = "Beispiel" }
        data.change(\.labResults) { $0.save([LabResult(markerID: "hdl", day: lastDay, value: 60, unit: "mg/dl")]) }
        #expect(data.shown.meals.map(\.food.name) == ["Beispiel"] && data.shown.profile.name == "Beispiel")
        for (name, content) in try files(data) where name != "einstellungen.json" { #expect(content == before[name], "\(name) wurde mit Beispieldaten verändert") }

        #expect(data.own.meals.map(\.food.name) == ["Eigenes"] && data.own.profile.name == "Eigen" && data.own.journal.count == 1 && data.own.sessions.count == 1)
        #expect(try files(data) == before)
    }

    @Test func einstellungenGeltenInBeidenFaellen() {
        var data = ownData()
        startSamples(&data)
        data.change(\.settings) { $0.weatherEnabled = true; $0.historyDays = 90 }
        #expect(data.shown.settings.weatherEnabled && data.own.settings.weatherEnabled && data.own.settings.historyDays == 90 && data.own.settings.onboardingDone)
    }

    /// Frisch gelesene Daten zeigen nie ein Beispiel, und bis das Beispiel da ist, sind nie die eigenen zu sehen.
    @Test func neuGeleseneDatenMischenSichNicht() {
        var data = ownData()
        startSamples(&data)
        var again = UserData(own: data.own)
        #expect(!again.isDemo && again.shown.meals.map(\.food.name) == ["Eigenes"] && again.own.meals.count == 1)
        again.useSamples()
        #expect(again.isDemo && again.needsSample(for: lastDay) && again.shown.meals.isEmpty && again.own.meals.count == 1)
        startSamples(&again)
        #expect(!again.needsSample(for: lastDay) && again.needsSample(for: lastDay.adding(1)))
    }

    // MARK: Update mit eingeschaltetem Demo-Modus

    /// Alles, was die App in ihrem Ordner liegen hat, so wie Fassung 1.1 es mit eingeschaltetem Demo-Modus hinterließ.
    private func oldFolder(_ own: UserData) throws -> URL {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("update-\(UUID().uuidString)", isDirectory: true)
        var store = FileStore(folder: home, confidentialFolder: home.appendingPathComponent("vertraulich"))
        try store.save(own)
        let url = home.appendingPathComponent("einstellungen.json")
        var settings = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(settings["demoMode"] == nil)
        settings["demoMode"] = true
        try JSONSerialization.data(withJSONObject: settings).write(to: url)
        return home
    }

    /// Wer den Demo-Modus beim Update an hatte, sieht danach seine eigenen Daten, unverändert und beschreibbar. Ohne eigene bleibt alles leer.
    @Test(arguments: [true, false]) func updateMitEingeschaltetemDemoModus(_ hasOwn: Bool) throws {
        var before = hasOwn ? ownData() : UserData()
        before.change(\.settings) { $0.onboardingDone = true; $0.notifyMorning = true }
        if hasOwn { before.change(\.plans) { $0 = planWorld().own.plans } }
        let home = try oldFolder(before)
        defer { try? FileManager.default.removeItem(at: home) }
        func store() -> FileStore { FileStore(folder: home, confidentialFolder: home.appendingPathComponent("vertraulich")) }

        var first = store()
        var data = UserData(own: try first.load())
        #expect(!data.isDemo)
        #expect(try files(data) == files(before) && files(UserData(own: data.shown)) == files(before), "Zu sehen ist genau das Eigene")
        #expect(data.shown.meals.map(\.food.name) == (hasOwn ? ["Eigenes"] : []) && data.shown.profile == before.own.profile)
        #expect(data.shown.settings.onboardingDone && data.shown.settings.notifyMorning, "Die übrigen Einstellungen bleiben")
        // Der Kalender bekommt wieder die eigenen Pläne, der Export wieder die eigenen Tage.
        #expect(data.ownPlans(first.plans) == OwnPlans(before.own.plans))
        #expect(String(decoding: try UserExport(data, records: [lastDay: record(lastDay)]).json(), as: UTF8.self).contains("\"days\""))

        // Eintragen geht sofort und landet bei den eigenen, danach ist der alte Schlüssel weg.
        data.change(\.meals) { $0.append(self.meal("Danach")) }
        data.change(\.settings) { $0.historyDays = 90 }
        try first.save(data)
        var again = store()
        let read = try again.load()
        #expect(read.meals.map(\.food.name) == (hasOwn ? ["Eigenes", "Danach"] : ["Danach"]))
        #expect(try files(UserData(own: read)) == files(data))
        let saved = String(decoding: try Data(contentsOf: home.appendingPathComponent("einstellungen.json")), as: UTF8.self)
        #expect(!saved.contains("demoMode") && saved.contains("historyDays"))
        // Von den erfundenen Werten steht in keiner Datei etwas.
        let invented = UserCollections(demo: DemoData.make(days: 20, now: at(lastDay, 19), calendar: berlin))
        #expect(!invented.labResults.isEmpty && read.labResults.allSatisfy { own in !invented.labResults.contains { $0.id == own.id } } && read.documents.isEmpty && read.cycle.isEmpty)
        #expect(!invented.profile.name.isEmpty && read.profile.name != invented.profile.name)
    }

    /// Widgets und Uhr lagen noch auf dem erfundenen Stand: Davon bleibt nichts, der Wecker war auch damals der eigene.
    @Test func alterStandMitErfundenenWertenIstLeer() throws {
        func old(_ json: Data, _ isInvented: Bool, at path: [String]) throws -> Data {
            var object = try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any])
            if path.isEmpty { object["isDemo"] = isInvented } else {
                var inner = try #require(object[path[0]] as? [String: Any]); inner["isDemo"] = isInvented; object[path[0]] = inner
            }
            return try JSONSerialization.data(withJSONObject: object)
        }
        let full = Snapshot(day: lastDay, updated: noon, sleep: 81, headline: "Gut", waterMl: 500, waterGoalMl: 3000, bedtime: noon)
        let plain = try JSONEncoder().encode(full), empty = Snapshot(day: lastDay, updated: noon)
        #expect(try JSONDecoder().decode(Snapshot.self, from: old(plain, true, at: [])) == empty)
        #expect(try JSONDecoder().decode(Snapshot.self, from: old(plain, false, at: [])) == full)

        var alarm = WakeAlarm(); alarm.weekdays = [1, 2, 3]
        let wake = PhoneWake(alarm: alarm.armed(at: noon, calendar: berlin), isArmed: true, at: noon)
        let state = try JSONEncoder().encode(PhoneState(snapshot: full, routines: StarterRoutines.all, exercises: Array(ExerciseLibrary.all.prefix(3)), maxHeartRate: 187, sent: noon, wake: wake))
        let left = try JSONDecoder().decode(PhoneState.self, from: old(state, true, at: ["snapshot"]))
        #expect(left.droppedInvented && left.snapshot == empty && left.routines.isEmpty && left.exercises.isEmpty && left.maxHeartRate == 0 && left.wake == wake && left.sent == noon)
        for data in [state, try old(state, false, at: ["snapshot"])] {
            let kept = try JSONDecoder().decode(PhoneState.self, from: data)
            #expect(!kept.droppedInvented && kept.snapshot == full && !kept.routines.isEmpty && kept.exercises.count == 3 && kept.maxHeartRate == 187 && kept.wake == wake)
        }
        #expect(!String(decoding: state, as: UTF8.self).contains("droppedInvented"))
    }

    /// Lehnt Apple Health einen echten Eintrag ab, während Beispieldaten zu sehen sind, geht er zu den eigenen.
    @Test func echterEintragBleibtEigen() {
        var data = ownData()
        startSamples(&data)
        let water = LocalValue(kind: .water, amount: 250, date: noon)
        data.keep(water)
        #expect(data.own.localValues == [water] && data.shown.localValues.isEmpty)
        data.handedOver(water.id)
        #expect(data.own.localValues.isEmpty)
    }

    /// Schlägt an, wenn eine neue Sammlung in `UserCollections.files` fehlt: Sie würde weder gespeichert noch exportiert.
    @Test func jedeSammlungWirdGespeichertUndExportiert() throws {
        let names = Mirror(reflecting: UserCollections()).children.compactMap(\.label)
        // Die Änderungen liegen in zwei Dateien: Körbe vertraulicher Gespräche stehen für sich.
        #expect(Set(UserCollections.files.map(\.key)) == Set(names + ["confidentialBaskets"])); #expect(UserCollections.files.count == names.count + 1)
        #expect(Set(UserCollections.files.map(\.file)).count == names.count + 1)

        var data = ownData()
        data.change(\.recipes) { $0 = [Recipe(name: "Eintopf", ingredients: [Recipe.Ingredient(food: self.meal("Linsen").food, grams: 200)])] }
        data.change(\.exerciseNotes) { $0["plank"] = "Ellbogen unter die Schultern" }
        data.change(\.localValues) { $0 = [LocalValue(kind: .weight, amount: 80, date: self.noon)] }
        data.change(\.bodyResults) { $0 = [BodyResult(kind: .bloodPressure, value: 120, lower: 80, date: self.noon, changed: self.noon)] }
        let id = UUID()
        data.change(\.efforts) { $0[id] = 7 }
        data.change(\.pulsePeaks) { $0 = [PulsePeak(id: id, date: self.noon, bpm: 191, isDismissed: true)] }
        var read = UserCollections()
        for file in UserCollections.files { try file.decode(try file.encode(data.own), &read) }
        #expect(try files(UserData(own: read)) == files(data)); #expect(read.recipes == data.own.recipes && read.exerciseNotes == data.own.exerciseNotes && !read.exerciseNotes.isEmpty && read.localValues == data.own.localValues && read.pulsePeaks == data.own.pulsePeaks && read.bodyResults == data.own.bodyResults)

        let json = try #require(try JSONSerialization.jsonObject(with: UserExport(data, records: [lastDay: record(lastDay)]).json()) as? [String: Any])
        // Vertrauliche Gespräche und ihre Körbe sind die einzige Ausnahme.
        #expect(UserCollections.files.filter(\.isConfidential).map(\.key) == ["confidential", "confidentialBaskets"] && json["confidential"] == nil && json["confidentialBaskets"] == nil)
        #expect(Set(names).subtracting(["confidential"]).isSubset(of: json.keys)); #expect((json["efforts"] as? [String: Double]) == [id.uuidString: 7])
        #expect((json["days"] as? [Any])?.count == 1 && (json["recipes"] as? [Any])?.count == 1 && (json["localValues"] as? [Any])?.count == 1)
    }

    /// Der Export enthält auch mit Beispieldaten nur Eigenes.
    @Test func exportOhneBeispieldaten() throws {
        var data = ownData()
        startSamples(&data)
        let text = String(decoding: try UserExport(data, records: [lastDay: record(lastDay)]).json(), as: UTF8.self)
        #expect(text.contains("Eigenes") && !text.contains("\"days\""))
    }

    @Test func aeltereEinstellungenBleibenLesbar() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"onboardingDone":true,"demoMode":true,"coach":"unbekannt"}"#.utf8))
        #expect(old.onboardingDone && old.historyDays == 365 && old.coach == .rules)
    }

    /// Die Vorgaben fürs Krafttraining kamen später dazu, und eine neue darf die alten nicht mitreißen.
    @Test func vorgabenFuersKrafttraining() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"onboardingDone":true}"#.utf8))
        #expect(old.strength == StrengthSettings() && old.strength.fillsSets && old.strength.defaultRest == 120 && old.strength.playsSound)
        let part = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"strength":{"defaultRest":90}}"#.utf8))
        #expect(part.strength.defaultRest == 90 && part.strength.fillsSets && part.strength.playsSound && part.strength.showsPulse)
        var own = AppSettings()
        own.strength.fillsSets = false; own.strength.defaultRest = 45; own.strength.playsSound = false; own.strength.showsPulse = false
        let again = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(own))
        #expect(again == own)
    }

    /// Eine Datei aus der Zeit vor der Frage nach dem Namen fragt einmal nach, „Nicht jetzt“ übersteht das Speichern.
    @Test func frageNachDemNamen() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"onboardingDone":true,"weatherEnabled":true}"#.utf8)), profile = UserProfile()
        #expect(!settings.skipsNameQuestion && settings.weatherEnabled && settings.asksForName(profile))
        profile.name = " \n"; #expect(settings.asksForName(profile) && profile.firstName == nil, "Leerraum ist kein Name")
        profile.name = "  Kim Beispiel "; #expect(!settings.asksForName(profile) && profile.firstName == "Kim" && UserProfile.trimmed(profile.name) == "Kim Beispiel")
        profile.name = ""; settings.skipsNameQuestion = true
        let read = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(read == settings && read.skipsNameQuestion && !read.asksForName(profile))
        #expect(!AppSettings().asksForName(profile), "In der Einrichtung steht das Feld schon da")
    }

    // MARK: Laden und Eintragen gleichzeitig

    private func loaded(water: Double?) -> [DayKey: DayRecord] { var r = DayRecord(day: lastDay); r.waterMl = water; return [lastDay: r] }

    @Test func eintragWaehrendDesLadensBleibt() {
        var cache = RecordCache()
        let load = cache.ticket, write = cache.beginWrite()
        cache.endWrite(write) { $0 = self.loaded(water: 250) }
        #expect(cache.take(loaded(water: nil), hasAccess: true, days: 365, for: load) == .outdated); #expect(cache.records[lastDay]?.waterMl == 250)
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 365, for: cache.ticket) == .taken); #expect(cache.records[lastDay]?.waterMl == 250)
    }

    /// Das Schreiben beginnt vor dem Laden und endet danach: Das Ergebnis kennt den Wert vielleicht schon und würde ihn doppelt zählen.
    @Test func offenesSchreibenVerwirftDasErgebnis() {
        var cache = RecordCache()
        let write = cache.beginWrite(), load = cache.ticket
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 365, for: load) == .outdated)
        cache.endWrite(write, nil)
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 365, for: load) == .taken)
    }

    @Test func nachDemUmschaltenZaehltNichtsAltesMehr() {
        var cache = RecordCache()
        let load = cache.ticket, write = cache.beginWrite()
        cache.reset()
        cache.endWrite(write) { $0 = self.loaded(water: 250) }
        #expect(cache.records.isEmpty && !cache.isCurrent(load)); #expect(cache.take(loaded(water: 500), hasAccess: true, days: 365, for: load) == .foreign)
        #expect(cache.records.isEmpty); #expect(cache.take(loaded(water: 100), hasAccess: true, days: 365, for: cache.ticket) == .taken)
    }

    /// Die Tagessumme zeigt einen Eintrag sofort, ob er in Apple Health oder nur in der App liegt, und vergisst ihn ebenso schnell.
    @Test func tagessummeWartetNichtAufDieRechnung() {
        var cache = RecordCache()
        #expect(cache.day(lastDay, with: []) == nil)
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 365, for: cache.ticket) == .taken)
        let noon = lastDay.start().addingTimeInterval(12 * 3600)
        let glass = LocalValue(kind: .water, amount: 300, date: noon), old = LocalValue(kind: .water, amount: 100, date: noon.addingTimeInterval(-86400))
        #expect(cache.day(lastDay, with: [glass, old])?.waterMl == 550 && cache.records[lastDay]?.waterMl == 250)
        #expect(cache.day(lastDay, with: [old])?.waterMl == 250)
        cache.endWrite(cache.beginWrite()) { $0.add(glass) }
        #expect(cache.day(lastDay, with: [])?.waterMl == 550)
    }

    /// Nur ein gelungenes Laden darf Widgets und Uhr überschreiben, nicht ein Eintrag nach einem Ladefehler.
    @Test func veroeffentlichtWirdErstNachDemLaden() {
        var cache = RecordCache()
        let early = cache.ticket, write = cache.beginWrite()
        #expect(cache.take(loaded(water: nil), hasAccess: true, days: 365, for: early) == .outdated && cache.loaded == nil)
        cache.endWrite(write) { $0 = self.loaded(water: 250) }
        #expect(cache.loaded == nil && cache.records[lastDay]?.waterMl == 250)
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 365, for: cache.ticket) == .taken && cache.loaded != nil)
        let old = cache.ticket
        cache.reset()
        #expect(cache.loaded == nil && cache.take(loaded(water: 1), hasAccess: true, days: 365, for: old) == .foreign && cache.loaded == nil)
    }

    /// Die Einstellung sagt nur, was gelesen werden soll. Es zählt das letzte gelungene Lesen.
    @Test func gelesenIstNurWasGelesenWurde() {
        var cache = RecordCache()
        #expect(cache.readDays == 0)
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 90, for: cache.ticket) == .taken && cache.readDays == 90)
        let early = cache.ticket
        cache.endWrite(cache.beginWrite()) { $0 = self.loaded(water: 300) }
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 365, for: early) == .outdated && cache.readDays == 90)
        #expect(cache.take(loaded(water: 300), hasAccess: true, days: 365, for: cache.ticket) == .taken && cache.readDays == 365)
        cache.reset()
        #expect(cache.readDays == 0)
    }

    /// Ohne Zugriff gelingt das Laden leer. Trainings fehlen dann genauso wie nach einem Fehler, bis eins mit Zugriff klappt.
    @Test func ohneZugriffFehlenDieTrainings() {
        var cache = RecordCache()
        #expect(cache.lacksValues)
        #expect(cache.take([:], hasAccess: false, days: 365, for: cache.ticket) == .taken && cache.loaded != nil && cache.lacksValues)
        // Zugriff erlaubt, aber das Lesen scheitert: Es kommt kein Ergebnis, also bleibt es dabei, auch beim nächsten Versuch.
        let write = cache.beginWrite()
        cache.endWrite(write) { $0 = self.loaded(water: 250) }
        #expect(cache.lacksValues, "Ein eigener Eintrag ist kein Training aus Apple Health")
        #expect(cache.take(loaded(water: 250), hasAccess: true, days: 365, for: cache.ticket) == .taken && !cache.lacksValues)
        cache.reset()
        #expect(cache.lacksValues)
    }

    @Test func beispielHatEinVollstaendigesGericht() {
        let demo = UserCollections(demo: DemoData.make(days: 10, now: noon))
        #expect(demo.recipes.first?.ingredients.count == 4 && !demo.meals.isEmpty && demo.plans.count == 1)
    }

    @Test func eigeneLebensmittelFallenNieAusDerListe() {
        let own = Food(id: "own", name: "Linsensuppe", per100g: Nutrients(kcal: 80))
        var foods = [own]
        for i in 0..<5 { foods.use(Food(id: "off-\(i)", name: "Produkt \(i)", per100g: Nutrients(kcal: 100)), limit: 3) }
        #expect(foods.map(\.id) == ["off-4", "off-3", "off-2", "own"])
        foods.use(own, limit: 3)
        #expect(foods.map(\.id) == ["own", "off-4", "off-3"])
    }

    // MARK: Austausch

    @Test func standAusAeltererVersionBleibtLesbar() throws {
        let full = Snapshot(day: lastDay, updated: noon, sleep: 81, recovery: 70, energyCurve: [Sample(noon, 50)], headline: "Gut", waterMl: 500, bedtime: noon, tonightNeedMinutes: 480)
        let data = try JSONEncoder().encode(full)
        #expect(try JSONDecoder().decode(Snapshot.self, from: data) == full)
        var old = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        old["stressIsAverage"] = nil
        #expect(try JSONDecoder().decode(Snapshot.self, from: JSONSerialization.data(withJSONObject: old)) == full)
    }

    @Test func spaeteBewertungKommtAn() throws {
        let id = UUID(), message = try WireFormat.encode(WatchEvent.strengthEffort(sessionID: id, value: 8))
        guard case .strengthEffort(let session, let value)? = try WireFormat.decode(WatchEvent.self, from: message) else { Issue.record("falsches Ereignis"); return }
        #expect(session == id && value == 8)
    }
}
