import Foundation

/// Alles, was der Nutzer selbst einträgt. Liegt als eine JSON-Datei je Sammlung in der App Group.
/// Eine neue Sammlung braucht einen Eintrag in `files`; ein Test meldet, wenn er fehlt.
public struct UserCollections: Sendable {
    public var profile = UserProfile()
    public var settings = AppSettings()
    public var tags = DefaultTags.start
    public var journal: [JournalEntry] = []
    public var meals: [MealEntry] = []
    public var foods: [Food] = []                 // eigene und zuletzt benutzte
    public var recipes: [Recipe] = []             // eigene Gerichte
    public var routines: [Routine] = []           // nur selbst angelegte und was ein Plan braucht
    public var customExercises: [Exercise] = []
    public var sessions: [StrengthSession] = []
    public var exerciseNotes: [String: String] = [:]      // eigene Notiz je Übung, gilt in jedem Training
    public var plans: [TrainingPlan] = []
    public var planDraft = PlanDraft()            // wo jemand beim Erstellen eines Plans steht
    public var manualWorkouts: [Workout] = []     // nachgetragen, z. B. Training ohne Uhr
    public var efforts: [UUID: Double] = [:]      // Anstrengung zu Trainings aus Apple Health
    public var pulsePeaks: [PulsePeak] = []       // höchster gehaltener Puls je Training
    public var localValues: [LocalValue] = []     // noch nicht in Apple Health, weil der Zugriff fehlt
    public var standardDrinks = StandardDrinks()  // eigene Größen zum schnellen Eintragen
    public var wakeAlarm = WakeAlarm()
    public var labResults: [LabResult] = []       // Laborwerte mit Datum und Bereich aus dem Befund
    public var labMarkers: [LabMarker] = []       // nur selbst angelegte Werte
    public var documents: [HealthDocument] = []   // Angaben zu abgelegten Dokumenten, die Dateien liegen daneben
    public var bodyResults: [BodyResult] = []     // Körperwerte, die Apple Health nicht kennt oder noch nicht hat
    public var cycle: [CycleEntry] = []           // noch nicht in Apple Health
    public var memories = MemoryBook()            // was der Assistent sich merkt
    public var conversations = ConversationList() // Gespräche mit dem Assistenten
    public var confidential = ConversationList()  // vertrauliche, sie laufen ab und werden nie exportiert
    public var changes: [ChangeRecord] = []       // was der Assistent oder eine KI geändert hat
    public var checkIns: [CheckIn] = []           // Aufgaben zu festen Zeiten
    public init() {}
}

public extension UserCollections {
    /// Der Teil, den Aktionen ändern dürfen.
    var editable: EditableData {
        get { EditableData(journal: journal, meals: meals, workouts: manualWorkouts, routines: routines, plans: plans, values: localValues, memories: memories, checkIns: checkIns) }
        set {
            journal = newValue.journal; meals = newValue.meals; manualWorkouts = newValue.workouts
            routines = newValue.routines; plans = newValue.plans; localValues = newValue.values; memories = newValue.memories; checkIns = newValue.checkIns
        }
    }
}

public extension UserCollections {
    /// Jeder Text einer verbundenen KI, der noch irgendwo steht.
    var foreignTexts: Set<String> { editable.foreignTexts.union(sessions.flatMap(\.foreignTexts)).union(foods.flatMap(\.foreignTexts)) }
}

public extension UserCollections {
    /// Alle Gespräche zusammen.
    var talks: ConversationBook {
        get { ConversationBook(kept: conversations, confidential: confidential) }
        set { conversations = newValue.kept; confidential = newValue.confidential }
    }

