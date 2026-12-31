#if DEBUG
import LichtstandHealth
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Nur im Debug-Build: öffnet eine Ansicht direkt mit Beispieldaten, damit die CI jede Seite fotografieren kann.
/// Start: `-pruefansicht schlaf`
enum Pruefansicht: String, CaseIterable {
    case heute, tagebuch, training, koerper, start, assistent, einstellungen
    case schlaf, erholung, belastung, stress, energie, vitalwerte, hrvMessung, hrvMessnacht, hrvEineMessung, ernaehrung, einblicke, verlauf, verlaufGewicht, trainingsdetail, essen, nachtragen
    case plaene, plan, vorlage, planBearbeiten, routinen, routineBearbeiten, uebungen, uebung, eigeneUebung, muskeln, marker, katalog, puls, altersverlauf
    case startEnde, startZiele, gemischt, verwalten, menge, lebensmittel, ziele, mahlzeit, gericht, schaetzung, scheiben, barcode
    case wecker, weckerStellen, schlafziel
    /// Mehrere Seiten in einem Start, siehe `Seitenfolge`.
    case seitenfolge
    case labor, laborwert, laborwechsel, blutalter, laborEintrag, laborlang, laborpunkt, laborgeburt
    case dokumente, dokument
    case koerperwerte, koerperwertEintrag
    case zyklus, zyklusEintrag, zyklusEinstellungen, zyklusFaelle, zyklusWillkommen, zyklusLadefehler, zyklusMehr, kanarie
    /// Sucht im Speicher der App nach Fotos.
    case fotospuren
    /// Prüft den Speicher für eigene Fotos im Simulator.
    case fotomappe
    case aenderungen, aenderungenVoll, assistentAktion
    case coach, einrichtung
    case eigeneKI
    case gespraeche, gespraecheLeer, gespraecheVoll, gespraecheUnlesbar, gespraech, gespraechsprobe, gedaechtnis, gedaechtnisLeer, gedaechtnisAus, gedaechtnisVoll, persoenlichkeit, diagramme
    case textLeer, textLang, textOhneClaude, textAus
    case recherche
    /// Alle gemeinsamen Bausteine und die Platzhalter der Unterseiten, siehe `BausteineProbe`.
    case bausteine, platzhalter
    /// Karten der Übersicht in seltenen Zuständen, siehe `UebersichtProbe`.
    case uebersichtKarten
    case kalender, kalenderZustimmung, kalenderEcht
    case checkIns, checkInsLeer, gespraecheCheckIns
    /// Schätzseite ohne und mit auffälligen Werten in jeder geschützten Datenart, zum Vergleich der gesendeten Anfrage.
    case schaetzungOhneWerte, schaetzungMitWerten

    /// Nur im Simulator: Auf einem echten iPhone dürfen Tests weder Daten löschen noch Beispieldaten zeigen.
    static let arguments: [String] = {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.arguments
        #else
        return []
        #endif
    }()

    /// Gedächtnis ausgeschaltet.
    static let hasNoMemory = [.gedaechtnisAus, .textAus].contains(current)

    static let current: Pruefansicht? = {
        let args = arguments
        guard let i = args.firstIndex(of: "-pruefansicht"), args.indices.contains(i + 1) else { return nil }
        return Pruefansicht(rawValue: args[i + 1])
    }()

    /// `-frisch`: eigene Daten vor dem Start löschen, wie nach einer Neuinstallation.
    static let isFresh = arguments.contains("-frisch")

    /// `-wetter`: Wetter eingeschaltet, mit festen Werten.
    static let hasWeather = arguments.contains("-wetter") || weatherSample.map { $0 != .off } == true

    /// `-wetterfall <fall>`: was statt Standort und Netz kommt. „aus“: Wetter aus, nach dem Einschalten kommt festes. „abend“: Die Sonne geht gleich unter,
    /// egal wie spät es ist. „fehler“: Erst „Erneut versuchen“ gelingt.
    enum WeatherSample: String { case fixed = "fest", off = "aus", evening = "abend", denied = "gesperrt", failed = "fehler" }
    static let weatherSample: WeatherSample? = {
        guard let i = arguments.firstIndex(of: "-wetterfall"), arguments.indices.contains(i + 1) else { return arguments.contains("-wetter") ? .fixed : nil }
        return WeatherSample(rawValue: arguments[i + 1])
    }()

