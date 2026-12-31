import Foundation
import Testing
@testable import LichtstandKit

/// Welcher Himmel zu welcher Sonne gehört.
@Suite struct SunTimesTests {
    private func sun(_ rise: Double, _ set: Double, on day: DayKey) -> SunTimes {
        SunTimes(sunrises: [at(day, rise), at(day.adding(1), rise)], sunsets: [at(day, set), at(day.adding(1), set)], isDay: true)
    }

    /// Berlin Ende Dezember: Um 17 Uhr ist es Nacht, nach der Uhr wäre es noch Tag.
    @Test func winter() {
        let day = DayKey(year: 2026, month: 12, day: 27), sun = sun(8.28, 15.96, on: day)
        for (hour, light) in [(3, .night), (7.5, .night), (7.8, .morning), (9, .morning), (9.5, .day), (14.8, .day), (15.2, .evening), (16.5, .evening), (17, .night), (23.9, .night)] as [(Double, SunTimes.Light)] {
            #expect(sun.light(at: at(day, hour)) == light, "\(hour) Uhr")
        }
    }

    /// Im Juni ist es um 21 Uhr noch Abend und um 5 Uhr schon Morgen.
    @Test func sommer() {
        let sun = sun(4.7, 21.5, on: lastDay)
        for (hour, light) in [(1, .night), (4.2, .morning), (5.5, .morning), (6, .day), (20, .day), (20.6, .evening), (22.1, .evening), (22.3, .night)] as [(Double, SunTimes.Light)] {
            #expect(sun.light(at: at(lastDay, hour)) == light, "\(hour) Uhr")
        }
    }

    /// Die App bleibt über Nacht offen: Der zweite Tag der Antwort gilt.
    @Test func naechsterMorgen() {
        let sun = sun(4.7, 21.5, on: lastDay), next = lastDay.adding(1)
        #expect(sun.light(at: at(next, 0.5)) == .night && sun.light(at: at(next, 5)) == .morning && sun.light(at: at(next, 12)) == .day)
    }

    /// Der Tag am Ort liegt nicht am Tag des iPhones: Es zählen nur die Zeitpunkte.
    @Test func andereZeitzone() {
        let rise = Date(timeIntervalSince1970: 1_798_390_907), set = Date(timeIntervalSince1970: 1_798_443_741)
        let sun = SunTimes(sunrises: [rise], sunsets: [set], isDay: false)
        #expect(sun.light(at: rise.addingTimeInterval(-7200)) == .night && sun.light(at: rise) == .morning && sun.light(at: rise.addingTimeInterval(20_000)) == .day)
    }

    @Test func sehrKurzerTag() {
        let sun = sun(11.5, 12.5, on: lastDay)
        #expect(sun.light(at: at(lastDay, 11.9)) == .morning && sun.light(at: at(lastDay, 12.1)) == .evening && sun.light(at: at(lastDay, 14)) == .night)
    }

    /// Am Polartag steht die Sonne von Mitternacht bis Mitternacht am Himmel.
    @Test func polartag() {
        let sun = sun(0, 24, on: lastDay)
        for hour in [0, 0.1, 6, 12, 23.9, 24, 24.2, 30] { #expect(sun.light(at: at(lastDay, hour)) == .day, "\(hour) Uhr") }
    }

    /// In der Polarnacht liegen Auf- und Untergang beide auf Mitternacht.
    @Test func polarnacht() {
        let midnight = at(lastDay, 0), sun = SunTimes(sunrises: [midnight, midnight], sunsets: [midnight, midnight], isDay: false)
        for hour in [0, 0.1, 12, 23.9] { #expect(sun.light(at: at(lastDay, hour)) == .night, "\(hour) Uhr") }
    }

    /// So antwortet Apple: Am ersten Tag ohne Untergang fehlen die Zeiten, die von gestern gibt es noch.
    @Test func ersterTagOhneZeiten() {
        let day = lastDay, last = (start: at(day.adding(-1), 0), sunrise: Date?.some(at(day.adding(-1), 1)), sunset: Date?.some(at(day.adding(-1), 23))), noon = at(day, 12)
        for (rise, set) in [(nil, nil), (at(day, 1), nil), (nil, at(day, 23))] as [(Date?, Date?)] {
            let days = [last, (start: at(day, 0), sunrise: rise, sunset: set)]
            #expect(SunTimes(days: days, isDay: true, now: noon).light(at: noon) == .day)
            #expect(SunTimes(days: days, isDay: false, now: noon).light(at: noon) == .night)
        }
        #expect(SunTimes(days: [], isDay: true, now: noon).light(at: noon) == .day)
    }

    /// An gewöhnlichen Tagen zählen die Zeiten, auch wenn morgen keine mehr hat.
    @Test func zeitenJeTag() {
        let day = lastDay
        let days: [(start: Date, sunrise: Date?, sunset: Date?)] = [(at(day, 0), at(day, 5), at(day, 21)), (at(day.adding(1), 0), nil, nil)]
        let sun = SunTimes(days: days, isDay: true, now: at(day, 12))
        #expect(sun.light(at: at(day, 5.5)) == .morning && sun.light(at: at(day, 12)) == .day && sun.light(at: at(day, 23)) == .night)
    }

    /// Ohne Zeiten sagt nur noch das Wetter, ob es hell ist.
    @Test func ohneZeiten() {
        for sunless in [[], [nil, nil]] as [[Date?]] {
            #expect(SunTimes(sunrises: sunless, sunsets: sunless, isDay: true).light(at: at(lastDay, 2)) == .day)
            #expect(SunTimes(sunrises: sunless, sunsets: sunless, isDay: false).light(at: at(lastDay, 12)) == .night)
        }
    }
}