    /// Was in der normalen Datei steht. Die Oberfläche kennt nur `changes`, getrennt wird erst beim Sichern.
    internal var lastingChanges: [ChangeRecord] {
        get { changes.filter { !$0.staysInTalk } }
        set { let new = Set(newValue.map(\.id)); changes = changes.filter { $0.staysInTalk && !new.contains($0.id) } + newValue }
    }
    /// Körbe vertraulicher Gespräche. Steht dieselbe Änderung auch in der normalen Datei, hat die Person inzwischen zugestimmt: Dann gilt die.
    internal var confidentialBaskets: [ChangeRecord] {
        get { changes.filter(\.staysInTalk) }
        set { let old = lastingChanges, known = Set(old.map(\.id)); changes = newValue.filter { $0.staysInTalk && !known.contains($0.id) } + old }
    }

    /// Ändert etwas und nimmt die Körbe der Gespräche mit, die dabei wegfallen, egal auf welchem Weg.
    /// `isMarked`: Die Änderung kommt von einer Aktion, `ActionEngine` hat die Herkunft schon vermerkt.
    internal mutating func change<Value>(_ path: WritableKeyPath<UserCollections, Value>, isMarked: Bool = false, _ change: (inout Value) -> Void) {
        let foreign = isMarked ? [] : foreignTexts, earlier = foreign.isEmpty ? nil : self
        defer { if let earlier { keepOrigin(of: Set(foreign.compactMap(TextKey.init)), since: earlier) } }
        // Endet ein vertrauliches Gespräch, während sein Korb noch entsteht, bliebe der sonst bis zum nächsten Start liegen.
        defer { dropOrphans() }
        guard changes.contains(where: \.isBasket) else { change(&self[keyPath: path]); return }
        let stamps = [conversations.stamp, confidential.stamp], before = talkIDs
        change(&self[keyPath: path])
        guard [conversations.stamp, confidential.stamp] != stamps else { return }
        let gone = before.subtracting(talkIDs)
        if !gone.isEmpty { changes.removeAll { $0.isBasket && $0.chat.map(gone.contains) == true } }
    }
    /// Übernimmt die App oder die Uhr einen Text einer verbundenen KI in einen anderen Eintrag, geht seine Herkunft mit. Jede Änderung kommt
    /// hier vorbei, deshalb gibt es keine Kopie ohne sie.
    private mutating func keepOrigin(of foreign: Set<TextKey>, since before: UserCollections) {
        keepOrigin(\.meals, of: foreign, since: before); keepOrigin(\.foods, of: foreign, since: before)
        keepOrigin(\.manualWorkouts, of: foreign, since: before); keepOrigin(\.sessions, of: foreign, since: before)
        keepOrigin(\.routines, of: foreign, since: before); keepOrigin(\.plans, of: foreign, since: before)
    }
    private mutating func keepOrigin<Item: TextOrigin & Identifiable & Equatable>(_ path: WritableKeyPath<UserCollections, [Item]>, of foreign: Set<TextKey>, since before: UserCollections) {
        guard self[keyPath: path] != before[keyPath: path] else { return }
        let old = Dictionary(before[keyPath: path].map { ($0.id, $0) }) { first, _ in first }
        self[keyPath: path] = self[keyPath: path].map { item in
            guard item != old[item.id] else { return item }
            var copy = item
            copy.mark(since: old[item.id], where: foreign.holds)
            return copy
        }
    }
    /// Körbe vertraulicher Gespräche, die es nicht mehr gibt.
    private mutating func dropOrphans() {
        guard changes.contains(where: \.staysInTalk) else { return }
        let left = Set(confidential.all.map(\.id))
        func isOrphan(_ record: ChangeRecord) -> Bool { record.staysInTalk && !(record.chat.map(left.contains) ?? false) }
        if changes.contains(where: isOrphan) { changes.removeAll(where: isOrphan) }
    }
    private var talkIDs: Set<UUID> { Set((conversations.all + confidential.all).map(\.id)) }

    /// Gemerktes, das gerade hinausdarf.
    var sharedMemories: [Memory] { settings.usesMemory ? memories.shareable : [] }

