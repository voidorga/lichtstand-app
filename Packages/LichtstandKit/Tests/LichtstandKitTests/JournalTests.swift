import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

private let feeling = DefaultTags.morningFeeling

@Suite struct JournalgruppenTests {
    @Test func gruppenDerMitgelieferten() {
        let night: Set = ["late-meal", "late-training", "screen-in-bed", "reading", "magnesium", "melatonin", "cool-bedroom", "earplugs"]
        #expect(Set(DefaultTags.all.filter { $0.category == .night }.map(\.id)) == night)
        #expect(feeling.category == .night && feeling.input == .scale && feeling.isActive && !feeling.isCustom && IDForm.tag.fits(feeling.id))
        #expect(!DefaultTags.all.contains { $0.id == feeling.id } && DefaultTags.start.count == DefaultTags.all.count + 1)
    }

    @Test func eigeneFolgenDerTageszeitBisManWaehlt() throws {
        var tag = JournalTag(id: "custom-1", name: "Lesen", symbol: "book", daypart: .evening, isCustom: true)
        #expect(tag.category == .night)
        #expect(JournalTag(id: "custom-2", name: "Lesen", symbol: "book", daypart: .morning, isCustom: true).category == .everyday)
        tag.category = .everyday
        #expect(tag.category == .everyday && tag.daypart == .evening)
        #expect(try JSONDecoder().decode(JournalTag.self, from: JSONEncoder().encode(tag)) == tag)
    }

    /// Dateien ohne das neue Feld bleiben lesbar, und ohne eigene Wahl steht es auch nicht darin.
    @Test func aeltereDateien() throws {
        let old = #"{"id":"late-meal","name":"Spät gegessen","symbol":"fork.knife","input":{"yesNo":{}},"daypart":"evening","isPinned":false,"isActive":true,"isCustom":false}"#
        let tag = try JSONDecoder().decode(JournalTag.self, from: Data(old.utf8))
        #expect(tag.category == .night)
        let written = String(decoding: try JSONEncoder().encode(tag), as: UTF8.self)
        #expect(!written.contains("isNight") && written.contains("daypart"))
    }

    @Test func angeheftetesStehtVorn() {
        var tags = DefaultTags.start
        #expect(tags.shown(in: .everyday).map(\.id) == ["mood", "alcohol"])
        #expect(tags.shown(in: .night).map(\.id) == ["late-meal", "late-training", "screen-in-bed", feeling.id])
        let last = tags.count - 1
        tags[last].isPinned = true
        #expect(tags.shown(in: .night).first?.id == feeling.id)
        tags[last].category = .everyday
        #expect(tags.shown(in: .everyday).map(\.id) == ["mood", "alcohol", feeling.id] && tags.shown(in: .night).count == 3)
    }

    @Test func sortierenLaesstAnderesStehen() {
        var tags = DefaultTags.all
        tags.arrange(["alcohol", "mood"])
        #expect(tags.first?.id == "alcohol" && tags[16].id == "mood" && tags.count == DefaultTags.all.count)
        #expect(tags.indices.allSatisfy { $0 == 0 || $0 == 16 || tags[$0] == DefaultTags.all[$0] })
        let before = tags
        tags.arrange(["alcohol", "gibt es nicht"])
        #expect(tags == before)
    }

    /// Ein Ziel im anderen Block landet am Rand des eigenen, statt zurückzuspringen.
    @Test func verschiebenImEigenenBlock() {
        let night = ["late-meal", "late-training", "screen-in-bed", feeling.id]
        func moved(_ source: Int, to target: Int) -> [String] {
            var tags = DefaultTags.start
            for index in tags.indices where tags[index].id == "screen-in-bed" || tags[index].id == feeling.id { tags[index].isPinned = true }
            tags.move(in: .night, from: IndexSet(integer: source), to: target)
            // Alles außerhalb der Gruppe bleibt, wo es war.
            #expect(tags.filter { !night.contains($0.id) } == DefaultTags.start.filter { !night.contains($0.id) })
            return tags.shown(in: .night).map(\.id)
        }
        // Angeheftet sind die ersten beiden.
        let start = ["screen-in-bed", feeling.id, "late-meal", "late-training"], swappedRest = ["screen-in-bed", feeling.id, "late-training", "late-meal"]
        let swappedPinned = [feeling.id, "screen-in-bed", "late-meal", "late-training"]
        #expect(moved(3, to: 2) == swappedRest)
        #expect(moved(3, to: 0) == swappedRest)
        #expect(moved(2, to: 4) == swappedRest)
        #expect(moved(2, to: 0) == start)
        #expect(moved(0, to: 2) == swappedPinned)
        #expect(moved(0, to: 4) == swappedPinned)
        #expect(moved(1, to: 0) == swappedPinned)
        #expect(moved(1, to: 1) == start)
        #expect(moved(9, to: 0) == start)
    }

