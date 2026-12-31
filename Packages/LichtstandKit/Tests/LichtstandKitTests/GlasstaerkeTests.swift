import Foundation
import Testing
@testable import LichtstandKit

/// Die Regler „Stärke des Glases“ und „Stärke der Neigung“ unter Appearance.
struct GlasstaerkeTests {
    private static let levels = GlassLevel.range.map { GlassLevel($0) }

    // MARK: Werte und Dateien

    @Test func grenzen() {
        #expect(GlassLevel(99) == .strongest && GlassLevel(-99) == .weakest && GlassLevel(.max) == .strongest && GlassLevel(.min) == .weakest)
        #expect(GlassLevel(nearest: 0.4) == .standard && GlassLevel(nearest: -0.49) == .standard && GlassLevel(nearest: 2.6).step == 3)
        #expect(GlassLevel(nearest: 1e300) == .strongest && GlassLevel(nearest: -1e300) == .weakest && GlassLevel(nearest: .nan) == .standard && GlassLevel(nearest: .infinity) == .standard)
        #expect(Self.levels.count == 11 && GlassLevel.standard.step == 0)
    }

    @Test func alteDatenBekommenDieVorgabe() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"usesGlass":false,"lightFollowsTilt":true}"#.utf8))
        #expect(old.glassLevel == .standard && old.tiltLevel == .standard && !old.usesGlass)
    }

    @Test func gespeichertUndGeladen() throws {
        for level in Self.levels {
            var settings = AppSettings()
            settings.glassLevel = level; settings.tiltLevel = GlassLevel(-level.step)
            let again = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
            #expect(again == settings && again.glassLevel == level && again.tiltLevel.step == -level.step)
        }
    }

    /// Zu große Werte werden begrenzt, Unlesbares wird zur Vorgabe. Die übrigen Einstellungen bleiben.
    @Test func fremdeWerte() throws {
        let far = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"glassLevel":4000,"tiltLevel":-1e30,"historyDays":90}"#.utf8))
        #expect(far.glassLevel == .strongest && far.tiltLevel == .weakest && far.historyDays == 90)
        let odd = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"glassLevel":"viel","tiltLevel":null,"historyDays":90}"#.utf8))
        #expect(odd.glassLevel == .standard && odd.tiltLevel == .standard && odd.historyDays == 90)
    }

    @Test func beschriftung() {
        #expect(GlassLevel(0).text == "Vorgabe" && GlassLevel(3).text == "+3" && GlassLevel(-2).text == "−2")
        #expect(GlassLevel(0).spoken == "Vorgabe" && GlassLevel(1).spoken == "1 Stufe stärker" && GlassLevel(-5).spoken == "5 Stufen schwächer")
    }

    // MARK: Glas

    /// Helligkeit des Scheins an einer Höhe in Punkt.
    private func sheen(_ shine: GlassShine, at height: Double) -> Double {
        let place = min(max(height / GlassShine.height, 0), 1)
        for (low, high) in zip(shine.sheen, shine.sheen.dropFirst()) where place <= high.location {
            return low.alpha + (high.alpha - low.alpha) * (place - low.location) / (high.location - low.location)
        }
        return 0
    }

    /// Die festen Zahlen stammen aus der Fassung vor den Reglern.
    @Test func vorgabeSiehtAusWieVorher() {
        let shine = GlassShine()
        #expect(shine.light == 1 && shine.width == 1 && shine.tint == 0.6)
        for (height, alpha) in [(0.0, 0.05), (4.4, 0.0375), (8.8, 0.025), (15.84, 0.01), (44, 0)] { #expect(abs(sheen(shine, at: height) - alpha) < 1e-12) }
        for alpha in [0.42, 0.18, 0.08, 0.06] { #expect(shine.edge(alpha) == alpha) }
        for strength in [0.3, 0.46, 0.5, 0.62] {
            let gleam = GlassGleam(strength: strength, place: 0)
            #expect(gleam.peak == strength && gleam.width == 1 && gleam.reach == 1 && gleam.center == 0.5)
        }
    }

    @Test func staerkerInBeideRichtungen() {
        for (low, high) in zip(Self.levels, Self.levels.dropFirst()) {
            let weak = GlassShine(low), strong = GlassShine(high)
            #expect(weak.light < strong.light && weak.sheen[0].alpha < strong.sheen[0].alpha && weak.width <= strong.width && weak.tint >= strong.tint)
        }
        #expect(GlassShine(.weakest).light < 0.5 && GlassShine(.strongest).light > 1.5)
    }

    /// Mehr Glas bringt nur dort mehr Schein, wo nirgends Text steht, und deckt nie weniger als in der Vorgabe.
    @Test func unterTextNieHellerAlsInDerVorgabe() {
        for level in Self.levels {
            let shine = GlassShine(level)
            for height in stride(from: GlassShine.textTop, through: GlassShine.height, by: 0.25) { #expect(sheen(shine, at: height) <= sheen(GlassShine(), at: height) + 1e-12) }
            #expect(shine.tint >= 0.6 && shine.tint < 1)
            for alpha in [0.42, 0.18, 0.08, 0.06] { #expect((0.06...0.95).contains(shine.edge(alpha))) }
        }
    }

    // MARK: Lesbarkeit

    /// Die Farben stehen in `Theme`, das es nur mit SwiftUI gibt. Gelesen wird deshalb die Datei.
    private func color(_ name: String) throws -> [Double] {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources/LichtstandUI/Theme.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        let start = try #require(text.range(of: "\(name) = hex(0x"), "\(name) fehlt in Theme.swift")
        let value = try #require(UInt32(text[start.upperBound...].prefix(6), radix: 16))
        return [16, 8, 0].map { Double((value >> $0) & 0xFF) / 255 }
    }
    private func over(_ ground: [Double], _ top: [Double], _ alpha: Double) -> [Double] { zip(ground, top).map { $0 * (1 - alpha) + $1 * alpha } }
    private func contrast(_ one: [Double], _ other: [Double]) -> Double {
        func light(_ color: [Double]) -> Double {
            let parts = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        }
        let first = light(one), second = light(other)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    /// Jede Schrift auf jeder Karte ab der Höhe, in der sie dort frühestens steht, in jeder Stufe. Karten sind deckend, die Kulisse ändert daran nichts.
    @Test func schriftAufKartenBleibtLesbar() throws {
        let white = [1.0, 1, 1]
        // Blasse Schrift steht auf Karten erst unter ihrem Rand von 16 Punkt.
        let cases: [(ground: String, text: String, from: Double)] = [
            ("card", "text", 6), ("card", "textSoft", 6), ("card", "accent", 6), ("card", "textFaint", 16),
            ("cardFlat", "text", 6), ("cardFlat", "textSoft", 6), ("cardFlat", "accent", 6), ("cardFlat", "textFaint", 6),
            ("nightCard", "text", 6), ("nightCard", "textSoft", 6), ("nightCard", "textFaint", 6),
        ]
        for (ground, text, from) in cases {
            let fill = try color(ground), ink = try color(text)
            for level in Self.levels {
                let shine = GlassShine(level)
                for height in stride(from: from, through: GlassShine.height, by: 0.5) {
                    let ratio = contrast(ink, over(fill, white, sheen(shine, at: height)))
                    #expect(ratio >= 4.5, "\(text) auf \(ground), Stufe \(level.step), \(height) Punkt: \(ratio)")
                }
            }
        }
    }

    /// Niedrige Blätter und das Menü hinter dem Plus: Darunter liegt höchstens so Helles wie die Kulissen, auf denen weiße Schrift 4,5 zu 1 hat.
    @Test func schriftAufBlaetternBleibtLesbar() throws {
        let page = try color("page"), brightest = [Double](repeating: 119.0 / 255, count: 3)
        #expect(contrast([1, 1, 1], brightest) >= 4.4)
        for level in Self.levels {
            let ground = over(brightest, page, GlassShine(level).tint)
            // `textFaint` und farbige Schrift lägen vor diesem hellsten Grund schon in der Vorgabe unter 4,5. Für sie gilt nur: nie schlechter als dort, siehe `unterTextNieHellerAlsInDerVorgabe`.
            for text in ["text", "textSoft"] { #expect(try contrast(color(text), ground) >= 4.5, "\(text), Stufe \(level.step)") }
        }
    }

    // MARK: Neigung

    /// Ganz unten ist es die Bewegung von früher: 9 % der Karte bei 10 Grad, sonst ändert sich nichts.
    @Test func untenWieFrueher() {
        for gravity in stride(from: -1.0, through: 1, by: 0.05) {
            let place = GlassTilt.target(gravityX: gravity, level: .weakest)
            #expect(abs(place - tanh(-2.5 * gravity)) < 1e-12)
            let gleam = GlassGleam(strength: 0.46, place: place, tilt: .weakest)
            #expect(gleam.peak == 0.46 && gleam.width == 1 && gleam.reach == 1)
        }
        #expect(GlassTilt(level: .weakest).threshold == 0.05 && GlassTilt(level: .weakest).calm == 0.01)
    }

    /// So weit wandert das Licht bei 10 Grad, als Anteil der Kartenbreite.
    @Test func zehnGradSindZuSehen() {
        func way(_ level: GlassLevel) -> Double { abs(GlassTilt.center(GlassTilt.target(gravityX: GlassTilt.tenDegrees, level: level)) - 0.5) }
        #expect((0.08...0.1).contains(way(.weakest)) && (0.19...0.21).contains(way(.standard)) && (0.28...0.31).contains(way(.strongest)))
        for (low, high) in zip(Self.levels, Self.levels.dropFirst()) { #expect(way(low) < way(high)) }
        let middle = GlassGleam(strength: 0.46, place: GlassTilt.target(gravityX: GlassTilt.tenDegrees))
        #expect(middle.peak > 0.6 && middle.width > 1.3 && middle.reach < 0.9)
    }

    /// Text steht nirgends näher als 2 Punkt am Rand, und kein Licht ist heller als Weiß.
    @Test func kanteBleibtNebenDemText() {
        for glass in Self.levels {
            for tilt in Self.levels {
                for place in stride(from: -1.0, through: 1, by: 0.1) {
                    let gleam = GlassGleam(strength: 0.62, place: place, shine: GlassShine(glass), tilt: tilt)
                    #expect((1...2).contains(gleam.width) && (0...0.95).contains(gleam.peak) && gleam.reach >= 0.4 && (0...1).contains(gleam.center))
                }
            }
        }
    }

    /// Mehr Stärke malt keine Kante öfter neu: dieselbe Hand, höchstens so viele Bewegungen wie ganz unten.
    @Test func mehrStaerkeZeichnetNichtOefter() {
        var walk: [Double] = [], at = 0.0, seed: UInt64 = 7
        for _ in 0..<3000 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            at = min(max(at + (Double(seed >> 40) / Double(1 << 24) - 0.5) * 0.04, -0.5), 0.5)
            walk.append(at)
        }
        let hands: [[Double]] = [(0..<1000).map { 0.012 * sin(Double($0)) }, (0..<1000).map { 0.12 * sin(Double($0) * 0.16) }, (0..<1000).map { 0.0004 * Double($0) }, walk]
        for hand in hands {
            let counts = Self.levels.map { level in
                var tilt = GlassTilt(level: level), count = 0
                for value in hand where tilt.take(gravityX: value) { count += 1 }
                return count
            }
            #expect(counts.allSatisfy { $0 <= counts[0] }, "\(counts)")
        }
    }

    /// Am Regler gezogen: Das Licht kommt ohne neue Neigung an seinen neuen Platz und danach zur Ruhe.
    @Test func neueStufeWirktSofort() {
        var tilt = GlassTilt(level: .weakest)
        for _ in 0..<60 { _ = tilt.take(gravityX: 0.087) }
        for step in -4...5 {
            tilt.level = GlassLevel(step)
            var count = 0
            for _ in 0..<60 where tilt.take(gravityX: 0.087) { count += 1 }
            #expect((1..<60).contains(count))
            #expect(abs(tilt.place - GlassTilt.target(gravityX: 0.087, level: GlassLevel(step))) <= tilt.calm)
        }
    }

    /// Ohne „Licht folgt der Neigung“ und mit „Bewegung reduzieren“ zählt der Regler nicht, auch beim Aufleuchten nicht.
    @Test func ohneNeigungZaehltDerReglerNicht() {
        for look in [GlassLook(followsTilt: false, tiltLevel: .strongest), GlassLook(tiltLevel: .strongest, reducesMotion: true)] {
            #expect(look.gleam(0.46, at: 0.9) == GlassGleam(strength: 0.46, place: 0.9, tilt: .weakest))
        }
        #expect(GlassLook(tiltLevel: .strongest).gleam(0.46, at: 0.9).peak > 0.8)
    }
}