    /// Nach dem Lesen aller Dateien. War das Gedächtnis beschädigt, kennen alte Gespräche und Änderungen noch Nummern daraus. „Vergiss m2“ träfe sonst
    /// eine andere Zeile. `locked` und `damaged` nennen Sammlungen, die sich gerade oder nie mehr lesen lassen.
    mutating func settle(locked: Set<String> = [], damaged: Set<String> = []) {
        renewJournal(locked: locked, damaged: damaged)
        confidential.dropUnreadable()
        dropOrphans()
        let known = (conversations.all + confidential.all).flatMap { $0.chat?.memories ?? [] }.map(\.number)
            + changes.flatMap(\.edits).compactMap { if case .memory(let before, let after) = $0 { (after ?? before)?.number } else { nil } }
        memories.reserve(upTo: known.max() ?? 0)
    }

    /// Stellt ältere Daten einmal auf die kürzere Vorgabe um, wenn die Person nichts selbst ausgewählt hatte.
    private mutating func renewJournal(locked: Set<String>, damaged: Set<String>) {
        if !tags.contains(where: { $0.id == DefaultTags.morningFeeling.id }) { tags.append(DefaultTags.morningFeeling) }
        // Eine beschädigte Auswahl beginnt neu. Was beantwortet ist, bleibt dabei sichtbar.
        if damaged.contains("tags"), !damaged.contains("journal"), !locked.contains("journal") {
            let answered = Set(journal.map(\.tagID))
            for index in tags.indices where answered.contains(tags[index].id) { tags[index].isActive = true }
        }
        // Ohne Einträge und Antworten lässt sich nicht sagen, was bleiben muss. Was nur gesperrt ist, versucht der nächste Start noch einmal.
        let needed: Set<String> = ["tags", "journal"]
        guard !settings.hasNewJournal, locked.isDisjoint(with: needed) else { return }
        settings.hasNewJournal = true
        if damaged.isDisjoint(with: needed) { tags = DefaultTags.renewed(tags, answered: Set(journal.map(\.tagID))) }
    }
}

/// Getränk, das nur in der App liegt, in älteren Dateien auch ein Gewicht. Sobald Apple Health es annimmt, zieht es dorthin um.
public struct LocalValue: Codable, Sendable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable { case water, caffeine, weight }
    public var id: UUID, kind: Kind, amount: Double, date: Date
    public init(id: UUID = UUID(), kind: Kind, amount: Double, date: Date) { self.id = id; self.kind = kind; self.amount = amount; self.date = date }

    public var drink: Drink? { switch kind { case .water: .water; case .caffeine: .caffeine; case .weight: nil } }
}

public extension [DayKey: DayRecord] {
    /// Rechnet einen Eintrag in die Messwerte seines Tages ein.
    mutating func add(_ value: LocalValue) {
        let day = DayKey(value.date)
        if let drink = value.drink { self[day, default: DayRecord(day: day)].add(drink, value.amount, at: value.date) }
        else { self[day, default: DayRecord(day: day)].weightKg = value.amount }
    }
}

#if DEBUG
public extension UserCollections {
    /// Die Einträge des Beispiels, dazu ein eigenes Gericht.
    init(demo: (input: EngineInput, routines: [Routine], plan: TrainingPlan)) {
        self.init()
        profile = demo.input.profile; tags = demo.input.tags; journal = demo.input.journal
        meals = demo.input.meals; sessions = demo.input.strength
        routines = demo.routines; plans = [demo.plan]
        let amounts = [("reis-gekocht", 600.0), ("haehnchenbrust", 400), ("brokkoli", 400), ("olivenoel", 20)]
        let ingredients = amounts.compactMap { name, grams in
            BasicFoods.all.first { $0.id == "basic-" + name }.map { Recipe.Ingredient(food: $0, grams: grams) }
        }
        recipes = [Recipe(name: "Reispfanne", portions: 3, ingredients: ingredients)]
        wakeAlarm.weekdays = Array(1...7); wakeAlarm = wakeAlarm.armed(at: Date())
        (labResults, labMarkers) = DemoData.labResults(today: demo.input.records.keys.max() ?? .today)
        documents = HealthDocument.samples(today: demo.input.records.keys.max() ?? .today)
        bodyResults = DemoData.bodyResults(demo.input.records)
        if let last = demo.input.records.keys.max() { cycle = DemoCycle.entries(today: last) }
    }
}
#endif

