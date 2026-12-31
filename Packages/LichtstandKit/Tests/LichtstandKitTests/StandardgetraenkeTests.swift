import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

/// Eigene Getränke zum schnellen Eintragen: Vorgabe, Grenzen, Plätze im Menü hinter dem Plus, Speichern und wohin ihre Namen nie gehen.
@Suite struct StandardgetraenkeTests {
    private let bottle = StandardDrink(id: "eigene", name: "Trinkflasche", symbol: "waterbottle.fill", amount: 750, isQuick: true)

    /// Wer nichts ändert, sieht genau die bisherigen Getränke, und gespeichert ist nichts davon.
    @Test func vorgabe() throws {
        let drinks = StandardDrinks()
        #expect(drinks[.water].map(\.name) == ["Kleines Glas", "Glas", "Flasche"] && drinks[.water].map(\.amount) == [150, 250, 500])
        #expect(drinks[.caffeine].map(\.name) == ["Espresso", "Filterkaffee", "Schwarztee", "Energydrink"] && drinks[.caffeine].map(\.amount) == [60, 90, 50, 80])
        #expect(drinks[.water].filter(\.isQuick).map(\.name) == ["Glas", "Flasche"] && drinks[.caffeine].filter(\.isQuick).map(\.name) == ["Filterkaffee"])
        #expect(try String(decoding: JSONEncoder().encode(drinks), as: UTF8.self) == "{}")
        // Eine Vorgabe, die selbst gegen die Regeln verstieße, gälte beim Sichern als eigene Liste.
        for drink in [Drink.water, .caffeine] {
            var same = StandardDrinks()
            same[drink] = drink.standard
            #expect(same == drinks)
        }
    }

    /// Von Hand wieder wie die Vorgabe heißt: wieder die Vorgabe.
    @Test func zurueckZurVorgabe() {
        var drinks = StandardDrinks()
        drinks[.water] = [bottle]
        drinks[.caffeine] = []
        #expect(drinks[.water] == [bottle] && drinks[.caffeine].isEmpty && drinks != StandardDrinks())
        drinks[.water] = Drink.water.standard.map { StandardDrink(name: $0.name, symbol: $0.symbol, amount: $0.amount, isQuick: $0.isQuick) }
        #expect(drinks[.water] == Drink.water.standard && drinks[.caffeine].isEmpty)
        drinks[.caffeine] = Drink.caffeine.standard
        #expect(drinks == StandardDrinks())
        #expect(!Drink.water.standard.matches(Drink.water.standard.reversed()) && !Drink.water.standard.matches([]))
    }

    /// Im Menü hinter dem Plus sind zwei Plätze für Wasser und einer für Koffein. Ein neues nimmt dem letzten den Platz.
    @Test func plaetzeImPlusMenue() {
        var water = Drink.water.standard
        #expect(water.displaced(by: "eigene", .water)?.name == "Flasche" && water.displaced(by: "glas", .water) == nil)
        water.put(bottle, .water)
        #expect(water.map(\.name) == ["Kleines Glas", "Glas", "Flasche", "Trinkflasche"] && water.filter(\.isQuick).map(\.name) == ["Glas", "Trinkflasche"])
        // Ein eigenes, das schon dort steht, verdrängt beim Ändern niemanden.
        var larger = bottle
        larger.amount = 800
        water.put(larger, .water)
        #expect(water.count == 4 && water.last?.amount == 800 && water.filter(\.isQuick).map(\.name) == ["Glas", "Trinkflasche"])
        water.removeAll { $0.id == "glas" }
        #expect(water.displaced(by: "neu", .water) == nil)

        var caffeine = Drink.caffeine.standard
        #expect(caffeine.displaced(by: "matcha", .caffeine)?.name == "Filterkaffee")
        caffeine.put(StandardDrink(id: "matcha", name: "Matcha", symbol: "leaf.fill", amount: 70), .caffeine)
        #expect(caffeine.filter(\.isQuick).map(\.name) == ["Filterkaffee"])
    }

    /// Mehr als sechs je Art gibt es nicht, auf keinem Weg.
    @Test func hoechstensSechs() {
        var water = Drink.water.standard
        for index in 0..<9 { water.put(StandardDrink(name: "Becher \(index)", symbol: "mug.fill", amount: 400), .water) }
        #expect(water.count == 6)
        var drinks = StandardDrinks()
        drinks[.water] = (0..<9).map { StandardDrink(name: "Becher \($0)", symbol: "mug.fill", amount: 400, isQuick: true) }
        #expect(drinks[.water].count == 6 && drinks[.water].filter(\.isQuick).map(\.name) == ["Becher 0", "Becher 1"])
    }