    /// Heute steht die Nacht noch bevor, nach Mitternacht ist derselbe Tag gestern.
    @Test func gefuehlErstNachDerNacht() {
        let tomorrow = lastDay.adding(1, calendar: berlin), yesterday = lastDay.adding(-1, calendar: berlin)
        #expect(!feeling.isShown(on: lastDay, today: lastDay) && !feeling.isShown(on: tomorrow, today: lastDay))
        #expect(feeling.isShown(on: yesterday, today: lastDay) && feeling.isShown(on: lastDay, today: tomorrow))
        #expect(DefaultTags.all.allSatisfy { $0.isShown(on: lastDay, today: lastDay) })
        #expect(DefaultTags.start.shown(in: .night).contains(feeling), "Das Blatt am Morgen braucht den Eintrag immer")
    }
}

/// Einmaliger Wechsel auf die kürzere Vorgabe.
@Suite struct JournalumstellungTests {
    /// Alle mitgelieferten Einträge mit der früheren Vorgabe.
    private var formerTags: [JournalTag] {
        DefaultTags.all.map { tag in
            var copy = tag
            if let old = DefaultTags.former[tag.id] { copy.isActive = old.isActive; copy.isPinned = old.isPinned }
            return copy
        }
    }
    private func old(_ tags: [JournalTag], _ journal: [JournalEntry] = []) throws -> UserCollections {
        var own = UserCollections()
        own.settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"onboardingDone":true}"#.utf8))
        own.tags = tags; own.journal = journal
        return own
    }
    private func entry(_ id: String, _ value: Double = 1) -> JournalEntry { JournalEntry(day: lastDay, tagID: id, value: value, updated: at(lastDay, 20)) }
    private func active(_ own: UserCollections) -> Set<String> { Set(own.tags.filter(\.isActive).map(\.id)) }
    private let short: Set = ["mood", "alcohol", "late-meal", "late-training", "screen-in-bed", feeling.id]

    @Test func neueAppIstSchonUmgestellt() {
        var own = UserCollections()
        #expect(active(own) == short && own.settings.hasNewJournal)
        // Auch wer genau die frühere Vorgabe einschaltet, behält sie.
        own.tags = formerTags + [feeling]
        let chosen = own.tags
        own.settle()
        #expect(own.tags == chosen)
    }

    @Test func fruehereVorgabe() throws {
        #expect(Set(DefaultTags.former.keys) == Set(DefaultTags.all.map(\.id)))
        let custom = JournalTag(id: "custom-1", name: "Lesen", symbol: "book", daypart: .evening, isPinned: true, isCustom: true)
        let journal = [entry("sauna", 0), entry("custom-1")]
        var own = try old([custom] + formerTags, journal)
        #expect(!own.settings.hasNewJournal)
        own.settle()
        // „Sauna“ ist beantwortet und bleibt an, auch mit „Nein“.
        #expect(active(own) == short.union(["sauna", "custom-1"]))
        #expect(own.tags.first == custom && own.journal == journal && own.settings.hasNewJournal && own.settings.onboardingDone)
        #expect(own.tags.filter { $0.isPinned && !$0.isCustom }.map(\.id) == ["mood", "alcohol"])
        #expect(own.tags.count == DefaultTags.all.count + 2)
    }

    @Test func eigeneReihenfolgeBleibt() throws {
        var own = try old(formerTags.reversed())
        own.settle()
        #expect(own.tags.dropLast().map(\.id) == DefaultTags.all.reversed().map(\.id) && active(own) == short)
    }

    /// Was vorher aus war, geht durch eine alte Antwort nicht wieder an.
    @Test func ausgeblendetesBleibtAus() throws {
        var own = try old(formerTags, [entry("pain")])
        own.settle()
        #expect(active(own) == short)
    }

    @Test func eigeneAuswahlBleibt() throws {
        func changed(_ id: String, _ edit: (inout JournalTag) -> Void) -> [JournalTag] {
            var tags = formerTags
            for index in tags.indices where tags[index].id == id { edit(&tags[index]) }
            return tags
        }
        for tags in [changed("sauna") { $0.isActive = false }, changed("pain") { $0.isActive = true }, changed("sauna") { $0.isPinned = true }, changed("mood") { $0.isPinned = false },
                     Array(formerTags.dropLast())] {
            var own = try old(tags)
            own.settle()
            #expect(Array(own.tags.dropLast()) == tags && own.tags.last == feeling && own.settings.hasNewJournal)
        }
    }

    /// Nach dem ersten Mal ändert sich nichts mehr, und „Gefühl am Morgen“ steht nur einmal da.
    @Test func nurEinmal() throws {
        var own = try old(formerTags)
        own.settle()
        own.tags = formerTags + [feeling]
        let chosen = own.tags
        own.settle(); own.settle()
        #expect(own.tags == chosen)
    }

    private func withFiles(_ own: UserCollections, _ damage: (URL) throws -> Void, _ check: (FileStore, UserCollections, URL) throws -> Void) throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("lichtstand-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        func store() -> FileStore { FileStore(folder: home, confidentialFolder: home.appendingPathComponent("vertraulich", isDirectory: true)) }
        var first = store()
        try first.save(UserData(own: own))
        // So lag die Datei vor der Umstellung da.
        try Data(#"{"onboardingDone":true}"#.utf8).write(to: home.appendingPathComponent("einstellungen.json"))
        try damage(home)
        var files = store(), loaded: UserCollections
        do { loaded = try files.load() } catch let problem as FileStore.LoadProblem { loaded = problem.collections }
        try check(files, loaded, home)
    }

    @Test func ausDateienUndZurueck() throws {
        try withFiles(try old(formerTags, [entry("sauna")]), { _ in }) { files, loaded, _ in
            var files = files
            #expect(active(loaded) == short.union(["sauna"]))
            try files.save(UserData(own: loaded))
            let again = try files.load()
            #expect(again.tags == loaded.tags && again.settings == loaded.settings)
        }
    }

    /// Ohne die Antworten ist nicht zu sagen, was an bleiben muss.
    @Test func beschaedigteAntworten() throws {
        let own = try old(formerTags, [entry("sauna")])
        try withFiles(own, { try Data("kaputt".utf8).write(to: $0.appendingPathComponent("tagebuch.json")) }) { files, loaded, _ in
            var files = files
            #expect(loaded.tags == formerTags + [feeling] && loaded.settings.hasNewJournal)
            try files.save(UserData(own: loaded))
            let again = try files.load()
            #expect(again.tags == loaded.tags)
        }
    }

    /// Die Auswahl ist verloren und beginnt neu, vor und nach der Umstellung. Beantwortetes bleibt an, auch nach dem nächsten Start.
    @Test(arguments: [false, true]) func beschaedigteAuswahl(_ isRenewed: Bool) throws {
        let own = try old(formerTags, [entry("sauna", 0), entry("pain")])
        try withFiles(own, { home in
            try Data("kaputt".utf8).write(to: home.appendingPathComponent("tags.json"))
            if isRenewed { try JSONEncoder().encode(AppSettings()).write(to: home.appendingPathComponent("einstellungen.json")) }
        }) { files, loaded, _ in
            var files = files
            #expect(active(loaded) == short.union(["sauna", "pain"]) && loaded.journal == own.journal && loaded.settings.hasNewJournal)
            #expect(loaded.tags.map(\.id) == DefaultTags.start.map(\.id))
            try files.save(UserData(own: loaded))
            let again = try files.load()
            #expect(again.tags == loaded.tags)
        }
    }

    /// Gesperrt ist nur für jetzt: Dieser Start ändert nichts, der nächste holt es nach. Ein Ordner an der Stelle der Datei verhält sich wie eine gesperrte.
    @Test(arguments: ["tagebuch.json", "tags.json"]) func gesperrteDatei(_ name: String) throws {
        let own = try old(formerTags, [entry("sauna")])
        var kept = Data()
        try withFiles(own, { home in
            let file = home.appendingPathComponent(name)
            kept = try Data(contentsOf: file)
            try FileManager.default.removeItem(at: file)
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        }) { files, loaded, home in
            var files = files
            #expect(!loaded.settings.hasNewJournal)
            if name == "tagebuch.json" { #expect(loaded.tags == formerTags + [feeling]) }
            #expect(throws: FileStore.SaveProblem.self, "Leere Antworten dürfen nichts überschreiben") {
                var data = UserData(own: loaded)
                data.change(\.journal) { $0.append(entry("mood", 4)) }
                data.change(\.tags) { $0.removeLast() }
                try files.save(data)
            }
            let file = home.appendingPathComponent(name)
            try FileManager.default.removeItem(at: file)
            try kept.write(to: file)
            let next = try files.load()
            #expect(next.settings.hasNewJournal && next.tags.contains { $0.id == "sauna" })
            if name == "tags.json" { #expect(active(next) == short.union(["sauna"])) }
        }
    }

    /// Einstellungen verloren: Einträge und Antworten bleiben, wie sie sind.
    @Test func beschaedigteEinstellungen() throws {
        let own = try old(formerTags, [entry("sauna")])
        try withFiles(own, { try Data("kaputt".utf8).write(to: $0.appendingPathComponent("einstellungen.json")) }) { _, loaded, _ in
            #expect(loaded.tags == formerTags + [feeling] && loaded.journal == own.journal)
        }
    }
}

/// „Gefühl am Morgen“ bleibt auf dem iPhone und zählt nicht als Einfluss.
@Suite struct GefuehlAmMorgenTests {
    /// Mit und ohne den Eintrag ist jede Antwort gleich, auch wenn er freigegeben oder umbenannt ist.
    @Test func gehtNieHinaus() throws {
        var without = World.shared
        without.own.tags.removeAll { $0.id == feeling.id }
        without.compute()
        for change: (inout JournalTag) -> Void in [{ _ in }, { $0.isShared = true }, { $0.isShared = true; $0.isCustom = true; $0.name = "Lesen" }] {
            var tag = feeling
            change(&tag)
            var with = without
            with.own.tags.append(tag)
            for back in 0..<80 { with.own.journal.append(JournalEntry(day: lastDay.adding(-back, calendar: berlin), tagID: tag.id, value: Double(1 + back % 5), updated: at(lastDay, 8))) }
            with.output.insights.append(JournalInsight(tagID: tag.id, tagName: tag.name, outcome: .sleep, difference: 9, differenceText: "Geheim", daysWith: 9, daysWithout: 9, certainty: 0.99, isHelpful: true))
            for channel in ActionSpec.Channel.allCases {
                let old = without.get("get_journal", period(30), channel), new = with.get("get_journal", period(30), channel)
                #expect(old == new && new["not_shared"]?.double == 0 && new["tags"]?.items?.isEmpty == false, "\(channel)")
            }
            #expect(AreaExport.data(.journal, in: without.read) == AreaExport.data(.journal, in: with.read))
            let coach = CoachValues(with.own, Settled(), records: with.records, output: with.output, completed: [], needsHealthAccess: false)
            #expect(!coach.insights.contains { $0.tagID == tag.id })
            let write = ActionEngine.plan("set_journal_entry", ["tag_id": .string(tag.id), "date": .string(lastDay.description), "value": 4], channel: .assistant, in: with.edit())
            #expect(throws: ActionFailure.self) { _ = try write.get() }
        }
    }

    /// Dieselben Antworten sind bei „Stimmung“ ein Einblick und hier keiner. Auch die übrigen Einblicke bleiben gleich.
    @Test func keinEinfluss() {
        let isGood: (Int) -> Bool = { $0 % 3 == 0 }
        let records = history(80) { _, r in r.overnightHRV = 60 + Double((r.day.number * 37) % 11) * 0.8 + (isGood(r.day.number - 1) ? 14 : 0) }
        func journal(_ id: String) -> [JournalEntry] { (1..<80).map { back in let day = DayKey(number: lastDay.number - back); return JournalEntry(day: day, tagID: id, value: isGood(day.number) ? 5 : 1) } }
        func output(_ entries: [JournalEntry]) -> EngineOutput {
            Engine.run(EngineInput(records: records, profile: adult, journal: entries, tags: DefaultTags.start), now: at(lastDay, 22), calendar: berlin)
        }
        let mood = output(journal("mood")), both = output(journal("mood") + journal(feeling.id)), alone = output(journal(feeling.id))
        #expect(!mood.insights.isEmpty && both.insights.map(\.id) == mood.insights.map(\.id) && alone.insights.isEmpty)
        let progress = InsightProgress.all(tags: DefaultTags.start, journal: journal("mood") + journal(feeling.id), reports: both.days, today: lastDay)
        #expect(progress.map(\.id) == ["mood"])
    }
}

@Suite struct JournalwocheTests {
    private func start(_ back: Int, today: DayKey = lastDay) -> Int { today.days(since: JournalWeek.start(containing: today.adding(-back, calendar: berlin), today: today, calendar: berlin), calendar: berlin) }

    @Test func heuteStehtInDerMitte() {
        // Ein Mittwoch, ein Sonntag, ein Montag und die Tage um beide Zeitumstellungen.
        for today in [lastDay, DayKey(year: 2026, month: 6, day: 21), DayKey(year: 2026, month: 6, day: 22), DayKey(year: 2026, month: 3, day: 30), DayKey(year: 2026, month: 10, day: 26)] {
            #expect(JournalWeek.start(containing: today, today: today, calendar: berlin) == today.adding(-3, calendar: berlin))
            #expect([0, 3, 4, 10, 11].map { start($0, today: today) } == [3, 3, 10, 10, 17], "\(today)")
            #expect(start(-2, today: today) == 3)
        }
    }

    @Test func seitenOhneLuecken() {
        let pages = JournalWeek.starts(from: lastDay, today: lastDay, calendar: berlin)
        #expect(pages.count == 13 && pages.last == lastDay.adding(-3, calendar: berlin))
        #expect(zip(pages, pages.dropFirst()).allSatisfy { $1.days(since: $0, calendar: berlin) == 7 })
        let far = lastDay.adding(-200, calendar: berlin), long = JournalWeek.starts(from: far, today: lastDay, calendar: berlin)
        #expect(long.first == JournalWeek.start(containing: far, today: lastDay, calendar: berlin))
        #expect(JournalWeek.starts(from: lastDay.adding(-5000, calendar: berlin), today: lastDay, calendar: berlin).count == 105)
    }

    /// Um Mitternacht rückt eine ältere Seite um einen Tag mit, sie springt nicht.
    @Test func ueberMitternacht() {
        let tomorrow = lastDay.adding(1, calendar: berlin)
        for page in JournalWeek.starts(from: lastDay, today: lastDay, calendar: berlin) {
            let next = JournalWeek.start(containing: page.adding(3, calendar: berlin), today: tomorrow, calendar: berlin)
            #expect(next == page.adding(1, calendar: berlin))
        }
    }

    @Test func spanneDerNacht() {
        #expect(JournalNight.span(after: DayKey(year: 2026, month: 12, day: 27), calendar: berlin) == "27.–28.\u{A0}Dez.")
        #expect(JournalNight.span(after: DayKey(year: 2026, month: 12, day: 31), calendar: berlin) == "31.\u{A0}Dez.–1.\u{A0}Jan.")
        #expect(JournalNight.spoken(after: DayKey(year: 2026, month: 2, day: 28), calendar: berlin) == "Nacht vom 28. Februar auf den 1. März")
    }
}