public extension [Food] {
    /// Ist dasselbe Lebensmittel gespeichert, gilt dessen Wahl von Hand, auch „Automatisch“: Ein Korb kann älter sein.
    func grouped(_ food: Food) -> Food {
        guard let known = first(where: { $0.id == food.id }) else { return food }
        var result = food
        result.scoreGroup = known.scoreGroup
        return result
    }
    /// Merkt sich die Wahl von Hand, auch für ein Lebensmittel, das hier noch fehlt, etwa aus dem Gespräch. `nil` nimmt sie zurück.
    /// Gelöschte eigene Lebensmittel und Gerichte legt das nicht neu an. `recipes`: alle, die es noch gibt.
    mutating func setGroup(_ group: FoodGroup?, for food: Food, recipes: [Recipe]) {
        guard contains(where: { $0.id == food.id }) else {
            guard group != nil, food.origin != .own, food.origin != .recipe || recipes.contains(where: { $0.foodID == food.id }) else { return }
            var new = food
            new.scoreGroup = group
            use(new)
            return
        }
        for index in indices where self[index].id == food.id { self[index].scoreGroup = group }
    }
    /// Bringt ein gespeichertes Lebensmittel auf den neuen Stand. Die Wahl von Hand bleibt.
    mutating func renew(_ food: Food) {
        if let index = firstIndex(where: { $0.id == food.id }) { self[index] = grouped(food) }
    }
    /// Setzt ein gegessenes Lebensmittel an den Anfang. Fremde fallen nach `limit` weg, selbst angelegte und solche mit einer Wahl von Hand bleiben.
    mutating func use(_ food: Food, limit: Int = 200) {
        removeAll { $0.id == food.id }
        insert(food, at: 0)
        self = enumerated().filter { $0.offset < limit || $0.element.origin == .own || $0.element.scoreGroup != nil }.map(\.element)
    }
}

/// Vorgaben für das laufende Krafttraining.
public struct StrengthSettings: Codable, Sendable, Equatable {
    /// Geänderte Werte gelten auch für die nächsten gleichen Sätze, siehe `StrengthSession.fillOpenSets`.
    public var fillsSets = true
    /// Pause für neu hinzugefügte Übungen, in Sekunden.
    public var defaultRest = 120
    /// Kurzer Ton am Ende der Pause, wenn das Training offen ist.
    public var playsSound = true
    /// Puls in der Live-Aktivität auf Sperrbildschirm und Dynamic Island. Auf der Trainingsseite steht er immer.
    public var showsPulse = true

    public init() {}
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self); let d = StrengthSettings()
        fillsSets = try c.decodeIfPresent(Bool.self, forKey: .fillsSets) ?? d.fillsSets
        defaultRest = try c.decodeIfPresent(Int.self, forKey: .defaultRest) ?? d.defaultRest
        playsSound = try c.decodeIfPresent(Bool.self, forKey: .playsSound) ?? d.playsSound
        showsPulse = try c.decodeIfPresent(Bool.self, forKey: .showsPulse) ?? d.showsPulse
    }
}

