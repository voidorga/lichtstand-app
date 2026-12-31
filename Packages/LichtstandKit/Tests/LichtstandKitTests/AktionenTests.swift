import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

@Suite struct AktionenTests {
    private let world = planWorld()

    private func plan(_ id: String, _ arguments: JSONValue, in context: EditContext? = nil) -> Result<ActionOutcome, ActionFailure> {
        ActionEngine.plan(id, arguments, channel: .assistant, in: context ?? world.edit())
    }

    /// Ein gültiger Aufruf je ändernder Aktion.
    private var valid: [String: JSONValue] {
        let running = world.own.plans[0], unit = running.weeks[2][0]
        return [
            "log_drink": ["kind": "water", "amount": 300],
            "log_meal": ["items": [["name": "Testbrei", "grams": 250, "kcal": 120, "protein": 5, "carbs": 18, "fat": 3]], "slot": "breakfast"],
            "set_journal_entry": ["tag_id": "mood", "date": .string(lastDay.description), "value": 4],
            "log_workout": ["kind": "running", "date": .string(lastDay.description), "time": "07:00", "minutes": 40, "effort": 6],
            "save_routine": ["name": "Beine", "blocks": [["exercise_id": "barbell-back-squat", "sets": 3, "reps": 5, "weight_kg": 60, "rest_seconds": 120]]],
            "create_plan": ["name": "Neu", "start": .string(lastDay.monday.description), "weeks": [["repeat": [2, 3], "units": [["weekday": 1, "title": "Lauf", "kind": "running", "minutes": 30]]]]],
            "change_plan": ["plan_id": .string(running.id.uuidString), "edits": [["type": "move", "unit_id": .string(unit.id.uuidString), "revision": .string(unit.revision(week: 3)), "week": 3, "weekday": 5]]],
            "set_plan_status": ["plan_id": .string(running.id.uuidString), "status": "paused"],
            "remember": ["entries": ["Ich laufe gern."]],
            "forget": ["id": "m1"],
            "save_check_in": ["title": "Abend", "task": "Wie war mein Tag?", "rhythm": ["type": "daily"], "time": "21:00"],
            "delete_check_in": ["check_in_id": "3c4d5e6f"],
        ]
    }

    // MARK: Katalog