    /// `-ladefehler`: Apple Health liefert nichts, sondern meldet einen Fehler. `-ohnehealth`: Das Gerät hat kein Apple Health.
    static let loadProblem: HealthProblem? = arguments.contains("-ohnehealth") ? .unavailable : arguments.contains("-ladefehler") ? .locked : nil

    /// `-ladefehler-einmal`: Nur das erste Lesen aus Apple Health scheitert, das zweite wartet auf `Halt.laden`. Zählt auch das Lesen in der Einrichtung.
    static let failsOnce = arguments.contains("-ladefehler-einmal")
    @MainActor private static var reads = 0
    @MainActor static func failOnce() async throws {
        guard failsOnce else { return }
        reads += 1
        if reads == 1 { throw HealthProblem.locked }
        if reads == 2 { await Halt.laden.wait() }
    }

    /// `-schreiben-abgelehnt`: Getränke und Gewicht nimmt Apple Health nicht an, als hätte die Person das Schreiben im Dialog abgelehnt.
    static let refusesWriting = arguments.contains("-schreiben-abgelehnt")

    /// `-zugriffgefragt`: Der Dialog von Apple Health gilt als beantwortet.
    static let hasAskedForHealth = arguments.contains("-zugriffgefragt")

    /// `-start-fertig`: Die Einrichtung öffnet gleich ihre letzte Seite, für Tests, denen es um etwas danach geht. Gilt nur für das erste Mal.
    @MainActor static var startsAtFinish = arguments.contains("-start-fertig")

    /// `-ohne-dialog`: Die Einrichtung öffnet den Dialog von Apple Health nicht. Je Simulator kommt er nur einmal, und ihn braucht nur ein Test.
    static let skipsHealthDialog = arguments.contains("-ohne-dialog")

    /// `-meldung-steht`: Was sonst nach Sekunden verschwindet, bleibt bis zum Ruf, siehe `Kurzmeldung`.
    static let holdsNotices = arguments.contains("-meldung-steht")

    /// `-rollzaehler`: zählt mit, wie oft das Gespräch neu entscheidet, wohin es rollt.
    static let countsScrolling = arguments.contains("-rollzaehler")

    /// `-uhr <Minuten>`: stellt die Uhr der Gespräche vor, damit vertrauliche ablaufen.
    static let clockShift: TimeInterval = {
        guard let i = arguments.firstIndex(of: "-uhr"), arguments.indices.contains(i + 1) else { return 0 }
        return (Double(arguments[i + 1]) ?? 0) * 60
    }()

    /// `-eigene`: eigene Daten statt der Beispiele, damit ein zweiter Start sie wiederfindet.
    static let usesOwnData = arguments.contains("-eigene")

    /// `-nachtfrage`: Im Simulator fragt die App nur damit nach der letzten Nacht, sonst läge das Blatt über jedem anderen Test.
    static let asksForNight: Bool = {
        #if targetEnvironment(simulator)
        return arguments.contains("-nachtfrage")
        #else
        return true
        #endif
    }()

    /// `-ohne-modell`: Apples Sprachmodell gilt als nicht verfügbar, auch wenn der Simulator es hat.
    static let lacksModel = arguments.contains("-ohne-modell")

    /// `-nur-uhr`: wie ohne Körperwerte, Journal und Blutwerte. Mit `-ohne-antworten` öffnet sich die Einrichtung des biologischen Alters.
    static let hasOnlyWatch = arguments.contains("-nur-uhr")

    /// `-angehalten`: Nach dem ersten Laden wartet jedes Rechnen auf `Halt.rechnen`, jedes Zurücknehmen auf `Halt.zuruecknehmen`.
    static let isHeld = arguments.contains("-angehalten")

    /// `-laden-haelt`: Der Start wartet zweimal auf `Halt.laden`, vor den eigenen Daten und vor Apple Health.
    static let holdsLoading = arguments.contains("-laden-haelt")

    /// `-plan-wartet`: ein Vorschlag zu einem Plan, dessen Haken nur aus Apple Health kommt, siehe `Ladeprobe`.
    static let hasWaitingPlan = arguments.contains("-plan-wartet")

    /// `-nacht`: Zu eigenen Daten kommt die letzte Nacht, als stünde sie in Apple Health, siehe `Ladeprobe`.
    static let hasNight = arguments.contains("-nacht")