public struct AppSettings: Codable, Sendable, Equatable {
    public var onboardingDone = false
    public var historyDays = 365
    public var notifyMorning = false
    public var notifyBedtime = false
    /// Mitteilung, wenn die eigene KI etwas geändert hat oder ändern möchte.
    public var notifyOwnAI = false
    public var weatherEnabled = false
    public var coach: CoachProvider = .rules
    /// „Gründlich“ statt „Standard“ im Gespräch mit Claude.
    public var thoroughModel = false
    /// Ob der Assistent sich etwas merkt und Gemerktes benutzt.
    public var usesMemory = true
    /// Gilt ab dem nächsten Gespräch.
    public var persona: Persona = .calm
    /// „So sollst du mit mir reden“, höchstens `Persona.longestWish` Zeichen.
    public var toneWish = ""
    /// So lange bleibt ein vertrauliches Gespräch ohne Nutzung, und ob es Gemerktes kennt.
    public var confidentialLifetime: Conversation.Lifetime = .hour
    public var confidentialUsesMemory = false
    public var cycle = CycleSettings()
    /// „Karten vom Assistenten“ auf Übersicht und Fitness. Aus, bis die Person es einschaltet, denn dann fragt die App von selbst.
    public var assistantCards = false
    /// Das Journal hat schon die kürzere Vorgabe. In älteren Dateien fehlt das, dann stellt `settle` einmal um.
    var hasNewJournal = true
    /// „Nicht jetzt“ auf die Frage nach dem Namen. Die Übersicht fragt dann nicht mehr.
    public var skipsNameQuestion = false
    public var strength = StrengthSettings()
    /// „Fitness bearbeiten“: Reihenfolge und Auswahl der Bereiche.
    public var fitness = FitnessHome()
    /// Appearance: Kulisse der Übersicht, Glasflächen und ob ihr Licht der Neigung folgt, siehe `GlassLook`.
    public var scenery: Scenery = .weather
    public var usesGlass = true
    public var lightFollowsTilt = true

    public enum CoachProvider: String, Codable, Sendable, CaseIterable { case rules, onDevice, claude }

    public init() {}
    // Fehlende Schlüssel dürfen ältere Dateien nicht unlesbar machen. Bis 1.1 stand hier auch `demoMode`, der Schlüssel zählt nicht mehr.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self); let d = AppSettings()
        onboardingDone = try c.decodeIfPresent(Bool.self, forKey: .onboardingDone) ?? d.onboardingDone
        historyDays = try c.decodeIfPresent(Int.self, forKey: .historyDays) ?? d.historyDays
        notifyMorning = try c.decodeIfPresent(Bool.self, forKey: .notifyMorning) ?? d.notifyMorning
        notifyBedtime = try c.decodeIfPresent(Bool.self, forKey: .notifyBedtime) ?? d.notifyBedtime
        notifyOwnAI = try c.decodeIfPresent(Bool.self, forKey: .notifyOwnAI) ?? d.notifyOwnAI
        weatherEnabled = try c.decodeIfPresent(Bool.self, forKey: .weatherEnabled) ?? d.weatherEnabled
        coach = (try? c.decodeIfPresent(CoachProvider.self, forKey: .coach)) ?? d.coach
        thoroughModel = try c.decodeIfPresent(Bool.self, forKey: .thoroughModel) ?? Self.wasThorough(decoder, coach)
        usesMemory = try c.decodeIfPresent(Bool.self, forKey: .usesMemory) ?? d.usesMemory
        persona = (try? c.decodeIfPresent(Persona.self, forKey: .persona)) ?? d.persona
        toneWish = try c.decodeIfPresent(String.self, forKey: .toneWish) ?? d.toneWish
        confidentialLifetime = (try? c.decodeIfPresent(Conversation.Lifetime.self, forKey: .confidentialLifetime)) ?? d.confidentialLifetime
        confidentialUsesMemory = try c.decodeIfPresent(Bool.self, forKey: .confidentialUsesMemory) ?? d.confidentialUsesMemory
        cycle = try c.decodeIfPresent(CycleSettings.self, forKey: .cycle) ?? d.cycle
        assistantCards = try c.decodeIfPresent(Bool.self, forKey: .assistantCards) ?? d.assistantCards
        hasNewJournal = try c.decodeIfPresent(Bool.self, forKey: .hasNewJournal) ?? false
        skipsNameQuestion = try c.decodeIfPresent(Bool.self, forKey: .skipsNameQuestion) ?? d.skipsNameQuestion
        strength = try c.decodeIfPresent(StrengthSettings.self, forKey: .strength) ?? d.strength
        fitness = (try? c.decodeIfPresent(FitnessHome.self, forKey: .fitness)) ?? d.fitness
        scenery = (try? c.decodeIfPresent(Scenery.self, forKey: .scenery)) ?? d.scenery
        usesGlass = try c.decodeIfPresent(Bool.self, forKey: .usesGlass) ?? d.usesGlass
        lightFollowsTilt = try c.decodeIfPresent(Bool.self, forKey: .lightFollowsTilt) ?? d.lightFollowsTilt
    }

    /// Ob die Übersicht nach dem Namen fragt.
    public func asksForName(_ profile: UserProfile) -> Bool { onboardingDone && !skipsNameQuestion && profile.firstName == nil }

    /// Fassung 1.0 merkte sich den Namen des Modells. Opus war dort voreingestellt, deshalb zählt es nur, wenn Claude auch gewählt war.
    private static func wasThorough(_ decoder: Decoder, _ coach: CoachProvider) -> Bool {
        enum OldKey: String, CodingKey { case claudeModel }
        let name = try? decoder.container(keyedBy: OldKey.self).decodeIfPresent(String.self, forKey: .claudeModel)
        return coach == .claude && name?.contains("opus") == true
    }
}