    /// Mengen bleiben in ihren Grenzen, ein fremdes Symbol wird durch eins aus der Auswahl ersetzt, und keine Kennung kommt doppelt vor.
    @Test func nurGueltiges() {
        var drinks = StandardDrinks()
        drinks[.water] = [StandardDrink(id: "a", name: "Zu viel", symbol: "drop", amount: 9000), StandardDrink(id: "a", name: "Zu wenig", symbol: "star", amount: 1), StandardDrink(name: " \n ", symbol: "drop", amount: 200),
                          StandardDrink(name: "Keine Zahl", symbol: "drop", amount: .nan), StandardDrink(name: "Krumm", symbol: "drop", amount: 333.4)]
        #expect(drinks[.water].map(\.name) == ["Zu viel", "Zu wenig", "Krumm"] && drinks[.water].map(\.amount) == [3000, 10, 333])
        #expect(Set(drinks[.water].map(\.id)).count == 3 && drinks[.water].allSatisfy { Drink.water.symbols.contains($0.symbol) })
        drinks[.caffeine] = [StandardDrink(name: "Stark", symbol: "bolt.fill", amount: 900), StandardDrink(name: "Schwach", symbol: "leaf.fill", amount: 2)]
        #expect(drinks[.caffeine].map(\.amount) == [600, 5])
        for drink in [Drink.water, .caffeine] { #expect(drink.symbols.count == 6 && drink.standard.allSatisfy { drink.symbols.contains($0.symbol) && drink.amounts.contains($0.amount) }) }
    }

    @Test func namen() {
        #expect(StandardDrink.cleanName("  Meine\nTasse \t groß ") == "Meine Tasse groß")
        #expect(StandardDrink.cleanName("") == nil && StandardDrink.cleanName(" \n") == nil && StandardDrink.cleanName("\u{200D}\u{202E}") == nil)
        #expect(StandardDrink.cleanName("Glas\u{202E}\u{0007}") == "Glas" && StandardDrink.cleanName("Tee 👩‍🍳") == "Tee 👩‍🍳")
        #expect(StandardDrink.cleanName(String(repeating: "a", count: 90))?.count == StandardDrink.longestName)
    }

    /// Auch wieder gelesen gilt alles: Reihenfolge, Symbol, Menge und Platz. Eine leere Liste bleibt leer.
    @Test func gespeichertUndExportiert() throws {
        var data = UserData()
        data.change(\.standardDrinks) { $0[.water] = [bottle, Drink.water.standard[0]]; $0[.caffeine] = [] }
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("lichtstand-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        func store() -> FileStore { FileStore(folder: home.appendingPathComponent("eigene-daten", isDirectory: true), confidentialFolder: home.appendingPathComponent("vertraulich", isDirectory: true)) }
        var files = store()
        try files.save(data)
        var again = store()
        let read = try again.load()
        #expect(read.standardDrinks == data.own.standardDrinks && read.standardDrinks[.water].first == bottle && read.standardDrinks[.caffeine].isEmpty)
        #expect(try String(decoding: UserExport(data).json(), as: UTF8.self).contains("Trinkflasche"))
        try again.erase()
        var empty = store()
        #expect(try empty.load().standardDrinks == StandardDrinks())
    }

    /// Fehlt etwas oder ist ein Eintrag kaputt, bleiben die übrigen. Was wegfiel, zählt als Verlust, dann hebt die App die alte Datei auf.
    @Test func unvollstaendigesBleibtLesbar() throws {
        let file = try #require(UserCollections.files.first { $0.key == "standardDrinks" })
        var own = UserCollections()
        #expect(try file.decode(Data(#"{"water":[{"name":"Becher","amount":400,"spaeter":1}]}"#.utf8), &own))
        #expect(own.standardDrinks[.water].map(\.name) == ["Becher"] && !own.standardDrinks[.water][0].isQuick && own.standardDrinks[.caffeine] == Drink.caffeine.standard)
        #expect(try !file.decode(Data(#"{"water":[{"name":"Becher","amount":400},{"name":"Ohne Menge"},{"name":" ","amount":3}]}"#.utf8), &own))
        #expect(own.standardDrinks[.water].map(\.name) == ["Becher"])
        #expect(try file.decode(Data("{}".utf8), &own)); #expect(own.standardDrinks == StandardDrinks())
    }

    /// Die Namen sind freier Text. Verbundene KI, Aktionen, Export für die KI und Karten sind mit und ohne eigene Getränke Zeichen für Zeichen gleich.
    @Test func namenGehenNichtHinaus() throws {
        let plain = World.shared
        var with = plain
        with.own.standardDrinks[.water] = [StandardDrink(name: "Zwirbelwasser", symbol: "drop", amount: 777, isQuick: true)]
        with.own.standardDrinks[.caffeine] = [StandardDrink(name: "Zwirbelkaffee", symbol: "mug.fill", amount: 177, isQuick: true)]
        with.compute()
        func outputs(_ world: World) throws -> [String] {
            var found = ShareArea.allCases.map { AreaExport.data($0, in: world.read).string }
            for spec in ActionCatalog.all where spec.kind == .read && spec.id != "get_changes" {
                for channel in ActionSpec.Channel.allCases where spec.channels.contains(channel) { found.append(world.get(spec.id, question(spec, days: 31), channel: channel).string) }
            }
            let brief = try #require(CardBrief(world.read)), cards = try #require(ServerCall.cards(brief).content)
            return found + [cards.string]
        }
        let before = try outputs(plain), after = try outputs(with)
        #expect(before == after && before.count > 10 && !after.contains { $0.contains("Zwirbel") })
    }
}