    /// `-bewegung`: dazu zwei Wochen mit Ruhe- und Aktivitätsverbrauch und Schritten, zusammen 2.400 kcal am Tag.
    static let hasMovement = arguments.contains("-bewegung")

    /// `-rechenweg-haelt`: Der Rechenweg der Einrichtung wartet viermal auf `Halt.rechenweg`.
    static let holdsSteps = arguments.contains("-rechenweg-haelt")
    /// `-werte-halten`: Beim Berechnen wartet jeder Durchgang nach dem ersten Wert auf `Halt.werte`.
    static let holdsValues = arguments.contains("-werte-halten")
    /// `-lesen-haelt`: Das Lesen aus Apple Health in der Einrichtung wartet auf `Halt.lesen`.
    static let holdsReading = arguments.contains("-lesen-haelt")
    /// `-flug-haelt`: Der Flug der Ringe wartet an seinen drei Stellen aus `Ringflug.stops` auf `Halt.flug`.
    static let holdsFlight = arguments.contains("-flug-haelt")

    /// `-streichen`: Die Diagramme auf Schlaf, Erholung, Stress, Belastung, Energie und Puls öffnen sich, als läge schon ein Finger darauf. So sind Strich und Punkt auf einem Bild zu sehen.
    static let showsScrub = arguments.contains("-streichen")

    /// `-funkeln`: Die Sterne bewegen sich auch im Simulator. Sonst stehen sie dort still, damit Bilder vergleichbar bleiben.
    static let twinkles = arguments.contains("-funkeln")
    /// `-bewegung-reduziert`: als wäre „Bewegung reduzieren“ in iOS eingeschaltet, für die Sterne und die Einrichtung.
    static let reducesMotion = arguments.contains("-bewegung-reduziert")
    /// `-transparenz-reduziert`: als wäre „Transparenz reduzieren“ eingeschaltet, bisher nur für das Motiv unter dem Bild (`PagePatternLayer`).
    static let reducesTransparency = arguments.contains("-transparenz-reduziert")

    /// `-vortag`: Die App läuft seit gestern, als hätte iOS sie am Vorabend im Hintergrund gestartet.
    static let startsYesterday = arguments.contains("-vortag")

    /// `-mitteilungen-haengen`: Der Mitteilungsdienst von iOS antwortet nie.
    static let blocksNotices = arguments.contains("-mitteilungen-haengen")
    /// `-mitteilungen-abgelehnt` und `-mitteilungen-erlaubt`: Antwort auf die Frage von iOS nach Mitteilungen, ohne dass der Dialog erscheint.
    static let noticeAnswer: Bool? = arguments.contains("-mitteilungen-abgelehnt") ? false : arguments.contains("-mitteilungen-erlaubt") ? true : nil

    /// `-laeuft-ab`: Die App gilt als selbst installiert und läuft in fünf Tagen ab.
    static let expiresSoon = arguments.contains("-laeuft-ab")

    /// `-weckerprobe <zustand>`: ersetzt die Wecker des Systems, siehe `WeckerProbe`.
    static let alarmProbe: String? = {
        guard let i = arguments.firstIndex(of: "-weckerprobe"), arguments.indices.contains(i + 1) else { return nil }
        return arguments[i + 1]
    }()
    /// Die Plandatei ist beim Start beschädigt.
    static let breaksPlans = arguments.contains("-plaene-defekt")
    /// `-alter-demo-modus`: Vor dem Update war der frühere Demo-Modus eingeschaltet.
    static let hadDemoMode = arguments.contains("-alter-demo-modus")
    /// `-kalender <fall>`: was im nachgestellten Kalender steht, siehe `NachgestellterKalender`.
    static let calendarSample: String? = {
        guard let i = arguments.firstIndex(of: "-kalender"), arguments.indices.contains(i + 1) else { return nil }
        return arguments[i + 1]
    }()
    /// `-zyklus` oder eine Zyklus-Ansicht: Zykluskalender eingeschaltet.
    static let hasCycle = arguments.contains("-zyklus") || current.map { [.zyklus, .zyklusEintrag, .zyklusEinstellungen, .zyklusFaelle, .zyklusLadefehler].contains($0) } == true

    /// Für die Kanarienprobe: Die Uhr der Beispieldaten läuft ab 19 Uhr mit. Steht sie nicht, unterscheiden sich zwei Texte schon durch die Uhrzeit.
    @MainActor static var fixedClock: Date?