/// Die eigenen Daten. Gespeichert und exportiert wird nur `own`. Bedientests und Bilder zeigen stattdessen Beispieldaten, streng getrennt davon:
/// Änderungen landen dann im Beispiel. Einzige Ausnahme sind die Einstellungen, sie gelten in beiden Fällen.
public struct UserData: Sendable {
    public private(set) var own: UserCollections
    /// Gesetzt wird es nur im Debug-Build mit `useSamples`, gespeichert nie. In der ausgelieferten App bleibt es deshalb immer leer.
    private var sample: UserCollections?

    public init(own: UserCollections = UserCollections()) { self.own = own }

    /// Einzige Quelle dafür, ob Beispieldaten zu sehen sind.
    public var isDemo: Bool { sample != nil }
    /// Was die Oberfläche zeigt.
    public var shown: UserCollections { sample ?? own }

    #if DEBUG
    private var sampleDay: DayKey?
    /// Ab jetzt sind bis zum Ende der App Beispieldaten zu sehen, bis zu `show` leere. Einen Weg zurück gibt es nicht.
    public mutating func useSamples() { sample = UserCollections(); sample?.settings = own.settings; sampleDay = nil }
    /// Ob für diesen Tag noch Beispieldaten fehlen.
    public func needsSample(for day: DayKey) -> Bool { isDemo && sampleDay != day }
    public mutating func show(sample new: UserCollections, for day: DayKey) {
        guard isDemo else { return }
        sample = new; sample?.settings = own.settings; sampleDay = day
    }
    #endif

    /// `isMarked`: siehe `UserCollections.change`.
    public mutating func change<Value>(_ path: WritableKeyPath<UserCollections, Value>, isMarked: Bool = false, _ change: (inout Value) -> Void) {
        if sample != nil {
            sample!.change(path, isMarked: isMarked, change)
            own.settings = sample!.settings
        } else {
            own.change(path, isMarked: isMarked, change)
        }
    }

