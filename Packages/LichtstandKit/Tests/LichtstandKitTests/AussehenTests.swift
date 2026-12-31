import Foundation
import Testing
@testable import LichtstandKit

struct AussehenTests {
    /// Wer von einer älteren Fassung kommt, sieht alles wie vorher.
    @Test func alteEinstellungenBehaltenDasAussehen() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"onboardingDone":true,"weatherEnabled":true}"#.utf8))
        #expect(old.scenery == .weather && old.usesGlass && old.lightFollowsTilt && old.weatherEnabled)
    }

    @Test func auswahlBleibtGespeichert() throws {
        var settings = AppSettings()
        settings.scenery = .dunes; settings.usesGlass = false; settings.lightFollowsTilt = false
        let again = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(again == settings && again.scenery == .dunes && !again.usesGlass && !again.lightFollowsTilt)
    }

    /// Eine Kulisse aus einer neueren Fassung darf die übrigen Einstellungen nicht unlesbar machen.
    @Test func unbekannteKulisse() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"scenery":"mond","usesGlass":false,"historyDays":90}"#.utf8))
        #expect(settings.scenery == .weather && !settings.usesGlass && settings.historyDays == 90)
    }

    /// Alle 16 Fälle: Glas nur mit eigener Wahl und ohne „Transparenz reduzieren“, Bewegung nur auf Glas und ohne „Bewegung reduzieren“.
    @Test func glasUndNeigung() {
        for bits in 0..<16 {
            let glass = bits & 1 != 0, tilt = bits & 2 != 0, transparency = bits & 4 != 0, motion = bits & 8 != 0
            let look = GlassLook(usesGlass: glass, followsTilt: tilt, reducesTransparency: transparency, reducesMotion: motion)
            #expect(look.isOn == (glass && !transparency))
            #expect(look.movesLight == (glass && tilt && !transparency && !motion))
            #expect((look.tiltBlock == nil) == (glass && !transparency && !motion))
        }
    }

    /// Genannt wird der Grund, der zuerst weg muss: „Transparenz reduzieren“ sperrt auch die Wahl der Glasoptik.
    @Test func grundDerSperre() {
        #expect(GlassLook(usesGlass: false, reducesTransparency: true, reducesMotion: true).tiltBlock == .transparency)
        #expect(GlassLook(usesGlass: false, reducesMotion: true).tiltBlock == .withoutGlass)
        #expect(GlassLook(reducesMotion: true).tiltBlock == .motion)
        #expect(GlassLook(followsTilt: false).tiltBlock == nil)
    }
}