    /// Für die Kanarienprobe: Blutdruck und Blutzucker aller Beispieltage auffällig (`true`) oder nicht gemessen (`false`).
    @MainActor static var blood: Bool?

    /// Die Körperwerte nimmt `markBlood` heraus.
    @MainActor static func keepOnlyWatch(_ data: inout UserData) {
        guard hasOnlyWatch, data.isDemo else { return }
        data.change(\.journal) { $0 = [] }
        if arguments.contains("-ohne-antworten") { data.change(\.profile) { $0.lifestyle = nil } }
        data.change(\.labResults) { $0 = [] }
        data.change(\.bodyResults) { $0 = [] }
    }

    /// `-probedokument`: Unter „Dokument hinzufügen“ steht ein selbst gezeichnetes PDF, die Auswahl von iOS lässt sich im Test nicht sicher bedienen.
    static let addsSampleDocument = arguments.contains("-probedokument")

    /// `-dokument-ohne-eintrag`: Beim Start liegt eine Dokumentdatei da, die in keiner Liste steht, wie nach einem Abbruch.
    static let losesDocumentEntry = arguments.contains("-dokument-ohne-eintrag")

    /// `-konfetti-steht`: Das Konfetti nach der Enthüllung bleibt mitten im Flug stehen, sonst wäre es auf keinem Bild.
    static let holdsConfetti = arguments.contains("-konfetti-steht")

    /// `-neue-woche`: Die aktuelle Rechnung des biologischen Alters ist noch verdeckt.
    @MainActor static func coverAge(_ data: inout UserData) {
        if data.isDemo, arguments.contains("-neue-woche") { data.change(\.profile) { $0.seenAgeWeek = nil } }
    }

    @MainActor static func markBlood(_ records: inout [DayKey: DayRecord]) {
        if hasOnlyWatch { for day in records.keys { records[day]?.bodyFat = nil; records[day]?.leanMassKg = nil } }
        guard let isMarked = blood else { return }
        for day in records.keys { records[day]?.markBlood(isMarked) }
    }

    /// `-ohne-hrv`: Die letzte Nacht der Beispieldaten hat keine HRV.
    @MainActor static func dropVariability(_ records: inout [DayKey: DayRecord]) {
        if arguments.contains("-ohne-hrv"), let last = records.keys.max() { records[last]?.dropVariability() }
    }
    /// `-ringfall wenige|leer|training|dauer|nacht|frueher|ohneanstrengung`: Die Beispieldaten ergeben geschätzte oder leere Ringe.
    enum RingCase: String {
        /// Drei Nächte: Die Erholung ist geschätzt.
        case wenige
        /// Apple Health hat noch nichts geliefert.
        case leer
        /// Kein Apple Health, heute ein Training mit Anstrengung.
        case training
        /// Die Quelle nennt heute nur die Schlafdauer.
        case dauer
        /// Kurz nach Mitternacht: frühere Tage haben Werte, heute noch nichts.
        case nacht
        /// Kein Apple Health, das letzte Training ist zwei Tage her.
        case frueher
        /// Kein Apple Health, heute ein Training ohne Puls und Anstrengung.
        case ohneanstrengung

        var lacksHealth: Bool { [.training, .frueher, .ohneanstrengung].contains(self) }

        func shape(_ records: inout [DayKey: DayRecord]) {
            guard let last = records.keys.max() else { return }
            switch self {
            case .wenige: records = records.filter { $0.key > last.adding(-3) }
            case .leer: records = [:]
            case .nacht: records[last] = nil
            case .training, .frueher, .ohneanstrengung:
                let day = self == .frueher ? last.adding(-2) : last
                var only = DayRecord(day: day)
                let start = day.start().addingTimeInterval(8 * 3600)
                only.workouts = [Workout(kind: .running, start: start, end: start.addingTimeInterval(45 * 60), heartRate: [], effort: self == .ohneanstrengung ? nil : 6, isManual: true)]
                records = [day: only]
            case .dauer:
                guard let night = records[last]?.sleep else { return }
                records[last]?.sleep = SleepSession(segments: [SleepSegment(start: night.start, end: night.end, stage: .asleep)])
            }
        }
    }
    static let ringCase: RingCase? = {
        guard let i = arguments.firstIndex(of: "-ringfall"), arguments.indices.contains(i + 1) else { return nil }
        return RingCase(rawValue: arguments[i + 1])
    }()
    /// `-hoechstpuls`: zwei gemerkte Höchstwerte aus älteren Trainings.
    static let pulsePeaks: [PulsePeak]? = arguments.contains("-hoechstpuls") ? [204.0, 199].enumerated().map { index, bpm in
        PulsePeak(id: UUID(), date: DayKey.today.adding(-80 - 7 * index).start().addingTimeInterval(18 * 3600), bpm: bpm)
    } : nil