    /// Echter Eintrag, den Apple Health nicht annahm. Er gehört immer zu den eigenen Daten.
    public mutating func keep(_ value: LocalValue) { if !own.localValues.contains(where: { $0.id == value.id }) { own.localValues.append(value) } }
    /// Ältere Versionen legten ein Gewicht, das Apple Health nicht annahm, zu den Getränken. Hier kommt es zu den Körperwerten, mit derselben Kennung.
    /// Der Aufrufer sichert und entfernt es erst danach mit `handedOver`, sonst ginge es bei einem Abbruch zwischen den beiden Dateien verloren.
    public mutating func copyOldWeights() -> [UUID] {
        let old = own.localValues.filter { $0.kind == .weight }
        own.bodyResults += old.filter { value in !own.bodyResults.contains { $0.id == value.id } }.map { BodyResult(id: $0.id, kind: .weight, value: $0.amount, date: $0.date, changed: $0.date) }
        return old.map(\.id)
    }
    /// Ältere Fassungen merkten sich Pause und Planeinheit des laufenden Trainings neben den Dateien. Liefert, ob es etwas zu sichern gibt.
    public mutating func adoptOldTraining(_ data: Data) -> Bool {
        guard let old = try? JSONDecoder().decode(OldTrainingMemo.self, from: data), let index = own.sessions.firstIndex(where: { $0.id == old.sessionID }) else { return false }
        return own.sessions[index].adopt(old)
    }
    /// Dateien, deren Eintrag fehlte. Sie gehören immer zu den eigenen Daten.
    public mutating func recover(_ found: [HealthDocument]) { own.documents += found.filter { new in !own.documents.contains { $0.id == new.id } } }
    /// Zieht den echten Wecker nach, auch wenn Beispieldaten zu sehen sind.
    public mutating func adopt(_ alarm: WakeAlarm) { own.wakeAlarm = alarm }
    /// Entfernt abgelaufene vertrauliche Gespräche, auch die eigenen, während die Beispieldaten zu sehen sind. `answering`: Dort läuft noch eine Antwort, das zählt
    /// als Nutzung. Liefert, ob sich etwas geändert hat.
    @discardableResult
    public mutating func prune(at now: Date, answering: Set<UUID> = []) -> Bool {
        func cleared(_ old: ConversationBook) -> ConversationBook? {
            guard old.confidential.all.contains(where: { $0.isExpired(at: now) }) else { return nil }
            var talks = old
            for id in answering { talks.change(id) { $0.touch(now) } }
            talks.prune(at: now)
            return talks
        }
        var isGone = false
        if let talks = cleared(own.talks) { own.change(\.talks) { $0 = talks }; isGone = true }
        if let old = sample?.talks, let talks = cleared(old) { sample?.change(\.talks) { $0 = talks }; isGone = true }
        return isGone
    }
    /// Der Wert steht jetzt in Apple Health.
    public mutating func handedOver(_ id: UUID) { own.localValues.removeAll { $0.id == id } }
    /// Nur, wenn sich der Eintrag inzwischen nicht geändert hat.
    public mutating func handedOver(_ entry: CycleEntry) { own.cycle.removeAll { $0 == entry } }
}

extension UserCollections {
    /// Bis 1.1 standen in jeder Liste vier Routinen, die niemand angelegt hatte. Weg darf nur, was unverändert, nie benutzt und in keinem Plan ist und
    /// was keine Änderung des Assistenten oder einer KI nennt. Nur aufrufen, wenn alles dafür Nötige vollständig gelesen ist.
    mutating func dropUnusedStarters() {
        var used = Set(sessions.compactMap(\.routineID)).union(plans.flatMap { $0.weeks.joined().compactMap(\.routineID) })
        for build in [planDraft.own, planDraft.result].compactMap({ $0 }) { used.formUnion(build.plan.trainingUnits.compactMap(\.routineID)) }
        let candidates = routines.filter { !used.contains($0.id) && StarterRoutines.isUntouched($0) }.map(\.id)
        guard !candidates.isEmpty else { return }
        for record in changes {
            guard let text = (try? JSONEncoder().encode(record)).map({ String(decoding: $0, as: UTF8.self).lowercased() }) else { return }
            // In einem Vorschlag kann die Kennung gekürzt stehen, und der Anfang ist bei allen vieren gleich.
            if record.isOpen, text.contains(StarterRoutines.sharedPrefix) { return }
            used.formUnion(candidates.filter { text.contains($0.uuidString.lowercased()) })
        }
        routines.removeAll { candidates.contains($0.id) && !used.contains($0.id) }
    }

    /// Die Datei der Routinen fehlt oder ist nicht lesbar: Was ein Plan von den mitgelieferten braucht, ist wieder da.
    mutating func restoreStarters() {
        routines += StarterRoutines.missing(plans.flatMap { $0.weeks.joined().compactMap(\.routineID) }, in: routines)
    }
}
