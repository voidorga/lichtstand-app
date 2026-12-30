import Foundation
import Testing
@testable import LichtstandKit

/// Wann die App nach der letzten Nacht fragt und zu welchem Tag die Antworten gehören.
@Suite struct NachtfrageTests {
    private let tags = DefaultTags.start

    private func calendar(_ zone: String = "Europe/Berlin") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }
    private func ask(_ day: DayKey, _ hour: Int, _ minute: Int = 0, asked: DayKey? = nil, tags: [JournalTag]? = nil, journal: [JournalEntry] = [], in zone: String = "Europe/Berlin") throws -> DayKey? {
        let calendar = try self.calendar(zone)
        let now = try #require(calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute)))
        return NightQuestion.day(at: now, asked: asked, tags: tags ?? self.tags, journal: journal, calendar: calendar)
    }

    @Test func antwortenGehoerenZumVortag() throws {
        #expect(try ask(DayKey(year: 2026, month: 5, day: 12), 8) == DayKey(year: 2026, month: 5, day: 11))
        #expect(try ask(DayKey(year: 2026, month: 5, day: 12), 23, 59) == DayKey(year: 2026, month: 5, day: 11))
        #expect(try ask(DayKey(year: 2027, month: 1, day: 1), 9) == DayKey(year: 2026, month: 12, day: 31))
    }

    /// Um 0:30 Uhr steht die Nacht noch bevor.
    @Test func erstAbVierUhr() throws {
        let day = DayKey(year: 2026, month: 5, day: 12)
        #expect(try ask(day, 0, 30) == nil)
        #expect(try ask(day, 3, 59) == nil)
        #expect(try ask(day, 4) == day.adding(-1))
    }

    @Test func einmalJeKalendertag() throws {
        let day = DayKey(year: 2026, month: 5, day: 12)
        #expect(try ask(day, 8, asked: day) == nil)
        #expect(try ask(day, 22, asked: day) == nil)
        #expect(try ask(day.adding(1), 3, asked: day) == nil)
        #expect(try ask(day.adding(1), 5, asked: day) == day)
        let newYear = DayKey(year: 2027, month: 1, day: 1), last = DayKey(year: 2026, month: 12, day: 31)
        #expect(try ask(newYear, 9, asked: newYear) == nil)
        #expect(try ask(newYear, 9, asked: last) == last)
    }

    /// Beide Umstellungen: Der Tag hat 23 oder 25 Stunden, gefragt wird trotzdem einmal und für den Vortag.
    @Test func zeitumstellung() throws {
        for day in [DayKey(year: 2026, month: 3, day: 29), DayKey(year: 2026, month: 10, day: 25)] {
            #expect(try ask(day, 4) == DayKey(year: day.year, month: day.month, day: day.day - 1))
            #expect(try ask(day, 4, asked: day) == nil)
            #expect(try ask(day, 23, 30, asked: day) == nil)
            #expect(try ask(day.adding(1), 7, asked: day) == day)
        }
    }

    /// Nach einem Flug nach Westen ist es noch einmal gestern.
    @Test func zeitzoneZurueck() throws {
        let day = DayKey(year: 2026, month: 5, day: 12)
        #expect(try ask(day.adding(-1), 20, asked: day, in: "America/Los_Angeles") == nil)
        #expect(try ask(day, 8, asked: day, in: "America/Los_Angeles") == nil)
        #expect(try ask(day.adding(1), 8, asked: day, in: "America/Los_Angeles") == day)
    }

    /// Stand die Uhr einmal weit in der Zukunft, bliebe die Frage sonst jahrelang aus.
    @Test func verstellteUhrSperrtNicht() throws {
        let day = DayKey(year: 2026, month: 5, day: 12)
        #expect(try ask(day, 8, asked: DayKey(year: 2031, month: 1, day: 1)) == day.adding(-1))
    }

    @Test func nurWennEtwasOffenIst() throws {
        let day = DayKey(year: 2026, month: 5, day: 12), night = tags.shown(in: .night)
        let all = night.map { JournalEntry(day: day.adding(-1), tagID: $0.id, value: 0) }
        #expect(night.count > 1)
        #expect(try ask(day, 8, journal: all) == nil)
        #expect(try ask(day, 8, journal: Array(all.dropLast())) == day.adding(-1))
        // Antworten eines anderen Tages zählen nicht.
        #expect(try ask(day.adding(1), 8, journal: all) == day)
    }

    @Test func ohneEintragFuerNachts() throws {
        var off = tags
        for index in off.indices where off[index].category == .night { off[index].isActive = false }
        #expect(try ask(DayKey(year: 2026, month: 5, day: 12), 8, tags: off) == nil)
        #expect(try ask(DayKey(year: 2026, month: 5, day: 12), 8, tags: []) == nil)
    }

    // MARK: Was in der App los ist

    private let free = NightQuestion.Situation(isReady: true, isDemo: false, isCovered: false, hasTappedNotice: false)
    private let today = DayKey(year: 2026, month: 5, day: 12)

    private func step(_ day: DayKey, _ hour: Int, _ situation: NightQuestion.Situation, asked: DayKey? = nil, journal: [JournalEntry] = []) throws -> NightQuestion.Step {
        let calendar = try self.calendar()
        let now = try #require(calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour)))
        return NightQuestion.step(at: now, in: situation, asked: asked, tags: tags, journal: journal, calendar: calendar)
    }
    private func changed(_ change: (inout NightQuestion.Situation) -> Void) -> NightQuestion.Situation { var copy = free; change(&copy); return copy }

    @Test func vorrang() throws {
        #expect(try step(today, 8, free) == .ask(today.adding(-1)))
        #expect(try step(today, 8, changed { $0.isReady = false }) == .nothing)
        #expect(try step(today, 8, changed { $0.isDemo = true }) == .nothing)
        #expect(try step(today, 8, changed { $0.isCovered = true }) == .nothing)
        #expect(try step(today, 8, changed { $0.hasTappedNotice = true }) == .nothing)
        #expect(try step(today, 8, free, asked: today) == .nothing, "Am Tag der Einrichtung")
    }

    @Test func krafttraining() throws {
        let start = try #require(try calendar().date(from: DateComponents(year: 2026, month: 5, day: 12, hour: 7)))
        #expect(try step(today, 8, changed { $0.trainingStart = start }) == .nothing)
        #expect(try step(today, 20, changed { $0.trainingStart = start }) == .ask(today.adding(-1)), "Eine vergessene Einheit sperrt nicht")
    }

    /// Das Blatt blieb liegen, die App war nur angehalten.
    @Test func offenesBlattAmNaechstenMorgen() throws {
        let open = changed { $0.open = today.adding(-1) }, next = today.adding(1)
        #expect(try step(today, 9, open, asked: today) == .nothing)
        #expect(try step(next, 3, open, asked: today) == .nothing, "Vor 4 Uhr bleibt es stehen")
        #expect(try step(next, 8, open, asked: today) == .ask(today))
        let all = tags.shown(in: .night).map { JournalEntry(day: today, tagID: $0.id, value: 0) }
        #expect(try step(next, 8, open, asked: today, journal: all) == .close)
        var notice = open; notice.hasTappedNotice = true
        #expect(try step(next, 8, notice, asked: today) == .nothing)
        // Nach einem Flug nach Westen ist die Nacht noch dieselbe.
        #expect(try step(today.adding(-1), 20, open, asked: today) == .nothing)
    }

    @Test func mengeHinUndZurueck() {
        #expect(JournalAmount.raised(nil, by: 2) == 0 && JournalAmount.raised(0, by: 2) == 2)
        #expect(JournalAmount.lowered(2, by: 2) == 0 && JournalAmount.lowered(1, by: 2) == 0)
        #expect(JournalAmount.lowered(0, by: 2) == nil && JournalAmount.lowered(nil, by: 2) == nil)
        #expect(JournalAmount.raised(0.2, by: 0.1) == 0.3 && JournalAmount.raised(JournalAmount.most, by: 1) == JournalAmount.most)
    }
}