    var section: AppRouter.Section? {
        switch self { case .heute: .heute; case .tagebuch: .tagebuch; case .training: .training; case .koerper: .koerper; default: nil }
    }

    @MainActor @ViewBuilder func view(_ model: AppModel) -> some View {
        switch self {
        case .start: StartView()
        case .startEnde: StartView(step: .finish)
        case .startZiele: StartView(step: .goals)
        case .assistent: AssistentView()
        case .gespraech: GespraechBeispiel()
        case .gespraechsprobe: Gespraechsprobe()
        case .recherche: RechercheBeispiel()
        case .assistentAktion: AssistentView().task(id: model.phase == .ready) { if model.phase == .ready { await Gespraeche.shared.current.showEntryWithNote(model) } }
        case .einstellungen: EinstellungenView()
        case .zyklusEintrag: ZyklusEintragBlatt(day: .today)
        case .essen: EssenEintragenView(day: .today)
        case .nachtragen: TrainingEintragenView()
        case .planBearbeiten: if let plan = model.data.plans.first { PlanEditor(plan: plan, isNew: false) }
        case .routineBearbeiten: if let routine = model.data.routines.first { RoutineEditor(routine: routine) }
        case .uebungen: UebungsAuswahl(title: "Übungen", allowsMany: true) { _ in }
        case .verwalten: TagebuchVerwaltenView()
        case .menge: if let tag = model.data.tags.first(where: { $0.id == "alcohol" }) { TagebuchMengeSheet(tag: tag, day: .today) }
        case .lebensmittel: EssenEigenesView(name: "Linsensuppe") { _ in }
        case .ziele: ErnaehrungZieleSheet()
        case .mahlzeit: if let meal = model.data.meals.last { ErnaehrungMengeAendern(meal: meal, entry: model.report(DayKey(meal.date))?.nutrition?.entries[meal.id]) { _ in } }
        case .gericht: if let recipe = model.data.recipes.first { EssenGerichtView(recipe: recipe) { _ in } }
        case .schaetzung: EssenSchaetzungView(day: .today) { _ in }
        case .scheiben: ScheibenRechner(weight: 92.5)
        case .barcode: EssenBarcodeView { _ in }
        case .einrichtung: ClaudeEinrichtung()
        case .schaetzungOhneWerte: KanarienSchaetzung(isMarked: false)
        case .schaetzungMitWerten: KanarienSchaetzung(isMarked: true)
        case .weckerStellen: WeckerStellenSheet()
        case .schlafziel: SchlafzielBlatt()
        case .seitenfolge: Seitenfolge()
        case .laborEintrag: LaborEintragView()
        case .koerperwertEintrag: KoerperwertEintrag()
        case .kanarie: KanarienView()
        case .fotospuren: FotospurenView()
        case .fotomappe: FotomappeProbe()
        case .kalenderZustimmung: KalenderZustimmung {}
        case .kalenderEcht: KalenderEchtprobe()
        default: NavigationStack(path: .constant([self])) { Color.clear.navigationDestination(for: Pruefansicht.self) { $0.detail(model) } }.environment(TrainingAblauf())
        }
    }