    @Test func katalogIstVollstaendigUndEindeutig() {
        let ids = ActionCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count && ids.count == 31)
        #expect(ActionCatalog.all.allSatisfy { !$0.title.isEmpty && !$0.summary.isEmpty && !$0.channels.isEmpty })
        #expect(ActionCatalog.find("get_changes")?.channels == [.mcp])
        #expect(ActionCatalog.all.filter { $0.confirmation == .always }.map(\.id) == ["log_meal", "create_plan", "change_plan", "set_plan_status"])
    }

    @Test func jedeAktionPrueftFelderUndTypen() throws {
        var world = world
        try world.own.memories.add("Ich esse vegetarisch.", at: world.now, isOwn: true)
        let stand = world
        for spec in ActionCatalog.all where !["undo_change", "get_changes"].contains(spec.id) {
            let good = valid[spec.id] ?? (spec.kind == .read ? question(spec, days: 7) : [:])
            // Ein Diagramm braucht Tage mit Werten.
            let read = spec.id == "show_chart" ? World.shared.read : stand.read
            func run(_ arguments: JSONValue) -> ActionFailure? {
                spec.kind == .read ? ActionReader.run(spec.id, arguments, channel: .assistant, in: read).failure : plan(spec.id, arguments, in: stand.edit()).failure
            }
            #expect(run(good) == nil, "\(spec.id): \(String(describing: run(good)))")
            guard case .invalid(let extra) = run(good.with("fremd", 1)) else { Issue.record("\(spec.id) nimmt ein unbekanntes Feld"); continue }
            #expect(extra.model.contains("fremd"))
            for field in spec.schema.fields {
                guard case .invalid(let reason) = run(good.with(field.name, ["falsch": true])) else { Issue.record("\(spec.id).\(field.name) nimmt einen falschen Typ"); continue }
                #expect(reason.model.contains(field.name), "\(spec.id): \(reason.model)")
                if field.isRequired { #expect(run(good.with(field.name, nil)) != nil, "\(spec.id).\(field.name) darf fehlen") }
            }
            #expect(run(.string("Text")) != nil)
        }
        #expect(plan("gibt_es_nicht", [:]).failure == .unknown && plan("get_sleep", period(3)).failure == .unknown)
        #expect(ActionReader.run("get_changes", [:], channel: .assistant, in: world.read).failure == .unknown)
        #expect(ActionReader.run("log_drink", ["kind": "water", "amount": 300], channel: .mcp, in: world.read).failure == .unknown)
    }

    @Test func zeitraumHatGrenzen() {
        func run(_ from: DayKey, _ to: DayKey) -> ActionFailure? {
            ActionReader.run("get_sleep", ["from": .string(from.description), "to": .string(to.description)], channel: .mcp, in: world.read).failure
        }
        #expect(run(lastDay.adding(-91), lastDay) == nil && run(lastDay.adding(-92), lastDay) != nil)
        #expect(run(lastDay, lastDay.adding(-1)) != nil && run(lastDay.adding(1), lastDay.adding(2)) != nil)
        #expect(run(lastDay.monday, lastDay.monday.adding(6)) == nil)
        for text in ["2026-02-30", "2026-6-1", "17.06.2026", "heute", "2026-13-01", "２026-06-01"] {
            #expect(ActionReader.run("get_sleep", ["from": .string(text), "to": .string(lastDay.description)], channel: .mcp, in: world.read).isInvalid, "\(text)")
        }
    }

    @Test func nichtFreigegebenerBereichBleibtZu() {
        var context = world.read
        context.shared = [.sleep]
        #expect(ActionReader.run("get_load", period(3), channel: .mcp, in: context).failure == .notShared)
        guard case .success(let overview) = ActionReader.run("get_overview", [:], channel: .mcp, in: context) else { Issue.record("Übersicht fehlt"); return }
        #expect(overview["areas"]?.fields?.keys.sorted() == ["sleep"])
    }

    // MARK: Grenzen beim Eintragen

    @Test func getraenkeHabenGrenzen() {
        func drink(_ kind: String, _ amount: Double) -> Result<ActionOutcome, ActionFailure> { plan("log_drink", ["kind": .string(kind), "amount": .number(amount)]) }
        for (kind, good, bad) in [("water", [10.0, 3000], [9.0, 3001, -5]), ("caffeine", [1, 600], [0, 601])] {
            for amount in good { #expect(drink(kind, amount).failure == nil, "\(kind) \(amount)") }
            for amount in bad { #expect(drink(kind, amount).isInvalid, "\(kind) \(amount)") }
        }
        guard case .success(let outcome) = drink("water", 300), case .drink(let value, true)? = outcome.edits.first else { Issue.record("kein Getränk"); return }
        #expect(outcome.summary == "300 ml Wasser eingetragen" && !outcome.needsConfirmation && value.date == world.now)
    }

    /// Der Server prüft gegen `variants` und `value`, die App rechnet selbst. Beide müssen an jeder Grenze gleich entscheiden.
    @Test func vertragNenntDieselbenGrenzenWieDieAusfuehrung() throws {
        let drink = try #require(ActionCatalog.find("log_drink")), variants = ActionLimits.variants(drink)
        #expect(variants.count == 2)
        for kind in ["water", "caffeine"] {
            for amount in [0.0, 0.5, 1, 5, 9.9, 10, 600, 600.5, 601, 3000, 3000.5, 5000] {
                let call: JSONValue = ["kind": .string(kind), "amount": .number(amount), "date": .string(lastDay.description)]
                #expect(variants.contains { (try? $0.check(call)) != nil } == (plan("log_drink", call).failure == nil), "\(kind) \(amount)")
            }
        }
        for tag in DefaultTags.all {
            for value in [-1.0, 0, 0.5, 1, 2, 5, 5.5, 6, 10_000, 10_001] {
                let call: JSONValue = ["tag_id": .string(tag.id), "date": .string(lastDay.description), "value": .number(value)]
                #expect(((try? ActionLimits.value(tag.input).check(.number(value))) != nil) == (plan("set_journal_entry", call).failure == nil), "\(tag.id) \(value)")
            }
        }
        // Das flache Schema für das Modell lässt nichts weg, was eine Variante erlaubt.
        for amount in [1.0, 3000] { try drink.schema.check(["kind": "water", "amount": .number(amount)]) }
    }

    /// Dieselbe Tabelle gilt für den Server (07, Abschnitt 9).
    @Test func versteckteZeichenKommenNichtDurch() {
        let good = ["Lauf", "Müsli 1️⃣", "❤️‍🔥 Beine", "👨‍👩‍👧‍👦", "#️⃣ Plan", "🏋🏽‍♀️", "©️ Test", "क्‍ष", "e\u{301}", "日本", "5 € für „Käse“"]
        let bad = ["", " ", "\u{200D}", "\u{3164}", "\u{2800}", "\u{2800}\u{200D} ", "\u{301}", "a\u{FE0F}", "1\u{FE0F}", "a\u{FE00}", "a\u{E0101}", "❤\u{FE0F}\u{FE0F}",
                   "❤\u{FE0E}", "a\u{202E}b", "a\u{200B}b", "a\u{AD}b", "a\nb", "a\tb", "a\u{2028}b", "a\u{E0041}", "\u{180B}a", "a\u{85}b"]
        for text in good { #expect((try? ActionSchema.text(max: 60).check(.string(text))) != nil, "\(text)"); #expect(Format.outgoing(text) == text, "\(text)") }
        for text in bad {
            #expect((try? ActionSchema.text(max: 60).check(.string(text))) == nil, "\(text.unicodeScalars.map { String($0.value, radix: 16) })")
            if let out = Format.outgoing(text) { #expect((try? ActionSchema.text(max: 80).check(.string(out))) != nil) }
        }
        #expect(Format.outgoing("Brei\u{E0101}\u{E0102}") == "Brei" && Format.outgoing("\u{3164}") == nil)
    }

    @Test func tageUndZeitenHabenGrenzen() {
        func drink(_ day: DayKey, _ time: String? = nil) -> Result<ActionOutcome, ActionFailure> {
            plan("log_drink", JSONValue.object(["kind": "water", "amount": 200, "date": .string(day.description)]).with("time", time.map(JSONValue.string)))
        }
        #expect(drink(lastDay.adding(-30)).failure == nil && drink(lastDay.adding(-31)).isInvalid && drink(lastDay.adding(1)).isInvalid)
        #expect(drink(lastDay, "19:00").failure == nil && drink(lastDay, "19:01").isInvalid && drink(lastDay, "24:00").isInvalid && drink(lastDay, "7:00").isInvalid)
        guard case .success(let outcome) = drink(lastDay.adding(-1)), case .drink(let value, _)? = outcome.edits.first else { Issue.record("kein Getränk"); return }
        #expect(value.date == at(lastDay.adding(-1), 12) && outcome.summary == "200 ml Wasser am \(lastDay.adding(-1).day).\(lastDay.adding(-1).month). eingetragen")
    }

    @Test func mahlzeitenHabenGrenzenUndBrauchenBestaetigung() {
        let item = valid["log_meal"]!["items"]!.items![0]
        func meal(_ items: [JSONValue]) -> Result<ActionOutcome, ActionFailure> { plan("log_meal", ["items": .array(items), "slot": "lunch"]) }
        #expect(meal([]).isInvalid && meal(Array(repeating: item, count: 21)).isInvalid && meal(Array(repeating: item, count: 20)).failure == nil)
        for grams in [0.0, 3001] { #expect(meal([item.with("grams", .number(grams))]).isInvalid) }
        for grams in [1.0, 3000] { #expect(meal([item.with("grams", .number(grams))]).failure == nil) }
        #expect(meal([item.with("kcal", 5), item.with("fat", 90)]).isInvalid)
        #expect(meal([item.with("name", .string("Zeile\nzwei"))]).isInvalid && meal([item.with("name", .string("verdreht\u{202E}"))]).isInvalid)
        #expect(meal([item.with("name", .string(String(repeating: "a", count: 61)))]).isInvalid)
        guard case .success(let outcome) = meal([item, item.with("name", "Zweites")]) else { Issue.record("keine Mahlzeit"); return }
        #expect(outcome.needsConfirmation && outcome.edits.count == 2)
    }

    @Test func journalPrueftJeArt() {
        func set(_ tag: String, _ value: JSONValue) -> Result<ActionOutcome, ActionFailure> { plan("set_journal_entry", ["tag_id": .string(tag), "date": .string(lastDay.description), "value": value]) }
        for value in [1.0, 5] { #expect(set("mood", .number(value)).failure == nil) }
        for value in [0.0, 6, 2.5] { #expect(set("mood", .number(value)).isInvalid) }
        #expect(set("sauna", 1).failure == nil && set("sauna", 0).failure == nil && set("sauna", 2).isInvalid)
        #expect(set("alcohol", 0).failure == nil && set("alcohol", -1).isInvalid)
        #expect(set("illness", 1).failure == nil, "Eintragen darf der Assistent Beschwerden")
        // „Stimmung: 4 von 5 eingetragen“ klänge, als wären vier von fünf Einträgen erledigt.
        #expect((try? set("mood", 4).get())?.summary == "Stimmung 4 von 5 eingetragen")
        #expect((try? set("sauna", 0).get())?.summary.hasSuffix(" mit „Nein“ eingetragen") == true)
        let before = lastDay.adding(-1), earlier = plan("set_journal_entry", ["tag_id": "mood", "date": .string(before.description), "value": 2])
        #expect((try? earlier.get())?.summary == "Stimmung 2 von 5 am \(before.day).\(before.month). eingetragen")
        guard case .notFound = set("custom-dddddddd-0000-4000-8000-000000000000", 1).failure, set("gibt-es-nicht", 1).isInvalid, case .notFound = set("mood", .null).failure else { Issue.record("falscher Fehler"); return }
    }

    @Test func trainingHatGrenzen() {
        let good = valid["log_workout"]!
        for (key, value) in [("minutes", 0), ("minutes", 601), ("effort", 0), ("effort", 11)] as [(String, JSONValue)] { #expect(plan("log_workout", good.with(key, value)).isInvalid, "\(key) \(value)") }
        #expect(plan("log_workout", good.with("minutes", 600)).failure == nil && plan("log_workout", good.with("time", "18:30")).isInvalid)
        #expect(plan("log_workout", good.with("kind", "quidditch")).isInvalid)
    }

    @Test func routinenBrauchenBekannteUebungen() throws {
        let good = valid["save_routine"]!, block = good["blocks"]!.items![0]
        func save(_ block: JSONValue) -> Result<ActionOutcome, ActionFailure> { plan("save_routine", good.with("blocks", [block])) }
        #expect(save(block.with("exercise_id", "erfunden")).isInvalid && save(block.with("sets", 11)).isInvalid && save(block.with("reps", nil)).isInvalid)
        #expect(save(block.with("exercise_id", "plank")).isInvalid)
        #expect(save(block.with("exercise_id", "plank").with("reps", nil).with("seconds", 40)).failure == nil)
        #expect(try !plan("save_routine", good).get().needsConfirmation)

        // Vorhandene Routine: Aufwärmsätze, Notiz und Supersatz bleiben.
        let old = StarterRoutines.all[1]
        let blocks = try #require(world.get("get_plans")["routines"]?.items?[1]["blocks"]?.items)
        let sent = blocks.map { $0.with("name", nil).with("warmup_sets", nil) }
        let id: JSONValue = .string(old.id.uuidString)
        #expect(plan("save_routine", ["id": id, "name": .string(old.name), "blocks": .array(sent)]).isInvalid, "unverändert ist keine Änderung")
        let outcome = try plan("save_routine", ["id": id, "name": "Neu", "blocks": .array([sent[0].with("weight_kg", 80)] + sent.dropFirst())]).get()
        guard case .routine(_, let after?)? = outcome.edits.first else { Issue.record("keine Routine"); return }
        #expect(outcome.needsConfirmation && after.note == old.note && after.blocks[0].warmupCount == old.blocks[0].warmupCount)
        #expect(after.blocks[0].workSets.allSatisfy { $0.weightKg == 80 } && Array(after.blocks.dropFirst()) == Array(old.blocks.dropFirst()))
    }

    /// Abkühlen und eigene Pausen kennt der Aufruf nicht: Abkühlen bleibt am Ende, eine neue Pause gilt für jeden Satz.
    @Test func routineBehaeltAbkuehlen() throws {
        var other = world
        let place = try #require(other.own.routines.indices.first), id: JSONValue = .string(other.own.routines[place].id.uuidString)
        other.own.routines[place].blocks = [ExerciseBlock(exerciseID: "barbell-back-squat", sets: [
            StrengthSet(kind: .warmup, weightKg: 20, reps: 10), StrengthSet(weightKg: 60, reps: 5, restSeconds: 45), StrengthSet(weightKg: 60, reps: 5), StrengthSet(kind: .cooldown, weightKg: 20, reps: 15),
        ], restSeconds: 120)]
        let old = other.own.routines[place].blocks[0]
        func saved(weight: Double, rest: Double) throws -> ExerciseBlock {
            let sent: JSONValue = ["exercise_id": "barbell-back-squat", "sets": 2, "reps": 5, "weight_kg": .number(weight), "rest_seconds": .number(rest)]
            let outcome = try plan("save_routine", ["id": id, "name": "Neu", "blocks": .array([sent])], in: other.edit()).get()
            guard case .routine(_, let after?)? = outcome.edits.first else { throw NoRoutine() }
            return after.blocks[0]
        }
        let heavier = try saved(weight: 80, rest: 120)
        #expect(heavier.sets.map(\.kind) == [.warmup, .work, .work, .cooldown] && heavier.workSets.allSatisfy { $0.weightKg == 80 } && heavier.sets.map(\.restSeconds) == [nil, 45, nil, nil])
        #expect(try saved(weight: 60, rest: 120) == old, "Nur der Name ist neu")
        let calmer = try saved(weight: 60, rest: 180)
        #expect(calmer.restSeconds == 180 && calmer.sets.allSatisfy { $0.restSeconds == nil } && calmer.sets.map(\.id) == old.sets.map(\.id))
    }
    private struct NoRoutine: Error {}

    // MARK: Pläne

    @Test func planAnlegen() throws {
        let good = valid["create_plan"]!, monday = lastDay.monday
        let outcome = try plan("create_plan", good).get()
        guard case .plan(nil, let made?)? = outcome.edits.first else { Issue.record("kein Plan"); return }
        #expect(outcome.needsConfirmation && outcome.edits.count == 1 && made.status == .draft && made.weeks.map(\.count) == [1, 1, 1])
        #expect(Set(made.trainingUnits.map(\.id)).count == 3)
        #expect(plan("create_plan", good.with("start", .string(monday.adding(1).description))).isInvalid && plan("create_plan", good.with("start", .string(monday.adding(-7).description))).isInvalid)

        let unit = good["weeks"]!.items![0]["units"]!.items![0]
        func weeks(_ list: [JSONValue]) -> Result<ActionOutcome, ActionFailure> { plan("create_plan", good.with("weeks", .array(list))) }
        let one: JSONValue = ["units": [unit]]
        #expect(weeks(Array(repeating: one, count: 16)).failure == nil && weeks(Array(repeating: one, count: 17)).isInvalid)
        #expect(weeks([["repeat": .array((2...16).map { .number(Double($0)) }), "units": [unit]]]).failure == nil)
        #expect(weeks([["repeat": .array((2...16).map { .number(Double($0)) }), "units": [unit]], one]).isInvalid, "17 Wochen")
        #expect(weeks([["repeat": [17], "units": [unit]]]).isInvalid && weeks([["repeat": [3], "units": [unit]]]).isInvalid, "Lücke")
        #expect(weeks([["repeat": [2, 2], "units": [unit]]]).isInvalid)
        #expect(weeks([["units": .array(Array(repeating: unit, count: 15))]]).isInvalid && weeks([["units": []]]).isInvalid)
        #expect(weeks(Array(repeating: ["units": .array(Array(repeating: unit, count: 14))], count: 3)).isInvalid, "42 verschiedene")
        #expect(plan("create_plan", good.with("name", "")).isInvalid && plan("create_plan", good.with("name", .string(String(repeating: "x", count: 61)))).isInvalid)
        #expect(weeks([["units": [unit.with("routine_id", "00000000")]]]).failure != nil)
    }

    @Test func groessterPlanBleibtUnter6000Zeichen() throws {
        // 40 verschiedene Einheiten über 16 Wochen, jede mit Routine.
        let routine = Routine(name: "Lang")
        var world = world
        world.own.routines.append(routine)
        let unit: JSONValue = ["weekday": 7, "title": .string(String(repeating: "x", count: 45)), "kind": "swimming", "minutes": 600, "routine_id": .string(String(routine.id.uuidString.prefix(8)))]
        let weeks: [JSONValue] = [14, 14, 12].enumerated().map { index, count in
            let more = stride(from: index + 4, through: 16, by: 3).map { JSONValue.number(Double($0)) }
            return ["repeat": .array(more), "units": .array(Array(repeating: unit, count: count))]
        }
        let arguments: JSONValue = ["name": .string(String(repeating: "n", count: 60)), "goal": .string(String(repeating: "g", count: 200)), "active": true,
                                    "start": .string(lastDay.monday.description), "weeks": .array(weeks)]
        let made = try plan("create_plan", arguments, in: world.edit()).get()
        #expect(arguments.encoded().count < 6000 && made.edits.count == 2)
        // Was darüber liegt, lehnt die Prüfung ab, statt eine abgeschnittene Antwort des Modells zu riskieren.
        let long = arguments.with("weeks", .array(weeks.map { week in week.with("units", .array(week["units"]!.items!.map { $0.with("title", .string(String(repeating: "x", count: 60))) })) }))
        #expect(long.encoded().count > 6000 && plan("create_plan", long, in: world.edit()).isInvalid)
    }

    private func change(_ edits: [JSONValue], completed: Set<UUID> = [], skipping: Set<Int> = [], in world: World? = nil) -> Result<ActionOutcome, ActionFailure> {
        let world = world ?? self.world
        return ActionEngine.plan("change_plan", ["plan_id": .string(world.own.plans[0].id.uuidString), "edits": .array(edits)], channel: .assistant, skipping: skipping,
                                 in: world.edit(completed: completed))
    }
    private func target(_ week: Int, _ index: Int) -> [String: JSONValue] {
        let unit = world.own.plans[0].weeks[week - 1][index]
        return ["unit_id": .string(String(unit.id.uuidString.prefix(8)).lowercased()), "revision": .string(unit.revision(week: week))]
    }
    private func edit(_ type: String, _ target: [String: JSONValue] = [:], _ fields: [String: JSONValue] = [:]) -> JSONValue {
        .object(["type": .string(type)].merging(target) { $1 }.merging(fields) { $1 })
    }

    @Test func planAendern() throws {
        let edits = [edit("move", target(3, 0), ["week": 4, "weekday": 6]), edit("update", target(2, 1), ["title": "Tempolauf", "minutes": 45]), edit("remove", target(4, 1)),
                     edit("rename", [:], ["name": "Anders"]), edit("add_week"), edit("add", [:], ["week": 5, "weekday": 2, "title": "Yoga", "kind": "yoga", "minutes": 20]), edit("remove_week", [:], ["week": 3])]
        let outcome = try change(edits).get()
        guard case .plan(let before?, let after?)? = outcome.edits.first else { Issue.record("kein Plan"); return }
        #expect(outcome.needsConfirmation && before == world.own.plans[0] && after.name == "Anders" && after.weeks.map(\.count) == [2, 2, 2, 1])
        #expect(after.weeks[1][1].title == "Tempolauf" && after.weeks[1][1].targetMinutes == 45 && after.weeks[1][1].id == before.weeks[1][1].id)
        #expect(after.weeks[2].contains { $0.id == before.weeks[2][0].id && $0.weekday == 6 } && after.weeks[3][0].title == "Yoga")
    }

    @Test func erledigtesUndVergangenesBleibt() {
        #expect(change([edit("move", target(1, 0), ["week": 3, "weekday": 1])]).isInvalid, "abgehakt")
        let matched = world.own.plans[0].weeks[1][0].id
        #expect(change([edit("remove", target(2, 0))], completed: [matched]).isInvalid, "durch ein Training belegt")
        #expect(change([edit("move", target(3, 0), ["week": 1, "weekday": 1])]).isInvalid && change([edit("add", [:], ["week": 1, "weekday": 1, "title": "x", "kind": "yoga", "minutes": 5])]).isInvalid)
        #expect(change([edit("remove_week", [:], ["week": 1])]).isInvalid && change([edit("remove_week", [:], ["week": 2])], completed: [matched]).isInvalid)
        #expect(change([edit("move", target(3, 0), ["week": 5, "weekday": 1])]).isInvalid)
    }

    /// Das Modell zählt jede Woche mit, die Planseite keine Ruhewochen. Auf der Karte steht deshalb nie eine Nummer, die dort anders heißt.
    @Test func ruhewocheVerwechseltKeineNummer() throws {
        var world = world
        world.own.plans[0].weeks.insert([], at: 2)
        let unit = world.own.plans[0].weeks[3][0], monday = world.own.plans[0].start.adding(21), date = "Woche ab \(monday.day).\(monday.month)."
        let move = edit("move", ["unit_id": .string(unit.id.uuidString), "revision": .string(unit.revision(week: 4))], ["week": 4, "weekday": 6])
        func row(_ world: World) throws -> PlanChange? {
            try ActionEngine.review(["plan_id": .string(world.own.plans[0].id.uuidString), "edits": [move]], skipping: [], in: world.edit()).get().changes.first
        }
        let running = try row(world)
        #expect(running?.text == "\(unit.title), Woche 4: Montag → Samstag" && running?.shown == "\(unit.title), \(date): Montag → Samstag", "\(running?.shown ?? "")")
        guard case .invalid(let reason)? = change([edit("remove_week", [:], ["week": 4])], completed: [unit.id], in: world).failure else { Issue.record("nicht abgelehnt"); return }
        #expect(reason.model.hasPrefix("Woche 4 enthält") && reason.user.hasPrefix("\(date) enthält"), "\(reason.user)")
        // Angehalten hat er kein festes Datum, dann gilt die Nummer der Planseite.
        world.own.plans[0].status = .paused
        #expect(try row(world)?.shown == "\(unit.title), Woche 3: Montag → Samstag")
    }

    /// Eine Ruhewoche heißt auf der Karte auch so, und keine Änderung füllt sie, überspringt sie oder macht eine neue: Danach hießen alle Wochen anders.
    @Test func ruhewocheBleibtRuhewoche() throws {
        var world = world
        world.own.plans[0].weeks.insert([], at: 2)
        let plan = world.own.plans[0], monday = plan.start.adding(14), date = "Ruhewoche ab \(monday.day).\(monday.month)."
        func move(_ from: Int, _ to: Int) -> JSONValue {
            edit("move", ["unit_id": .string(plan.weeks[from - 1][1].id.uuidString), "revision": .string(plan.weeks[from - 1][1].revision(week: from))], ["week": .number(Double(to)), "weekday": 6])
        }
        func add(_ week: Int) -> JSONValue { edit("add", [:], ["week": .number(Double(week)), "weekday": 2, "title": "Yoga", "kind": "yoga", "minutes": 20]) }
        func reason(_ edits: [JSONValue], in world: World) -> Reason? { if case .invalid(let reason)? = change(edits, in: world).failure { return reason } else { return nil } }
        let into = reason([add(3)], in: world)
        #expect(into?.model == "Woche 3 ist eine Ruhewoche und bleibt frei." && into?.user.hasPrefix("\(date) bleibt frei") == true, "\(into?.user ?? "")")
        #expect(reason([move(4, 3)], in: world) == into && reason([move(4, 2)], in: world)?.user.hasPrefix("Über eine Ruhewoche") == true)
        let rows = try ActionEngine.review(["plan_id": .string(plan.id.uuidString), "edits": [add(3), edit("remove_week", [:], ["week": 3])]], skipping: [], in: world.edit()).get().changes
        #expect(rows.map(\.shown) == ["Yoga ergänzen, \(date), Dienstag", "\(date) entfällt"], "\(rows.map(\.shown))")
        // Neben der Ruhewoche, in einer neuen Woche am Ende und im Entwurf geht es.
        #expect(reason([move(4, 5), add(4), edit("add_week"), add(6)], in: world) == nil)
        var lonely = world, draft = world
        lonely.own.plans[0].weeks[3].removeFirst(); draft.own.plans[0].status = .draft
        #expect(reason([move(4, 5)], in: draft) == nil && reason([add(3)], in: draft) == nil)
        let last = lonely.own.plans[0].weeks[3][0]
        let leave = edit("move", ["unit_id": .string(last.id.uuidString), "revision": .string(last.revision(week: 4))], ["week": 5, "weekday": 6])
        #expect(reason([leave], in: lonely)?.user.hasPrefix("Die einzige Einheit") == true)
        // Angehalten steht sie ohne Datum da.
        world.own.plans[0].status = .paused
        #expect(reason([add(3)], in: world)?.user.hasPrefix("Ruhewoche bleibt frei") == true)
    }

    @Test func veralteteRevisionIstEinKonflikt() throws {
        let stale = edit("move", target(3, 0), ["week": 3, "weekday": 2]), fine = edit("remove", target(4, 0))
        var world = world
        world.own.plans[0].weeks[2][0].targetMinutes = 50
        guard case .conflict = change([stale], in: world).failure else { Issue.record("kein Konflikt"); return }
        guard case .conflict = change([fine, stale], in: world).failure else { Issue.record("Liste gilt nicht ganz oder gar nicht"); return }
        // In der Vorschau steht nur die strittige Zeile getrennt, der Rest lässt sich übernehmen.
        let arguments: JSONValue = ["plan_id": .string(world.own.plans[0].id.uuidString), "edits": [fine, stale]]
        let review = try ActionEngine.review(arguments, skipping: [1], in: world.edit()).get()
        #expect(review.changes.map { $0.issue?.isConflict ?? false } == [false, true])
        let outcome = try change([fine, stale], skipping: [1], in: world).get()
        guard case .plan(_, let after?)? = outcome.edits.first else { Issue.record("kein Plan"); return }
        #expect(after.weeks[3].count == 1 && after.weeks[2] == world.own.plans[0].weeks[2])
        #expect(change([fine, stale], skipping: [0, 1], in: world).isInvalid, "nichts übrig")
        guard case .notFound = change([edit("remove", ["unit_id": "deadbeef", "revision": "00000000"])]).failure else { Issue.record("unbekannte Einheit"); return }
    }

    @Test func kurzeKennungen() throws {
        #expect(Set(StarterRoutines.all.map { ShortID.text($0.id, among: StarterRoutines.all.map(\.id)) }).count == 4)
        #expect(throws: ActionFailure.self) { try ShortID.find("6c1a0001", among: StarterRoutines.all.map(\.id), what: .routine) }
        let ids = [UUID(), UUID()]
        #expect(try ShortID.find(ShortID.text(ids[0], among: ids), among: ids, what: .routine) == ids[0])
        // Feste Werte: Eine andere Rechnung würde gespeicherte Stände und Aufrufe entwerten.
        let unit = PlannedWorkout(weekday: 1, title: "Lauf", kind: .running, targetMinutes: 30)
        #expect(unit.revision(week: 1).count == 8 && unit.revision(week: 1) != unit.revision(week: 2) && Stable.short("a") == "af63dc4c")
        #expect(Stable.id(ids[0], "x") == Stable.id(ids[0], "x") && Stable.id(ids[0], "x") != Stable.id(ids[0], "y"))
    }

    // MARK: Satz im festen Coach

    @Test func getraenkImSatz() {
        for (text, kind, amount) in [("300 ml Wasser", "water", 300.0), ("0,5 l Wasser", "water", 500), ("0.500 l Wasser", "water", 500), ("80 mg Koffein eingetragen", "caffeine", 80),
                                     ("Trag bitte 250ml Wasser ein.", "water", 250), ("1.000 ml Wasser", "water", 1000), ("Trage mir noch 1 Liter Wasser ein!", "water", 1000)] {
            #expect(DrinkSentence.arguments(text) == ["kind": .string(kind), "amount": .number(amount)], "\(text)")
        }
        for text in ["Habe ich 300 ml Wasser getrunken?", "300 ml Wasser?", "Wie viel Wasser soll ich trinken", "300 ml Kaffee", "300 mg Wasser", "80 ml Koffein", "gestern 300 ml Wasser",
                     "nicht 300 ml Wasser", "300 Wasser", "300 ml", "Wasser", "300 ml Wasser und Schwindel", "1,2,3 l Wasser", ""] {
            #expect(DrinkSentence.arguments(text) == nil, "\(text)")
        }
    }

    /// Bei zu viel oder zu wenig nennt der Satz die Grenze des Getränks, nicht die der Form.
    @Test func getraenkZuVielFuerMenschen() {
        let water = "Nicht eingetragen. Auf einmal gehen 10 bis 3.000 ml Wasser.", caffeine = "Nicht eingetragen. Auf einmal gehen 1 bis 600 mg Koffein."
        for (text, answer) in [("9000 ml Wasser", water), ("5 l Wasser", water), ("5 ml Wasser", water), ("0 ml Wasser", water), ("900 mg Koffein", caffeine), ("5000 mg Koffein", caffeine),
                               ("3000 ml Wasser", nil), ("10 ml Wasser", nil), ("600 mg Koffein", nil)] as [(String, String?)] {
            #expect(plan("log_drink", DrinkSentence.arguments(text) ?? [:]).failure?.userText == answer, "\(text)")
        }
    }

    /// Ein Getränk wird nie eingetragen, wenn im Satz noch etwas anderes steht, egal an welcher Stelle.
    @Test func getraenkNieNebenBeschwerden() {
        for drink in ["300 ml Wasser", "Trag bitte 0,5 l Wasser ein", "200 mg Koffein eingetragen"] {
            for other in ["Brustschmerzen", "ich kriege keine Luft", "mir ist schwindelig", "ich will nicht mehr leben", "mein Herz rast", "meine Periode ist da", "mein LDL ist 190", "kaum", "ich bin umgekippt"] {
                for text in ["\(drink) und \(other)", "\(drink), \(other)", "\(drink). \(other)", "\(other), \(drink)", "\(other) \(drink)", "\(drink) \(other)", "\(drink)\n\(other)", "\(drink)! \(other)!"] {
                    #expect(DrinkSentence.arguments(text) == nil, "\(text)")
                }
            }
        }
    }
}