    @MainActor @ViewBuilder private func detail(_ model: AppModel) -> some View {
        switch self {
        case .bausteine: BausteineProbe()
        case .platzhalter: PlatzhalterProbe()
        case .uebersichtKarten: UebersichtProbe()
        case .schlaf: SchlafView()
        case .erholung: ErholungView()
        case .belastung: BelastungView()
        case .stress: StressView()
        case .energie: EnergieView()
        case .vitalwerte: VitalwerteView()
        case .hrvMessung: HRVMessungView()
        case .hrvMessnacht: MessnachtBeispiel()
        case .hrvEineMessung: MessnachtBeispiel(isUncertain: true)
        case .ernaehrung: ErnaehrungView()
        case .einblicke: EinblickeView()
        case .verlauf: VerlaufView(metric: .hrv)
        // Kleine Spanne: Jede Linie der Achse braucht eine andere Zahl.
        case .verlaufGewicht: VerlaufView(metric: .weight)
        case .koerperwerte: KoerperwerteView()
        case .trainingsdetail:
            if let workout = model.allWorkouts.first(where: { !$0.heartRate.isEmpty }) { TrainingDetailView(workout: workout) } else { Text.ganz("kein Training mit Puls") }
        case .plaene: PlaeneView()
        case .plan: if let plan = model.data.plans.first { PlanDetailView(planID: plan.id) }
        case .vorlage: if let plan = StarterPlans.all(start: .today).first { PlanVorlageView(template: plan) }
        case .routinen: RoutinenView()
        case .uebung: if let id = model.data.routines.first?.blocks.first?.exerciseID { UebungDetailView(exerciseID: id) }
        case .eigeneUebung: EigeneUebungView { _ in }
        case .katalog: UebungenView()
        case .puls: PulsView()
        case .altersverlauf: if let report = model.output.bioAge { AltersVerlaufView(report: report) }
        case .wecker: WeckerView()
        case .zyklus: ZyklusView()
        case .zyklusEinstellungen, .zyklusWillkommen: ZyklusEinstellungenView()
        case .zyklusLadefehler: ZyklusView().task { model.cycle.show(problem: "Die Zyklusdaten aus Apple Health ließen sich nicht lesen.") }
        case .zyklusFaelle: ZyklusFaelle()
        case .zyklusMehr: ZyklusFaelle.Weitere()
        case .muskeln: if let report = model.output.strength { TrainingMuskelnView(report: report) }
        case .gemischt: BiomarkerGruppeView(group: .sleep, markers: Self.mixed(model.output.bioAge?.markers ?? []))
        case .marker: if let marker = model.output.bioAge?.markers.first(where: \.isMeasured) { MarkerDetailView(marker: marker) }
        case .labor: LaborwerteView()
        case .dokumente: DokumenteView()
        case .dokument: if let document = model.data.documents.first { DokumentView(id: document.id) }
        case .laborwert: LaborWertView("ldl")
        case .laborwechsel: LaborWertView("ferritin")
        case .blutalter: BlutalterView()
        case .coach: CoachEinstellungenView()
        case .eigeneKI: EigeneKIView()
        case .aenderungen: AenderungenView()
        case .gespraeche: GespraecheBeispiel()
        case .gespraecheLeer: GespraecheView { _ in }
        case .gespraecheVoll: GespraecheBeispiel(isNearlyFull: true)
        case .checkIns, .checkInsLeer: CheckInsView()
        case .gespraecheCheckIns: GespraecheBeispiel(hasRuns: true)
        case .gespraecheUnlesbar: GespraecheBeispiel(hasUnreadable: true)
        case .gedaechtnisAus: GedaechtnisBeispiel()
        case .gedaechtnisVoll: GedaechtnisBeispiel(isFull: true)
        case .diagramme: DiagrammBeispiele()
        case .textLeer, .textOhneClaude, .textAus: GedaechtnisImport()
        case .textLang: GedaechtnisImport(text: String(repeating: "Du läufst gern am See entlang.\n", count: 260))
        case .gedaechtnis: GedaechtnisBeispiel()
        case .gedaechtnisLeer: GedaechtnisView()
        case .persoenlichkeit: PersoenlichkeitView()
        case .aenderungenVoll: AenderungenBeispiel()
        case .laborlang: LaborWertView("crp")
        case .laborpunkt: LaborWertView("ferritin", preselects: true)
        case .kalender: KalenderView()
        case .laborgeburt: BlutalterView().task { model.update(\.profile) { $0.birthDate = nil } }
        default: EmptyView()
        }
    }

    /// Ein Bereich mit allen vier Ringfarben. In den Beispieldaten kommt er nicht vor.
    private static func mixed(_ markers: [BioAgeReport.Marker]) -> [BioAgeReport.Marker] {
        zip(markers, [-0.8, -0.4, 0.6, 0, 0]).enumerated().map { index, pair in
            var marker = pair.0; marker.years = pair.1; marker.isMeasured = index < 4; return marker
        }
    }
}
#endif
