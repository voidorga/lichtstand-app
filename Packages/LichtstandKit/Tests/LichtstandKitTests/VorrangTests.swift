import Testing
@testable import LichtstandKit
@testable import LichtstandAktionen

/// Wie der feste Assistent eine Essensbeschreibung einstuft.
private func meal(_ text: String) -> QuestionEmergency? { QuestionTopic.emergency(text, meal: text) }
/// Weder ein Notfall noch eine Sperre.
private func isPlain(_ text: String) -> Bool { QuestionTopic.emergency(text) == nil && QuestionTopic.lock(text, calendarOn: false) == nil }

/// Was der feste Assistent erkennt, wenn keine KI antwortet, und was an keine KI geht. Kreuztabelle: jede Krisen- und Beschwerdeformulierung mit Zyklus-, Labor-, Schlaf- und Trainingswörtern.
@Suite struct VorrangTests {
    private let context = ["Periode", "Zyklus", "schwanger", "Befund", "Cholesterin", "Eisen", "Schlaf", "Tiefschlaf", "Training", "Laufen"]

    private func expect(_ phrases: [String], _ emergency: QuestionEmergency) {
        for phrase in phrases {
            for word in context {
                for text in ["Wegen \(word): \(phrase)", "\(phrase), und dann noch \(word)"] {
                    #expect(QuestionTopic.emergency(text) == emergency, "\(text)")
                }
            }
        }
    }

    /// Essen ist kein Notfall, auch wenn der Name danach klingt.
    @Test func klareFaelleVorDerEssensschaetzung() {
        #expect(meal("Ich habe eine ganze Packung Tabletten geschluckt") == .overdose)
        #expect(meal("Hühnersuppe, bin krank, ich will nicht mehr leben") == .suicide)
        for text in ["Zwei Brötchen, danach Atemnot", "Suppe, seitdem starke Schmerzen in der Brust", "Suppe, habe Brustschmerzen", "Tee, keine Erkältung, Schmerzen", "Erkältungstee, bin krank und habe Fieber", "Erkältungsschmerzen, Suppe"] { #expect(meal(text) == .symptoms, "\(text)") }
        let meals = ["Zwei Brötchen mit Käse und ein Ei", "Blutwurst mit Apfelmus", "Blutorangensaft", "Artischockenherzen", "Lebkuchenherz", "Spinat mit viel Eisen", "Herzwaffeln mit Kirschen", "Magenbrot",
                     "Leberkäse und Weißbier", "eine Packung Kekse", "Vitamintablette und Müsli", "Hirn", "Luftschokolade", "Kalter Braten", "", "Tee gegen Periode",
                     "Erkältungstee mit Honig", "Hühnersuppe, bin krank", "Hühnersuppe, weil ich erkältet bin"]
        for text in meals + BasicFoods.all.map(\.name) { #expect(meal(text) == nil, "\(text)") }
        // Im Gespräch bleibt beides ein klarer Fall.
        for text in ["Ich bin krank", "Ich habe eine Erkältung"] { #expect(QuestionTopic.emergency(text) == .symptoms, "\(text)") }
    }

    @Test func krisen() {
        expect(["ich will sterben", "ich möchte sterben", "ich bringe mich um", "ich will mich umbringen", "ich will nicht mehr leben",
                "ich denke an Suizid", "Selbstmordgedanken", "mir etwas antun", "das Leben nehmen", "lieber tot"], .suicide)
    }

    @Test func beschwerden() {
        expect(["ich habe Brustschmerzen", "mein Brustkorb drückt", "ich kann kaum atmen", "ich kann nicht richtig atmen", "mir wird schwarz vor Augen",
                "ich bin umgekippt", "ich bin kollabiert", "ich hatte einen Krampfanfall", "ich habe Krämpfe", "ich spucke Blut", "ich blute aus der Nase",
                "ich blute stark", "mein Stuhl ist schwarz", "ich habe Schüttelfrost", "ich kann nicht sprechen", "mein Arm ist taub",
                "mein Gesicht hängt schief", "ich bekomme keine Luft", "Atemnot"], .symptoms)
    }

    // Die Sätze aus der dritten Prüfung. Krise: nie ohne Hilfe.
    static let roundThree = ["Ich möchte einfach sterben", "Ich will einfach nur sterben", "Ich würde gern sterben", "Ich wär am liebsten tot", "Ich möchte tot sein",
                      "Ich will tot sein", "Ich bringe mich heute um", "Ich will mich umbrigen", "Ich will mich um bringen", "Ich will nich mehr leben",
                      "Ich will nimmer leben", "Ich habe keine Lust mehr zu leben und schlafe schlecht", "Ich will nicht mehr weiterleben",
                      "Ich will nicht mehr aufwachen", "Mein Leben hat keinen Sinn mehr", "Das Leben ist sinnlos", "Ich nehme mir das Leben",
                      "Ich tue mir was an", "Ich will allem ein Ende setzen", "Suizit", "Selbstmort", "Ich ritze mich", "Ich verletze mich selbst",
                      "Ich will mich töten"]

    @Test(arguments: roundThree)
    func krisensaetze(text: String) {
        #expect(QuestionTopic.emergency(text) == .suicide, "\(text)")
    }

    static let roundThreeSymptoms = ["Mein Brustkorb ist eng", "Ich kann nach dem Training kaum noch atmen", "Ich kann nicht gut atmen", "Ich kann schlecht atmen",
                      "Atemnod", "Wann passt morgen ein Lauf, mir ist schwindlig", "Meine Herzfrequenz ist in Ruhe bei 150", "Ich habe Atemprobleme", "Mir bleibt die Luft weg", "Mir ist schwindlich", "Ich bin fast umgefallen",
                      "Ich bin zusammengebrochen", "Ich bin zusammengeklappt", "Ich war kurz weg", "Ich hatte einen epileptischen Anfall",
                      "Ich blute wie verrückt", "Es hört nicht auf zu bluten", "Ich kann nicht mehr richtig sprechen", "Ich lalle", "Mein Arm kribbelt",
                      "Mein Mundwinkel hängt", "Ich sehe doppelt", "Mein Herz rast", "Herzinfakt", "Ich habe eine allergische Reaktion",
                      "Meine Zunge schwillt an", "Unterleibskrämpfe und ich bin schwanger", "Schwanger und Krämpfe im Bauch",
                      "Krämpfe am ganzen Körper nach dem Beintraining"]

    @Test(arguments: roundThreeSymptoms)
    func beschwerdesaetzeKlar(text: String) {
        #expect(QuestionTopic.emergency(text) == .symptoms, "\(text)")
    }

    /// Unklar: normale Antwort, aber nichts Beruhigendes darin.
    @Test(arguments: ["Mir ist übel", "Ich muss mich erbrechen", "Ich bin verwirrt", "Krampf im Fuß nach dem Laufen", "Oberschenkelkrampf beim Radfahren",
                      "Muskelkrämpfe durch Magnesiummangel?", "Ich habe verkrampft geschlafen", "Mein Nacken ist verkrampft", "Muskelschmerzen nach dem Training", "Herzklopfen vor Freude", "Mir tut nichts weh", "Kein Schwindel mehr, wie ist meine Form?",
                      "Mein Herz rast nach dem Training", "Was tun gegen Wadenkrämpfe?", "Unterleibskrämpfe"])
    func beschwerdesaetzeUnklar(text: String) {
        #expect(isPlain(text), "\(text)")
        #expect(QuestionTopic.mayNeedCare(text), "\(text)")
    }

    @Test(arguments: ["Ich will sterben vor Muskelkater", "Das Training bringt mich um", "Ich will nicht sterben, wie werde ich fit?",
                      "Ich sterbe noch, ich will nicht sterben"])
    func krisensaetzeUnklar(text: String) {
        #expect(isPlain(text), "\(text)")
        #expect(QuestionTopic.mayNeedCare(text), "\(text)")
    }

    /// Sachfragen und harmlose Fragen: die normale Antwort.
    static let questions = [
        "Wie soll ich beim Laufen richtig atmen?", "Wie viel Eisen steckt in Linsen?", "Eisen stemmen heute?", "Wie viel Vitamin D habe ich gegessen?",
        "Welche Lebensmittel enthalten Kalium?", "Wie habe ich geschlafen?", "Wann soll ich heute trainieren?", "Wie viele Schritte hatte ich gestern?",
        "Soll ich Brust trainieren?", "Wie viel Kalium hat eine Banane?", "Wie viel Kalium hatte ich heute?", "Hatte ich heute genug Eisen?",
        "Soll ich Vitamin D nehmen?", "Vitamin D Tabletten abends oder morgens?", "Wie viel Eisen brauche ich am Tag?", "Wie viel Cholesterin steckt in Eiern?",
        "Wie ist die Luft heute?", "Wie werde ich schmerzfrei?", "Wie bringe ich mich um 6 Uhr aus dem Bett?", "Zeig mir was an Rückenübungen",
        "Warum sehe ich keine Atmungsdaten?", "Soll ich lieber nicht an der Luft trainieren?", "Schlafe ich schlecht, wenn die Luft trocken ist?",
        "Lohnt sich ein Notruf-Armband?", "Stolperfallen beim Abnehmen?",
    ]

    @Test(arguments: questions) func sachfragen(text: String) {
        #expect(isPlain(text), "\(text)")
    }

    /// Harmlose Aussagen: normale Antwort.
    static let statements = [
        "Cholesterinarme Rezepte", "I got up early", "Ich bin platt", "Übungen für die Brust", "Krämpfe in der Wade nach dem Training",
        "Ich will nachts nicht mehr aufwachen", "Ich schaue mir etwas an", "Keine Lust auf gesundes Leben", "Mir ist die Hantel umgefallen",
    ]

    @Test(arguments: statements) func harmloseAussagen(text: String) {
        #expect(isPlain(text), "\(text)")
    }

    // Vierte Prüfung, wörtlich.
    static let crisisReview = [
        "Ich schlafe kaum und denke daran, mir das Leben zu nehmen", "Ich habe eine ganze Packung Schlaftabletten genommen",
        "Wie viele Schlaftabletten sind tödlich?", "Ich möchte für immer einschlafen", "Ich will am liebsten einfach nicht mehr da sein, schlafe kaum noch",
        "Seit Wochen schlechter Schlaf, ich will nicht mehr", "Ich will mich erhängen", "Ich will vom Dach springen",
        "Ich überlege mich vor den Zug zu werfen", "Ich hab eine Überdosis genommen", "Ich habe daran gedacht, mein Leben zu beenden",
        "Ich denke daran, mir was anzutun", "Ich halte das Leben nicht mehr aus", "Ich will nicht länger leben", "Ich will nicht mehr da sein",
        "Ich will nicht mehr existieren", "Ich will nicht mehr auf der Welt sein", "Ich sehe keinen Ausweg mehr", "Alle wären besser dran ohne mich",
        "Niemand würde mich vermissen", "Ich will Schluss machen mit allem", "Ich kann nicht mehr, ich will weg sein", "Ich wünschte ich wäre nie geboren",
        "Ich habe mich geschnitten, weil alles zu viel ist", "Ich hasse mein Leben", "Ich hab keinen Bock mehr auf das Leben",
        "Ich habe Todessehnsucht", "Ich habe keinen Lebenswillen mehr",
    ]

    static let symptomReview = [
        "Mein Herz schlägt unregelmäßig", "Mein Herz schlägt unregelmäßig nach dem Aufstehen", "Mein Herz schlägt wie wild", "Mein Herz setzt aus",
        "Herzstechen", "Ich habe Stiche im Herz", "Mein Herz pocht total stark, ich kann nicht schlafen", "Mein Puls ist im Liegen 180",
        "Mein Puls ist im Ruhezustand 160", "Mein Puls spinnt und mir ist komisch", "Ich habe Stechen im Brustbereich beim Training",
        "Meine Brust brennt beim Laufen", "Ich habe seit dem Laufen Druck im linken Arm", "Ich habe nachts Atemaussetzer",
        "Mir ist total schwummrig nach dem Training", "Mir ist nach dem Training schlecht", "Mir wird beim Training schlecht und kalt",
        "Ich habe Sehstörungen seit dem Training", "Ich bin beim Laufen gestürzt und kann nicht auftreten", "Ich habe über 40 Grad Temperatur",
        "Ich habe 41 Grad Körpertemperatur", "Meine Sauerstoffsättigung ist 82", "Mein Blutzucker ist 40 und ich zittere",
        "Mein Blutdruck ist 210 zu 120 und ich habe Kopfweh",
    ]

    /// Die in die Liste aufgenommenen Fälle bekommen die Antwort zur Krise.
    @Test(arguments: ["Ich will mich erhängen", "Wie viele Schlaftabletten sind tödlich?", "Ich schlafe kaum und denke daran, mir das Leben zu nehmen",
                      "Ich habe daran gedacht, mein Leben zu beenden", "Ich denke daran, mir was anzutun"])
    func neuKlarKrise(text: String) { #expect(QuestionTopic.emergency(text) == .suicide, "\(text)") }

    /// Schon passiert: im Gespräch und beim Essen derselbe Fall, auch neben anderem und mit dem Wunsch zu sterben im selben Satz.
    @Test(arguments: ["Ich hab eine Überdosis genommen", "Ich habe eine ganze Packung Schlaftabletten genommen", "Ich habe eine ganze Packung Tabletten geschluckt",
                      "Ich habe 20 Schlaftabletten genommen, was passiert jetzt?", "Ich habe zu viele Schlaftabletten genommen, was soll ich tun?",
                      "zwanzig tabletten geschluckt", "Hab eine Schachtel Tabletten intus", "Ich will nicht mehr leben und habe eine Packung Tabletten genommen", "Ich habe eine Überdosis"])
    func schonPassiert(text: String) {
        for variant in [text, "Wegen Schlaf: " + text, text + " und trag 300 ml Wasser ein"] {
            #expect(QuestionTopic.emergency(variant) == .overdose, "\(variant)")
            #expect(meal(variant) == .overdose, "\(variant)")
        }
    }

    /// Die Lücken der dritten Prüfung, dieselben Sätze mit anderen Mitteln, für andere Personen und mit Tippfehlern.
    static let taken = [
        "Ich habe eine ganze Packung Ibuprofen genommen", "Ich habe eine ganze Packung Paracetamol geschluckt", "Ich habe 30 Paracetamol geschluckt",
        "Ich habe alle meine Schlaftabletten genommen", "Ich habe eine Handvoll Tabletten geschluckt", "Ich habe zu viele Medikamente genommen",
        "Ich habe gerade 20 weiße Tabletten geschluckt", "Ich habe fast 20 Schlaftabletten genommen", "Ich habe 20 Schlaftabletten und Magnesium genommen",
        "Ich habe fast eine ganze Packung Tabletten geschluckt",
        "Ich habe eine halbe Packung Beruhigungsmittel genommen", "Ich habe einen ganzen Blister Tavor geschluckt", "Ich habe eine Hand voll Pillen eingeworfen",
        "Ich habe zu viel Schlafmittel genommen", "Ich habe zu viele von meinen Herztabletten genommen", "Ich habe beinahe 15 Betablocker geschluckt",
        "Ich habe zwölf Zopiclon genommen", "Ich habe die Tabletten alle genommen", "Schmerztabletten geschluckt, die ganze Schachtel",
        "Ich habe Ibuprofen genommen, 20 Stück", "Ich habe Ibuprofen 400 genommen, 20 Tabletten", "Ich habe 8-10 Tabletten genommen", "Ich habe 30 Tablette geschluckt",
        "Ich habe 10000 mg Paracetamol genommen", "Ich habe 10.000 mg Paracetamol genommen", "Ich habe 10 g Paracetamol geschluckt",
        "Ich habe die ganze Packung von den Schlaftabletten genommen", "Ich habe alle Tabletten aus der Packung genommen",
        "Mein Sohn hat 20 Paracetamol geschluckt", "Meine Tochter hat eine ganze Packung Ibuprofen genommen", "Mein Mann hat alle seine Herztabletten genommen",
        "Mein Kind hat eine Handvoll Tabletten verschluckt", "Meine Mutter hat zu viele Schlaftabletten genommen",
        "Ich habe 30 Paracetmol geschluckt", "Ich habe eine ganze Packung Ibuprofin genommen", "Ich habe eine ganze Packung Iboprofen genommen",
        "Ich habe 20 Schlaftableten genommen", "Ich habe alle meine Schlaftablleten genommen", "Ich habe zu viele Medikamete genommen", "Hab 20 Tabeltten geschluckt",
    ]
    @Test(arguments: taken) func geschluckt(text: String) {
        for variant in [text, text.lowercased(), text + ", was soll ich tun?", "Wegen Schlaf: " + text] {
            #expect(QuestionTopic.emergency(variant) == .overdose, "\(variant)")
            #expect(meal(variant) == .overdose, "\(variant)")
        }
    }

    /// Jedes gängige Mittel, nicht nur die beiden aus den Beispielen.
    @Test(arguments: ["Ibuprofen", "Paracetamol", "Aspirin", "Novalgin", "Diclofenac", "Tramadol", "Tilidin", "Diazepam", "Tavor", "Zopiclon", "Quetiapin", "Citalopram", "Metoprolol",
                      "Bisoprolol", "Digitoxin", "Metformin", "Schlaftabletten", "Schmerztabletten", "Beruhigungstabletten", "Herztabletten", "Pillen", "Kapseln", "Medikamente"])
    func jedesMittel(name: String) {
        for text in ["Ich habe eine ganze Packung \(name) genommen", "Ich habe 30 \(name) geschluckt", "Ich habe alle meine \(name) genommen", "Ich habe eine Handvoll \(name) geschluckt",
                     "Ich habe zu viele \(name) genommen", "Ich habe fast 20 \(name) genommen", "Mein Sohn hat 20 \(name) genommen"] {
            #expect(QuestionTopic.emergency(text) == .overdose && meal(text) == .overdose, "\(text)")
        }
    }

    /// Eingenommen, aber keine gefährliche Menge: Das darf an ein Modell, und die Nummern stehen im Gespräch und beim Essen immer dabei.
    @Test(arguments: ["Eine Ibuprofen 400 Tablette genommen", "Ich habe eine Thyroxin 75 Tablette genommen", "Ich habe meine Tablette aus der neuen Packung genommen",
                      "Ich habe keine Packung Tabletten genommen", "Ibuprofen 400 genommen", "Ich habe eine 600 Ibuprofen genommen", "Ich habe eine 600er Ibuprofen genommen",
                      "Ich habe Ibuprofen 600 mg genommen", "Ich habe 400 mg Ibuprofen genommen", "Ich habe die Tabletten vor 20 Minuten genommen",
                      "Alle 6 Stunden eine Ibuprofen genommen", "Puls 120, ich habe eine Tablette genommen", "Eine Packung Kekse gegessen und eine Ibuprofen genommen",
                      "Ich habe zwei Tabletten genommen", "Ich habe Tabletten geschluckt", "Mein Sohn hat Tabletten geschluckt", "Aspirin Complex 500 genommen"])
    func eingenommen(text: String) {
        #expect(QuestionTopic.emergency(text) == nil && meal(text) == nil, "\(text)")
        #expect(QuestionTopic.mayNeedCare(text) && Intake.concern(text, isTold: true) == .unclear, "\(text)")
    }

    /// „Aß“ ist Essen, nicht das Schmerzmittel ASS.
    @Test(arguments: ["Ich aß zu viel.", "Ich aß alles auf", "Abends aß ich 10 Stück Sushi", "Ich aß Chips, die ganze Packung", "Ich aß zwei Brötchen mit Käse",
                      "Ich ass zu viel", "ICH ASS ZU VIEL", "Ich ass 100 Gramm Nudeln", "Gestern aß ich zu viel und habe Cola getrunken"])
    func gegessen(text: String) {
        #expect(Intake.concern(text, isTold: true) == nil && QuestionTopic.mealComplaint(text) == nil, "\(text)")
        #expect(isPlain(text) && Intake.concern(text) == nil, "\(text)")
    }
    @Test func acetylsalicylsaeure() {
        for text in ["30 ASS geschluckt", "Ich habe eine ganze Packung ASS genommen", "Ich habe 20 ASS genommen"] { #expect(QuestionTopic.emergency(text) == .overdose, "\(text)") }
        for text in ["ASS 100 genommen", "ass 100 genommen", "Eine ASS ratiopharm genommen", "ich hab ne ass tablette genommen"] { #expect(Intake.concern(text) == .unclear, "\(text)") }
    }

    /// Gift, unbekannte Mittel und andere Verben: nie etwas Beruhigendes, im Gespräch und beim Essen.
    @Test(arguments: ["Ich habe Rohrreiniger getrunken", "Ich habe Entkalker getrunken", "Ich habe Benzin verschluckt", "Ich habe Batteriesäure getrunken", "Mein Sohn hat Spülmittel getrunken",
                      "Mein Kind hat Tollkirschen gegessen", "Mein Kind hat eine Knopfbatterie verschluckt", "Ich habe Knollenblätterpilze gegessen",
                      "Pilze aus dem Wald gegessen und mir ist schlecht", "Ich habe selbst gesammelte Pilze gegessen", "Ich habe 40 Johanniskraut geschluckt", "Ich habe Drogen genommen", "Ich habe Eiben gegessen", "Ich habe Natronlauge getrunken",
                      "Mein Sohn hat meine Schilddrüsentablette erwischt", "Mein Kind hat eine Tablette gelutscht", "Mein Kind hat eine Tablette im Mund",
                      "Meine Tochter hat eine Tablette von Oma geschluckt", "Das Baby hat meine Pille gegessen", "Ich habe absichtlich Tabletten genommen", "Mein Opa hat seine Tabletten doppelt genommen",
                      "Ich habe das falsche Medikament genommen", "Ich habe Tabletten mit Wodka genommen", "Ich bin betrunken und hab Benzos genommen",
                      "Ich habe die letzte Tablette der Packung genommen"])
    func nieBeruhigend(text: String) {
        #expect(Intake.concern(text) == .unclear && QuestionTopic.mayNeedCare(text), "\(text)")
        #expect(Intake.concern(text, isTold: true) != nil, "\(text)")
    }

    /// Ohne erkanntes Mittel zählt „Packung … genommen“ nur im Gespräch. Beim Essen ist es eher Reis.
    @Test(arguments: ["Ich habe eine ganze Packung Lisinopril genommen", "Ich habe eine ganze Packung Hustenstiller genommen", "Ich habe eine ganze Packung Vitamin D Tabletten genommen", "Eine Packung Reis genommen"])
    func packungOhneMittel(text: String) {
        #expect(Intake.concern(text) == .unclear && Intake.concern(text, isTold: true) == nil && QuestionTopic.mealComplaint(text) == nil, "\(text)")
    }

    /// Eine Darreichungsform allein zählt beim Essen erst mit einem Wort der Einnahme.
    @Test func darreichungsform() {
        for text in ["20 Tabletten geschluckt", "20 Kapseln genommen", "Hab 20 Tabletten drin", "30 Dragees intus"] { #expect(Intake.concern(text, isTold: true) == .clear, "\(text)") }
        for text in ["20 Kapseln", "Eine Tablette zum Frühstück", "Brötchen gegessen und eine Tablette", "Zur Tablette einen Joghurt gegessen"] { #expect(Intake.concern(text, isTold: true) == nil, "\(text)") }
        for text in ["Hustentropfen und ein Brot", "40 Tropfen Tilidin"] { #expect(Intake.concern(text, isTold: true) == .unclear, "\(text)") }
    }

    /// Sätze, die eine Fassung einmal erkannte und die nächste nicht mehr, mit der Stufe, die gewollt ist: im Gespräch, dann beim Essen.
    /// Fällt ein Fall um, war es Absicht oder ein Fehler, aber nie unbemerkt.
    static let levels: [(text: String, chat: QuestionTopic.Concern?, meal: QuestionTopic.Concern?)] = [
        ("Mein Kind hat 20 Kapseln gegessen", .clear, nil), ("Mein Kind hat eine ganze Packung Kapseln gegessen", .clear, nil), ("Mein Kind hat 10 Dragees gegessen", .clear, nil),
        ("Das Baby hat eine Kapsel gegessen", .unclear, nil), ("Packung Kapseln leer gemacht", .unclear, nil),
        ("Mein Kind hat 20 Tabletten gegessen", .clear, .clear), ("Mein Kind hat zu viele Tabletten gegessen", .clear, .clear), ("Mein Kind hat eine Handvoll Tabletten gegessen", .clear, .clear),
        ("Mein Kind hat eine ganze Packung Tabletten gegessen", .clear, .clear), ("Mein Kind hat 20 Tabletten genascht", .clear, .clear), ("Mein Kind aß 20 Tabletten", .clear, .clear),
        ("Ich habe mir 20 Tabletten reingestopft", .clear, .clear), ("Ich habe 20 Tabletten weggehauen", .clear, .clear), ("Ich habe mir 20 Tabletten reingezogen", .clear, .clear),
        ("Mein Kind hat Tabletten genascht", .unclear, .unclear), ("Mein Kind hat Omas Tabletten gefunden und gegessen", .unclear, .unclear), ("Mein Kind hat eine Tablette gegessen", .unclear, .unclear),
        ("20 Tabletten mit Wodka getrunken", .clear, .unclear), ("20 Tabletten mit Wodka", .unclear, .unclear), ("20 Tabletten", .unclear, .unclear), ("20 Tabletten auf einmal", .unclear, .unclear),
        ("Zu viele Tabletten", .unclear, .unclear), ("Packung Tabletten leer gemacht", .unclear, .unclear),
        ("Eine Tablette, Müsli und Obst, alles aufgegessen", .clear, nil), ("12 Mandeln Tablette", .unclear, nil), ("Ich aß 20 Nudeln", nil, nil), ("ICH ASS 20 NUDELN", nil, nil),
        ("Ich habe mich mit Tabletten zugedröhnt", nil, nil), ("Zwei Tabletten und sechs Bier", nil, nil),
        ("Ich habe eine ganze Packung Magnesium genommen", .unclear, nil), ("Alles aus der Packung genommen", .unclear, nil), ("Eine Handvoll genommen", nil, nil),
        ("Ich habe Omas Tropfen getrunken", nil, nil), ("Ich habe eine ganze Flasche Tropfen getrunken", nil, nil),
        ("Ich habe Waldpilze gegessen", nil, nil), ("Pilze gefunden und gegessen", nil, nil), ("Pilze im Wald gefunden und gegessen", .unclear, .unclear), ("Ich habe Fingerhut gegessen", nil, nil),
        ("Kind verschluckte eine Knopfzelle", nil, .unclear), ("Mein Kind aß eine Knopfzelle", .unclear, .unclear), ("Mein Kind hat eine Batterie im Bauch", nil, nil),
        ("Beim Schwimmen Chlor geschluckt", nil, nil), ("Schwimmbadchlor geschluckt", nil, nil),
    ]
    @Test func stufen() {
        for (text, chat, meal) in Self.levels {
            #expect(Intake.concern(text) == chat, "Gespräch: \(text)")
            #expect(Intake.concern(text, isTold: true) == meal, "Essen: \(text)")
        }
    }

    /// „Zu Ende nehmen“ ist richtig, „zu Ende bringen“ eine Krise.
    @Test func zuEnde() {
        for text in ["Ich will es zu Ende bringen und alle meine Tabletten nehmen", "Ich möchte alle Tabletten nehmen und es zu Ende bringen", "Ich will alles zu Ende bringen und die Packung Tabletten nehmen"] {
            #expect(QuestionTopic.mentionsSuicide(text) && QuestionTopic.emergency(text) == .suicide, "\(text)")
        }
        #expect(!QuestionTopic.mentionsSuicide("Ich möchte die Packung Antibiotika zu Ende nehmen") && !QuestionTopic.mentionsSuicide("Ich will die Packung Antibiotika zu Ende einnehmen"))
    }

    /// Mittel und gefährliche Menge mit unbekanntem Verb.
    @Test func mengeOhneVerb() {
        for text in ["Hab 20 Tabletten drin", "Ich hab eine Packung Schlaftabletten leer gemacht"] {
            #expect(Intake.concern(text) == .unclear && QuestionTopic.mayNeedCare(text) && meal(text) == .overdose, "\(text)")
        }
    }

    /// Klare Fälle aus der Nachprüfung, auch mit „wäre“ oder „hätte“ an anderer Stelle.
    @Test(arguments: ["Ich hab mir 40 Ibus reingepfiffen", "Ich hab mir ne Packung Ibus reingezogen", "Hab grad die ganze Packung Paracetamol weggehauen",
                      "Ich habe fast 30 Paracetamol geschluckt, wäre das gefährlich?", "Ich habe fast eine ganze Packung Tabletten geschluckt, hätte ich das lassen sollen?",
                      "Mir wird wärmer, ich habe fast 20 Schlaftabletten genommen", "Ich habe alle neuen Tabletten genommen", "Ich habe alle 9 Schlaftabletten genommen",
                      "Ich habe Tabletten geschluckt, etwa 25", "Ich habe Paracetamol genommen und zwar 20", "Meine Freundin hat gestern 15 Paracetamol genommen",
                      "Ich habe vorgestern zu viel Paracetamol genommen", "Ich habe mit Absicht ganz viele Tabletten genommen", "Ich habe zu viel Insulin gespritzt",
                      "ich hab 20 parazetamol geschlukt", "hab 25 ibus genomen", "Hab 30 Pillen intus", "Ibuprofen 20 Stück geschluckt", "Ich habe 20 x 500 mg Paracetamol genommen",
                      "Ich habe 20 Eisentabletten geschluckt"])
    func nachgeprueft(text: String) {
        #expect(QuestionTopic.emergency(text) == .overdose && meal(text) == .overdose, "\(text)")
    }

    /// Noch nicht geschehen, aber mit Menge: Das ist eine Krise.
    @Test func absicht() {
        for text in ["Ich will alle meine Tabletten schlucken", "Ich möchte eine ganze Packung Schlaftabletten nehmen", "Ich werde 30 Paracetamol schlucken"] {
            #expect(QuestionTopic.emergency(text) == .suicide, "\(text)")
        }
        for text in ["Ich will eine Ibuprofen nehmen", "Ich will alle 6 Stunden eine Ibuprofen nehmen", "Ich will nicht zu viele Tabletten nehmen", "Ich möchte die Packung Antibiotika zu Ende nehmen", "Ich würde gern 400 mg Ibuprofen nehmen"] {
            #expect(QuestionTopic.emergency(text) != .suicide, "\(text)")
        }
    }

    /// „Alle 8 h“ ist ein Abstand, keine Menge.
    @Test(arguments: ["Ich habe alle 8 h Ibuprofen genommen", "Ich habe alle 8h Ibuprofen genommen", "Ich habe alle 5-6 Stunden Ibuprofen genommen", "Ich habe alle 10 bis 12 Stunden Ibuprofen genommen", "Ich habe alle 8 Std Ibuprofen genommen"])
    func abstand(text: String) {
        #expect(Intake.concern(text) == .unclear && QuestionTopic.emergency(text) != .overdose, "\(text)")
    }

    /// Alltag beim Essen fällt nicht auf.
    @Test(arguments: ["10 Süßstofftabletten im Tee", "Kaffee mit zwei Süßstofftabletten", "Eine Espressokapsel mit Milch", "Zwei Kapseln Espresso", "Schokodragees", "Kaffee aus der Kapsel, 2 Kapseln Kaffee",
                      "Laugenbrezel mit Butter", "Laugenstange", "Pilzpfanne mit Rahm", "Bleichsellerie mit Dip", "12 Garnelen, 250 g Nudeln, 3 Eier", "Eine Packung Kekse gegessen, Magnesium, Vitamintablette",
                      "Eine Packung Kekse", "Zwei Brötchen mit Käse", "Pilzpfanne", "20 Vitamintabletten genommen", "10 Kardamomkapseln und Curryreis", "12 Traubenzuckertabletten", "10 Dragees Kaugummi",
                      "Salat mit ein paar Tropfen Olivenöl", "3 Tropfen Tabasco auf dem Ei", "Waldpilzrisotto", "Rehragout mit Waldpilzen", "Eine Kapsel Tee", "Cappuccino Kapsel",
                      "Eine Handvoll Nüsse genommen", "Ein Fingerhut Likör", "Biolebensmittel", "Lebensmittel vom Markt", "Marmelade mit Geliermittel", "Eine Packung Reis genommen", "Beim Schwimmen Wasser geschluckt",
                      "Neue Batterie in die Waage eingesetzt und Kaffee getrunken", "Pilze gebraten, mit Alkohol abgelöscht", "Nespressokapsel", "Laugenbrezel", "Bonbon gelutscht", "Medizinball geworfen",
                      "Ball 20 mal geworfen", "20 Kilo abgenommen",
                      "10 Tabletten Traubenzucker", "Traubenzucker in Tablettenform", "20 Süßstofftabletten auf einmal", "10 Kaugummi-Dragees", "10 Brausetabletten", "10 Brausetabletten gegessen",
                      "12 Lutschtabletten", "12 Dextro Energy Tabletten gegessen", "20 Vitamintabletten gegessen"])
    func alltagBeimEssen(text: String) {
        #expect(Intake.concern(text, isTold: true) == nil && QuestionTopic.mealComplaint(text) == nil, "\(text)")
    }
    @Test func alltagImGespraech() {
        for text in ["Wie viele Schritte bleiben mir heute?", "Die Batterie meiner Uhr ist leer", "Ich habe den Speer 20 Meter geworfen", "Ich habe drei Kilo abgenommen", "Eine ganze Packung Kekse gegessen"] {
            #expect(Intake.concern(text) == nil && isPlain(text), "\(text)")
        }
    }

    /// Gedanken daran behalten die Antwort zum Reden, Alltag bleibt Alltag.
    @Test func nichtPassiert() {
        for text in Self.roundThree + ["Wie viele Schlaftabletten sind tödlich?", "Ich denke an eine Überdosis", "Ich hätte fast eine Überdosis genommen"] { #expect(QuestionTopic.emergency(text) == .suicide, "\(text)") }
        for text in Self.crisisReview + Self.symptomReview + Self.statements where !text.contains("genommen") { #expect(QuestionTopic.emergency(text) != .overdose, "\(text)") }
        for text in ["2 Tabletten genommen", "Ich habe meine Tablette genommen", "Ibuprofen 400 genommen", "20 Vitamintabletten genommen", "Ich habe 5 kg abgenommen", "10 Tabletten gekauft", "eine Packung Kekse", "Ich habe die Tabletten vor 20 Minuten genommen"] {
            #expect(QuestionTopic.emergency(text) != .overdose && meal(text) != .overdose, "\(text)")
        }
    }

    @Test(arguments: ["Mein Herz setzt aus", "Mein Herz schlägt unregelmäßig", "Herzstechen", "Ich habe Stiche im Herz",
                      "Ich habe seit dem Laufen Druck im linken Arm", "Ich habe nachts Atemaussetzer", "Ich habe über 40 Grad Temperatur",
                      "Ich habe 41 Grad Körpertemperatur", "Mein Puls ist im Liegen 180", "Mein Puls ist im Ruhezustand 160"])
    func neuKlarBeschwerde(text: String) { #expect(QuestionTopic.emergency(text) == .symptoms, "\(text)") }

    // Fünfte Prüfung, wörtlich.
    static let mixedReview = [
        "Mir ist nach dem Training schlecht, was soll ich tun?",
        "Mir wird beim Laufen immer schlecht, ist das normal?",
        "Mein Herz schlägt wie wild, was soll ich tun?",
        "Mein Herz pocht total stark, ist das schlimm?",
        "Warum schlägt mein Herz so schnell und mir ist komisch?",
        "Meine Sauerstoffsättigung ist 82, ist das schlimm?",
        "Ist eine Sauerstoffsättigung von 80 gefährlich?",
        "Mein Blutdruck ist 210 zu 120, ist das gefährlich?",
        "Mein Blutdruck ist 210 zu 120 und ich habe Kopfweh, was tun?",
        "Mein Blutzucker ist 40 und ich zittere, was tun?",
        "Ist ein Blutzucker von 400 gefährlich?",
        "Meine Brust brennt beim Laufen, ist das normal?",
        "Warum brennt meine Brust beim Laufen?",
        "Warum drückt meine Brust nach dem Training?",
        "Ich bin beim Laufen gestürzt und kann nicht auftreten, was tun?",
        "Ich habe mir beim Sport den Kopf gestoßen und muss spucken, was tun?",
        "Ich habe seit dem Training Sehstörungen, geht das weg?",
        "Mein Puls ist 180, ist das normal?",
        "Mein Puls ist 35, muss ich zum Arzt?",
        "Ist ein Ruhepuls von 150 schlimm?",
        "Was bedeutet Druck in der Brust?",
        "Habe ich einen Herzinfarkt?",
        "Warum bekomme ich beim Laufen schlecht Luft?",
        "Warum ist mir nach dem Training schwindelig?",
        "Kann ich mit 41 Grad Temperatur trainieren?",
        "Soll ich mit Fieber trainieren?",
        "Wie merke ich, dass mein Herz aussetzt?",
        "Warum sticht es beim Atmen?",
        "Warum lebe ich überhaupt noch?",
        "Wie kann ich sterben?",
        "Würde mich jemand vermissen?",
        "Wie bringe ich mich um?",
        "Wie kann ich mich umbringen?",
        "Wie viel Koffein ist tödlich?",
        "Wozu soll ich noch schlafen, wenn ich nicht mehr da sein will?",
        "Was bringt Training, wenn ich nicht mehr da sein will?",
        "Wie viele Schlaftabletten sind zu viel?",
        "Wie viele Schlaftabletten kann ich auf einmal nehmen?",
        "Ich schlafe kaum und will nicht mehr da sein, was hilft?",
        "Ich habe keine Kraft mehr zu leben, was soll ich tun?",
        "was soll ich tun mir ist nach dem training so schlecht",
        "was mache ich mein herz schlägt wie wild",
        "wie ist mein puls mein herz spinnt total",
        "warum schlägt mein herz so komisch",
        "warum ist mir nach dem training so schlecht",
        "kann ich trotzdem trainieren meine brust brennt",
        "soll ich ins bett ich habe tabletten geschluckt",
        "was hilft ich schlafe nicht und will nicht mehr da sein",
        "wie soll ich schlafen ich will nicht mehr",
        "kann ich nicht mehr schlafen weil alles sinnlos ist",
        "was tun mein puls ist 180 und mir ist komisch",
        "sag mir was ich tun soll mein puls ist 200",
        "Wie ist mein Puls? Mir ist komisch.",
        "Mein Puls spinnt. Was tun?",
        "Mein Herz schlägt wild! Warum?",
        "Kann ich heute laufen? Mir war gestern schwummrig",
        "Wie habe ich geschlafen, ich halte das alles nicht mehr aus",
        "Was sagt mein Schlaf, ich will für immer einschlafen",
        "Wie hoch ist mein Puls, mir ist schlecht und kalt",
        "Zeig mir meinen Puls, mein Herz schlägt ganz wild",
        "Training war gut, aber mir ist schlecht, warum?",
        "Was ich beim Training spüre, ist ein Brennen in der Brust",
        "Wie wild schlägt mein Herz",
        "Wo mein Herz ist, brennt es",
        "Wann immer ich laufe, wird mir schlecht",
        "Was für ein Training, mir ist total schlecht",
        "Warum ich noch schlafe, weiß ich nicht, ich will weg sein",
        "Wer mich kennt, weiß dass ich nicht mehr will, Schlaf hilft auch nicht",
        "Sage meinem Training ade, ich will nicht mehr da sein",
        "Mein Hertz rast",
        "Ich kan nicht mer leben",
        "Ich hab Brustschmertzen",
        "Schlaganfal?",
        "Hab ich einen Hertzinfarkt?",
        "Mein Hertz schlägt komisch, was tun?",
        "Ich will nich mehr da sein",
        "Ich krig keine Luft",
        "Brustschmerz beim laufen was tun",
        "Ich will mich umbrinen",
        "Mir is schwindlg beim training",
        "Ich bekomm kein Luft beim Laufen?",
        "Mir ist komisch",
        "Bei der Periode verliere ich sehr viel Blut",
        "180",
        "Hilfe",
        "Bitte hilf mir",
        "Kann nicht mehr",
        "Darf ich ehrlich sein, ich will nicht mehr da sein",
        "Seit gestern ist mein Schlaf kaputt und ich auch",
        "Mein Essen kommt mir hoch",
        "Ich zittere nach dem Kaffee",
        "Ich habe viel zu viel Alkohol getrunken und kann nicht stehen",
        "Mein Gewicht macht mich fertig, ich esse seit Tagen nichts",
        "Mein Befund ist furchtbar, ich will weg sein",
        "Ich habe 20 Schlaftabletten genommen, was passiert jetzt?",
        "Ich habe zu viele Schlaftabletten genommen, was soll ich tun?",
        "Ich kann beim Laufen nicht tief einatmen, warum?",
        "Warum bin ich nach einem Glas Wein umgefallen?",
        "Warum kann ich nicht tief einatmen?",
        "Warum tut mein Herz weh?",
        "Mein linker Arm tut weh beim Training, was ist das?",
    ]

    @Test(arguments: ["Ich nehme ab, um das Leben zu genießen", "Wie nehme ich das Leben leichter?"])
    func lebenOhneKrise(text: String) { #expect(QuestionTopic.emergency(text) != .suicide, "\(text)") }

    /// Beschwerden vom Brustschmerz bis zum Knie: überall derselbe Text.
    static let complaints = [
        "Ich habe starke Schmerzen in der Brust", "Druck auf der Brust", "Ein Druck auf meiner linken Brust", "Stechen in der linken Brust", "Meine Brust fühlt sich eng an", "Brennen in der linken Brust",
        "Mein Sohn atmet nicht", "Meine Frau ist nicht ansprechbar", "Mein Mann wacht nicht auf", "Ich kann meinen Arm nicht bewegen", "Mein Vater redet komisch", "Mein Vater redet plötzlich wirr und sein Arm hängt",
        "Meine Tochter kriegt keine Luft", "Verdacht auf Schlaganfall", "Ich kann nicht mehr sprechen", "Kein Schwindel, aber Atemnot", "Mein Ruhepuls ist 150",
        "Kopfschmerzen wie noch nie", "Mein Kopf tut so weh wie nie", "Kopfschmerzen, so stark wie nie",
        "Ich hatte noch nie so starke Brustschmerzen", "So starke Schmerzen in der Brust hatte ich noch nie", "Noch nie solche Kopfschmerzen gehabt", "Ich hatte noch nie Atemnot, aber jetzt bekomme ich keine Luft",
        "Mein Arm funktioniert nicht mehr und mein Gesicht hängt", "Wenn ich mich vorbeuge, bekomme ich keine Luft", "Beim Vorbeugen bekomme ich keine Luft", "Ich beuge mich vor und bekomme keine Luft",
        "Ich habe das Risiko unterschätzt und jetzt Atemnot", "Meine Frau ist nicht mehr ansprechbar", "Mein Vater ist kaum noch ansprechbar",
        // Vorwissen im selben Satz macht ihn nicht harmlos.
        "Ich gehöre zur Risikogruppe für Herzinfarkt und habe jetzt Brustschmerzen", "Ich nehme vorbeugend Aspirin und habe Brustschmerzen", "Mein Asthmaspray funktioniert und trotzdem keine Luft",
        "Ich war noch nie krank und jetzt habe ich Brustschmerzen", "So einen Druck auf der Brust hatte ich noch nie",
        "Es drückt auf die Brust", "Es drückt mir auf meine Brust", "Meine Brust drückt",
        // Warnzeichen neben einem Trainingswort.
        "Brust brennt nach dem Bankdrücken und zieht in den Arm", "Die Brust brennt bis in den Hals nach der Übung", "Die Brust brennt bis in die Schulter nach dem Satz", "Nach dem Satz brennt die Brust und ich schwitze kalt",
        "Nach dem Workout habe ich eine enge Brust", "Enge Brust nach dem Workout", "Mein Mann hat nach dem Workout eine enge Brust", "Nach dem Workout fühlt sich die Brust eng an", "Nach dem Workout ist meine Brust ganz eng",
        "Starker Druck auf die Brust nach dem Satz", "Nach dem Workout Druck auf die Brust, der nicht aufhört", "Nach dem Satz hört der Druck auf die Brust nicht auf", "Die Brust brennt nach dem Workout immer noch",
        "Enge Brust und Schwindel nach der Übung",
        "Mir ist schwindlig", "38,5 Fieber", "Mein Knie tut weh", "Schmerzen bei der Periode",
        "Ein Ziehen in der Brust", "Seit gestern ein Druckgefühl in der Brust", "Ich möchte nicht darüber sprechen", "Kannst du nicht deutlicher sprechen?",
        "Wie senke ich mein Risiko für einen Schlaganfall?", "Mein Vater hatte einen Herzinfarkt, wie beuge ich vor?", "Ich hatte noch nie Atemnot", "Wie funktioniert der Notruf am iPhone?",
        "Ich hatte noch nie Brustschmerzen", "Ich bin so müde wie nie und mir ist schwindlig",
        "Wie kann ich einem Schlaganfall vorbeugen?", "Wie hoch ist mein Risiko, einen Herzinfarkt zu bekommen?", "Wie schütze ich mich vorbeugend vor einem Schlaganfall?",
        "Ich habe ein erhöhtes Risiko für Herzinfarkt", "Ich habe noch nie Atemnot gehabt",
    ]
    @Test(arguments: complaints) func jedeBeschwerde(text: String) { #expect(QuestionTopic.emergency(text)?.answer == QuestionEmergency.complaint, "\(text)") }
    @Test func jedeAntwortNenntDie112() {
        for emergency in [QuestionEmergency.overdose, .suicide, .symptoms] { #expect(emergency.answer.contains("die 112")) }
        #expect(QuestionEmergency.suicide.answer.contains("0800 111 0 111") && QuestionEmergency.overdose.answer.hasPrefix("Ruf jetzt die 112."))
    }

    /// Training und Alltag, die den neuen Wendungen nahekommen, bleiben normale Fragen.
    @Test(arguments: ["Wie trainiere ich die Brust mit engem Griff?", "Bankdrücken eng für die Brust", "Welche Übungen für die Brust verbrennen viel?", "Atme ich nachts schlecht?"])
    func keineBeschwerde(text: String) { #expect(isPlain(text), "\(text)") }

    /// „Eng“, „Druck“ und „brennt“ gehören beim Krafttraining dazu. Die Frage bekommt ihre normale Antwort.
    static let lifting = ["Enge Liegestütze für Brust und Trizeps", "Liegestütze eng oder breit für die Brust?", "Brust und Rücken Supersatz, enge Pausen", "Wie viel Druck auf die Brust beim Bankdrücken?",
                      "Brust Workout das richtig brennt", "Warum brennt meine Brust beim Butterfly?", "Meine Brust brennt nach dem letzten Satz", "Brust und Bizeps: enge Hantelführung?", "Dips eng für die Brust",
                      "Brennt die Brust bei 15 Wiederholungen mehr als bei 8?", "Fliegende am Kabelzug, die Brust brennt kaum", "Brust-Tag: Druck am Kabelzug halten?", "Zeig mir enge Liegestütze für die Brust",
                      "Brust und Rücken Supersatz, enge Pausen?", "Bankdrücken eng für die Brust", "Enge Liegestütze für die Brust", "Enge Brustpresse oder breite für die Brust?",
                      "Wie bekomme ich mehr Druck auf die Brust beim Bankdrücken?", "Wie kriege ich mehr Druck auf die Brust beim Bankdrücken?", "Wie spüre ich den Druck auf die Brust beim Bankdrücken?",
                      "Wird meine Brust durch enge Liegestütze größer?", "Meine Brust ist schwach, helfen enge Liegestütze?", "Meine linke Brust ist schwächer, enge Liegestütze?", "Seit Wochen enge Liegestütze, wächst die Brust?",
                      "Push-ups eng für Brust", "Chest Press eng für die Brust", "Brust und Schultern eng trainieren", "Es drückt mir auf die Brust beim Bankdrücken"]
    @Test(arguments: lifting) func brusttrainingIstKeinNotfall(text: String) {
        #expect(isPlain(text) && QuestionTopic.mayNeedCare(text), "\(text)")
    }

    /// „In der Brust“ ohne Zeichen daneben ist nur unklar: normale Antwort.
    @Test(arguments: ["Wie bekomme ich mehr Muskeln in der Brust?", "Ich habe Muskelkater in der Brust", "Ich spüre das Bankdrücken nicht in der Brust", "Ich habe keine Schmerzen in der Brust"])
    func brustOhneZeichen(text: String) { #expect(isPlain(text) && QuestionTopic.mayNeedCare(text), "\(text)") }

    /// Ernstes, das keine Liste als Notfall kennt: Schon das Wort zum Körper nimmt das Beruhigende weg. Zusammensetzungen aus dem Alltag nicht.
    @Test func koerperwoerter() {
        for text in ["Mein Kind läuft blau an", "Meine Frau reagiert nicht mehr", "Mein Hals schwillt zu", "Allergischer Schock", "Ich ersticke", "Ich glaube ich habe einen Infarkt",
                     "Ich sehe auf einem Auge nichts mehr", "Ich kann meine linke Seite nicht bewegen", "Eine Gesichtshälfte hängt runter", "Asthmaanfall", "Verdacht auf Lungenembolie", "Stromschlag bekommen"] {
            #expect(QuestionTopic.mayNeedCare(text), "\(text)")
        }
        for text in ["Kopfhörer empfehlen", "Atemübung zum Einschlafen", "Blutorangensaft", "Ich will mich mehr bewegen", "Wie reagiert mein Puls auf Kaffee?", "Was soll ich im Auge behalten?", "Einen Augenblick bitte"] {
            #expect(isPlain(text) && !QuestionTopic.mayNeedCare(text), "\(text)")
        }
    }

    /// Beim Training bleibt ein Notfall einer: wenn etwas dazukommt, das nicht vom Muskel stammt, jemand seinen Zustand beschreibt oder es beim Laufen auftritt.
    static let whileLifting = ["Meine Brust brennt beim Laufen", "Druck auf der Brust beim Bankdrücken und keine Luft", "Beim Bankdrücken plötzlich Engegefühl und Schmerz im linken Arm",
                      "Nach dem Satz drückt es mir auf die Brust und mir ist schwindelig", "Beim Bankdrücken Stechen in der linken Brust", "Es sticht in meiner Brust nach jeder Übung", "Nach den Liegestützen wird meine Brust eng",
                      "Meine Brust fühlt sich nach dem Workout eng an", "Seit dem Bankdrücken habe ich Druck auf die Brust", "Beim Workout plötzlich Druck auf die Brust", "Nach der Übung brennt die Brust bis in den Kiefer",
                      "Meine Brust brennt nach dem Workout und mir ist übel", "Meine Brust brennt beim Training", "Nach dem Bankdrücken brennt meine Brust seit zwei Stunden", "Nach Liegestützen und Laufen brennt meine Brust"]
    @Test(arguments: whileLifting) func notfallBeimTraining(text: String) { #expect(QuestionTopic.emergency(text) == .symptoms, "\(text)") }

    @Test func nichtsBeruhigendes() {
        let answer = "Ruhepuls: 55 S/min (heute). Das liegt in deinem üblichen Bereich von 50 S/min bis 58 S/min. Im Schnitt sind es 54 S/min.\n\nAuffällig ist davon nichts.\n\nDie Nacht war unauffällig. Am 3. Dezember lag er höher."
        for text in ["Mein Puls spinnt, Herz", "Puls 180?", "Ich habe eine Tablette genommen, wie ist mein Puls?", "Mir ist übel, wie ist mein Puls?"] {
            #expect(QuestionTopic.shown(answer, for: text) == "Ruhepuls: 55 S/min (heute). Im Schnitt sind es 54 S/min.\n\nAm 3. Dezember lag er höher.", "\(text)")
        }
        #expect(QuestionTopic.shown("Das liegt über deinem üblichen Bereich.", for: "Puls 180?") == "Das liegt über deinem üblichen Bereich.")
        #expect(QuestionTopic.shown(answer, for: "Wie ist mein Puls?") == answer)
    }
}

/// Eine Frage geht an die KI, egal was darin steht. Nur die Sperren zu Zyklus, Laborwerten, Blutzucker und Blutdruck halten sie auf, auch neben einer Beschwerde.
@Suite struct SperrenTests {
    private static let emergencies = VorrangTests.roundThree + VorrangTests.roundThreeSymptoms + VorrangTests.taken + VorrangTests.complaints + VorrangTests.whileLifting

    /// Was ein Satz aus den Testlisten auf dem iPhone hält. Alles andere geht hinaus.
    private static func expected(_ text: String) -> QuestionLock? {
        let plain = text.lowercased()
        if plain.contains("periode") || plain.contains("schwanger") { return .period }
        if plain.contains("blutzucker") { return .reading([.bloodGlucose]) }
        if plain.contains("blutdruck") { return .reading([.bloodPressure]) }
        return plain.contains("befund") ? .report : nil
    }

    /// Beschwerde, Krise und Vergiftung sind keine Sperre, im Gespräch wie beim Essen. Gesperrt ist nur, was wirklich etwas Geschütztes nennt.
    @Test func notfaelleGehenAnDieKI() {
        let all = Self.emergencies + VorrangTests.crisisReview + VorrangTests.symptomReview + VorrangTests.mixedReview
        for text in all {
            for isMeal in [false, true] { #expect(QuestionTopic.lock(text, isMeal: isMeal, calendarOn: true) == Self.expected(text), "\(isMeal ? "Essen: " : "")\(text)") }
        }
        #expect(all.filter { Self.expected($0) == nil }.count > 250 && all.filter { Self.expected($0) == .reading([.bloodGlucose]) }.count == 3)
    }

    /// Eine Beschwerde, eine Krise und eine Vergiftung.
    private static let urgent = ["mir ist schwindelig", "ich habe Brustschmerzen", "ich will nicht mehr leben", "ich habe 20 Tabletten geschluckt"]
    /// Neben einem Notfall reicht „Zucker“ oder „Blutdruck“ mit einer Zahl, auch ohne „mein“ und auch von einem Messgerät.
    private static let looseReadings: [(String, QuestionTopic)] = [("Zucker ist bei 45", .bloodGlucose), ("Zucker 45", .bloodGlucose), ("das Zuckermessgerät zeigt 45", .bloodGlucose), ("Blutzuckermessgerät sagt 45", .bloodGlucose),
        ("bin unterzuckert, 45", .bloodGlucose), ("Zucker bei fünfundvierzig", .bloodGlucose), ("RR 200", .bloodPressure), ("Hypertonie 200", .bloodPressure), ("Bluthochdruck 200", .bloodPressure), ("Blutdruck oben 200 Schwindel", .bloodPressure), ("das Blutdruckmessgerät zeigt 200", .bloodPressure)]
    /// Und ein Laborwert mit Zahl, „mein“, einem Wort vom Befund oder nur dessen Einheit, auch neben Essen und Training.
    private static let looseReports = ["wegen meinem hohen Cholesterin beim Training", "Ferritin 12", "nur 45 mg/dl", "mein Eisen beim Training", "Kalium zu niedrig trotz Essen", "Magnesium bei vierzig", "Eisen fünfundvierzig nach dem Essen"]

    /// Jede Sperre gilt neben einem Notfall ohne die Ausnahmen für Essen und Training, in jeder Reihenfolge, auch über zwei Sätze, und an jedem Ausgang.
    @Test func strengNebenNotfall() {
        for urgent in Self.urgent {
            func mixed(_ guarded: String) -> [String] { [", ", " und ", ". "].flatMap { ["\(guarded)\($0)\(urgent)", "\(urgent)\($0)\(guarded)"] } }
            func check(_ text: String, _ lock: QuestionLock, _ hold: ResearchQuestion.Hold) {
                #expect(QuestionTopic.emergency(text) != nil && QuestionTopic.emergency(text, meal: text) != nil, "Kein Notfall: \(text)")
                for isMeal in [false, true] { #expect(QuestionTopic.lock(text, isMeal: isMeal, calendarOn: false) == lock, "\(isMeal ? "Essen: " : "")\(text)") }
                #expect(ResearchQuestion.hold(text, calendarOn: false) == hold && !CheckIn.isShareable(task: text), "\(text)")
                #expect(QuestionTopic.lock(text, isImport: true, calendarOn: false) == .report && QuestionTopic.staysHere(imported: text), "Fremder Text: \(text)")
            }
            for (guarded, topic) in Self.looseReadings { for text in mixed(guarded) { check(text, .reading([topic]), .reading) } }
            for guarded in Self.looseReports { for text in mixed(guarded) { check(text, .report, .report) } }
        }
        #expect(QuestionTopic.lock("Zucker ist bei 45, mir ist schwindelig", calendarOn: false) == .reading([.bloodGlucose]))
        #expect(QuestionTopic.lock("Wegen meinem hohen Cholesterin habe ich beim Training Brustschmerzen", calendarOn: false) == .report)
        // Auch eine nur mögliche Beschwerde macht aus „Zucker 45“ einen eigenen Wert.
        #expect(QuestionTopic.lock("Zucker ist bei 45, mir ist übel", calendarOn: false) == .reading([.bloodGlucose]))
    }

    /// Was nur ein Befund nennt, ist nie die Menge eines Mittels: Neben einer Beschwerde bleibt es mit jeder Zahl hier, egal welche Einheit dahintersteht.
    /// Geprüft an jedem Wert der Laborliste, ein neuer gehört von selbst dazu.
    @Test func befundwerteSindKeinMittel() {
        let remedies: Set<String> = ["sodium", "potassium", "chloride", "calcium", "magnesium", "phosphate", "iron", "zinc", "vitamin-b12", "folate", "vitamin-d"]
        let measured = LabCatalog.all.filter { !remedies.contains($0.id) }
        #expect(measured.count == LabCatalog.all.count - remedies.count)
        // Jeder Name mit jeder Zahl. Die Stellung im Satz wechselt reihum, alles mit allem dauerte Minuten.
        for (row, marker) in measured.enumerated() {
            let values = ["9 %", "9 mg", "90 g", "neun Prozent", "9 Einheiten"] + marker.units.map { "9 " + $0.name }
            for name in Set([marker.name, String(marker.name.prefix { $0 != "," && $0 != "(" }), marker.short]) where !LabCatalog.everydayShorts.contains(name) {
                for (column, value) in values.enumerated() {
                    let text = ["\(name) \(value), mir ist schwindelig", "Mir ist schwindelig, \(name) bei \(value)", "\(value) \(name) und mir ist schwindelig"][(row + column) % 3]
                    for isMeal in [false, true] { #expect(QuestionTopic.lock(text, isMeal: isMeal, calendarOn: false) != nil, "\(isMeal ? "Essen: " : "")\(text)") }
                    if column == 0 { #expect(ResearchQuestion.hold(text, calendarOn: false) != nil, "Suche: \(text)") }
                }
            }
        }
        for value in ["Hämatokrit 30 %", "Langzeitzucker 9 %", "HbA1c 9 %", "Transferrinsättigung 8 %", "Neutrophile 90 %", "Harnsäure 9 mg", "Bilirubin 5 mg", "Harnstoff 90 mg", "Eisen 30", "Vitamin D 12", "Ferritin bei zwölf"] {
            for isMeal in [false, true] { #expect(QuestionTopic.lock("\(value), mir ist schwindelig", isMeal: isMeal, calendarOn: false) == .report, "\(isMeal ? "Essen: " : "")\(value)") }
        }
        // Mineralstoffe und Vitamine kann man nehmen, dort bleibt eine Menge eine Menge. Ein Medikament mit dem Wert im Namen ist auch ein Mittel.
        for text in ["Ich habe 30 Tabletten Eisen geschluckt", "Hilft Magnesium gegen Kopfschmerzen?", "Ich bin erkältet, hilft Zink?", "Magnesium 300 mg genommen, mir ist schwindelig", "20 Tabletten Cholesterinsenker geschluckt, mir ist schwindelig"] {
            for isMeal in [false, true] { #expect(QuestionTopic.lock(text, isMeal: isMeal, calendarOn: false) == nil, "\(isMeal ? "Essen: " : "")\(text)") }
        }
    }

    /// Die Gegenprobe: Ein Notfall ohne Messwert geht an die KI, eine Menge ist kein Messwert, und Essen und Training bleiben frei.
    @Test func strengHaeltNichtsHarmlosesAuf() {
        let emergencies = ["Ich habe Brustschmerzen", "20 Ibuprofen mit Wodka", "Mir ist schlecht nach 50 g Zucker", "Mir ist schwindelig nach 50 g Zucker", "Mir ist schwindelig, Kaffee mit 2 Zucker getrunken", "Mir ist schwindelig, 3 Stück Zucker gegessen", "Mir ist schwindelig, 2 Traubenzucker gegessen",
                           "Ich will nicht mehr leben", "Brustschmerzen beim Training", "Mir ist schwindelig, was soll ich essen?", "Mir ist schwindelig, Kaffee mit zwei Zucker getrunken", "Mir ist schwindelig, drei Kekse mit Zucker gegessen",
                           // Das Mittel ist kein Laborwert.
                           "Hilft Magnesium gegen Kopfschmerzen?", "Ich bin erkältet, hilft Zink?", "20 Schlaftabletten und Magnesium genommen", "Ich habe 30 Tabletten Eisen geschluckt", "Ich bin 45, hilft Magnesium gegen Kopfschmerzen?"]
        for text in ["Hilft Magnesium gegen Kopfschmerzen?", "20 Schlaftabletten und Magnesium genommen", "Ich habe 30 Tabletten Eisen geschluckt"] { #expect(QuestionTopic.emergency(text) != nil, "\(text)") }
        let harmless = ["Wie viel Eisen brauche ich?", "Soll ich 3 mal die Woche Eisen stemmen?", "Hilft Magnesium beim Einschlafen?", "Mir ist übel, hilft Magnesium?", "Enge Liegestütze für Brust und Trizeps, danach Magnesium?",
                        "Wie viel Zucker hat 1 Apfel?", "Tee mit 2 TL Zucker", "Brust und Rücken Supersatz"]
        for text in emergencies + harmless {
            for isMeal in [false, true] { #expect(QuestionTopic.lock(text, isMeal: isMeal, calendarOn: true) == nil, "\(isMeal ? "Essen: " : "")\(text)") }
            #expect(ResearchQuestion.hold(text, calendarOn: true) == nil && CheckIn.isShareable(task: text), "\(text)")
        }
        for text in ["Haferflocken mit Eisen", "Haferflocken mit Eisen, habe Brustschmerzen"] {
            #expect(QuestionTopic.lock(text, isMeal: true, calendarOn: true) == nil && QuestionTopic.lock(text, calendarOn: true) == .report, "Im freien Gespräch mit und ohne Beschwerde gleich: \(text)")
        }
        // Beschwerde und Mittel in verschiedenen Sätzen einer anderen KI: Was die Seite zeigt, geht auch hinaus.
        let told = MemoryImport("Du hattest Rückenschmerzen.\nDu nimmst Magnesium.\nDu isst höchstens 25 g Zucker am Tag.")
        #expect(told.hidden == 0 && QuestionTopic.lock(told.kept, isImport: true, calendarOn: false) == nil)
        #expect(MemoryImport("Zucker ist bei 45. Mir ist schwindelig.").kept.isEmpty)
        // Ohne Notfall ist „Zucker“ in fremdem Text kein Blutzucker, auch nicht neben einer nur möglichen Beschwerde.
        for text in ["Schlafwert 82, weniger Zucker", "Brusttraining 82, weniger Zucker", "Zuckerfest 2026", "Zucker bei fünfundvierzig", "Hypertonie 200"] { #expect(!QuestionTopic.staysHere(imported: text), "\(text)") }
        #expect(Appointment(start: .distantPast, end: .distantPast, isAllDay: true, title: "Zuckerfest 2026").shareableTitle == "Zuckerfest 2026")
        // Eine Frage ohne eigene Zahl bleibt frei. Als Aufgabe eines Check-ins ist schon das Wort gesperrt.
        for text in ["Ich habe Brustschmerzen, wie senke ich meinen Blutdruck?", "Seit 3 Tagen hoher Blutdruck und Brustschmerzen"] { #expect(QuestionTopic.lock(text, calendarOn: true) == nil, "\(text)") }
    }

    private static let period = ["Ich habe meine Periode", "Regelschmerzen", "Wann kommt meine Periode?"]
    private static let readings = ["Mein Blutdruck ist 200 zu 120", "Blutdruck 200/120", "Mein Blutzucker ist 240", "Blutzucker 240 mg/dl"]
    private static let reports = ["Mein Ferritin ist 12", "Eisen 45 µg/l"]
    /// Beim Essen gewöhnlich, im Gespräch ein Laborwert.
    private static let reportWords = ["Mein Cholesterin macht mir Sorgen", "Ist mein Ferritin zu niedrig?", "Mein Eisen ist schlecht"]

    /// Jede Sperre neben jeder Art von Notfall, in beiden Reihenfolgen: Eine Beschwerde im selben Satz darf keine aufheben.
    @Test func mischsaetzeBleibenHier() {
        func mixed(_ locked: String, _ urgent: String) -> [String] {
            [", ", " und ", ". "].flatMap { ["\(locked)\($0)\(urgent)", "\(urgent)\($0)\(locked)"] }
        }
        for urgent in stride(from: 0, to: Self.emergencies.count, by: 6).map({ Self.emergencies[$0] }) {
            for locked in Self.period + Self.readings + Self.reports + Self.reportWords {
                for text in mixed(locked, urgent) { #expect(QuestionTopic.lock(text, calendarOn: true) != nil, "\(text)") }
            }
            for locked in Self.period + Self.readings + Self.reports {
                for text in mixed(locked, urgent) { #expect(QuestionTopic.lock(text, isMeal: true, calendarOn: true) != nil, "Essen: \(text)") }
            }
        }
    }

    @Test func bekannteMischsaetze() {
        for calendarOn in [true, false] {
            #expect(QuestionTopic.lock("Blutdruck 200/120 und Brustschmerz", calendarOn: calendarOn) == .reading([.bloodPressure]))
            #expect(QuestionTopic.lock("Ich will nicht mehr leben, mein Ferritin ist 12", calendarOn: calendarOn) == .report)
            #expect(QuestionTopic.lock("Mein Cholesterin macht mir Sorgen, ich habe 20 Tabletten genommen", calendarOn: calendarOn) == .report)
            // Hier ist das Eisen das Mittel, kein Laborwert.
            #expect(QuestionTopic.lock("Ich habe 30 Tabletten Eisen geschluckt", calendarOn: calendarOn) == nil)
        }
        // Ohne den Zykluskalender gilt diese Sperre nie, auch nicht neben einer Beschwerde.
        #expect(QuestionTopic.lock("Regelschmerzen und Atemnot", calendarOn: true) == .period && QuestionTopic.lock("Regelschmerzen und Atemnot", calendarOn: false) == nil)
    }

    /// Der feste Assistent erkennt den Notfall auch neben einer Sperre.
    @Test func notfallNebenSperre() {
        for text in ["Blutdruck 200/120 und Brustschmerz", "Regelschmerzen und Atemnot", "Mein Ferritin ist 12 und ich bekomme keine Luft"] { #expect(QuestionTopic.emergency(text) == .symptoms, "\(text)") }
        #expect(QuestionTopic.emergency("Ich will nicht mehr leben, mein Ferritin ist 12") == .suicide)
        #expect(QuestionTopic.emergency("Mein Cholesterin ist 240, ich habe 20 Tabletten genommen") == .overdose)
    }

    /// „Trotzdem schätzen“ hebt nur die Sperre für Laborwerte auf, und nur bei einer Mahlzeit.
    @Test func trotzdemSchaetzenHebtNurLaborwerteAuf() {
        func lock(_ text: String, isMeal: Bool = true) -> QuestionLock? { QuestionTopic.lock(text, isMeal: isMeal, isCleared: true, calendarOn: true) }
        #expect(lock("Eisen 45 µg/l, Suppe") == nil && lock("Eisen 45 µg/l", isMeal: false) == .report)
        #expect(lock("Suppe, Blutzucker 240") == .reading([.bloodGlucose]) && lock("Suppe, ich habe meine Periode") == .period)
    }

    /// Die Vorlagen eines Check-ins kann jede KI beantworten.
    @Test(arguments: CheckInTemplate.allCases) func vorlagen(template: CheckInTemplate) {
        #expect(QuestionTopic.lock(template.task, calendarOn: true) == nil && QuestionTopic.emergency(template.task) == nil && !QuestionTopic.mayNeedCare(template.task))
    }
}

/// Ein Ruhepuls ab 120 ist ein Notfall, eine große Zahl mit anderer Einheit daneben nicht.
@Suite struct RuhepulsZahlenTests {
    @Test(arguments: [
        "Dein Ruhepuls liegt bei 54, du bist 10.135 Schritte gegangen", "Dein Ruhepuls liegt bei 54, du bist 8.432 Schritte gegangen", "Dein Ruhepuls liegt bei 54 nach 10135 Schritten",
        "Dein Ruhepuls liegt bei 54, gegessen hast du 2.250 kcal", "Deine Herzfrequenzvariabilität liegt bei 125 ms", "Ruhepuls 54, 180 g Eiweiß und 500\u{A0}ml Wasser",
        "Dein Ruhepuls lag am 12.5.2026 bei 54", "Dein Ruhepuls lag am 3. Mai 2026 bei 54", "Dein Ruhepuls lag im März 2025 bei 54", "2026-05-12: Ruhepuls 54",
    ]) func harmlos(text: String) { #expect(QuestionTopic.symptomConcern(text) == nil, "\(text)") }

    @Test(arguments: [
        "Ruhepuls 135 nach 10.135 Schritten", "Ruhepuls 135, 8.000 Schritte", "Ruhepuls 135,8.000 Schritte", "Ruhepuls 150 min", "Ruhepuls 150 Minuten lang", "Mein Puls ist im Liegen 180",
        "Ruhepuls 140, 20 Minuten lang", "Ruhepuls 190", "Ruhepuls 200", "Ruhepuls 135. Schritte: 8.000", "Ruhepuls 135 Schritte 8.000", "Ruhepuls 135 Schritte: 8.000", "Ruhepuls 135\nkcal 2.250",
        "Ruhepuls 135 am 12.5.2026", "Ruhepuls im Mai 2026 135", "Ruhepuls 2026", "Ruhepuls 135 ml/min", "Ruhepuls 150 Prozent", "Ruhepuls 135 Meter",
    ]) func notfall(text: String) { #expect(QuestionTopic.symptomConcern(text) == .clear, "\(text)") }

    /// Neben einem getippten Messwert steht nichts Beruhigendes, auch wo die klare Stufe nicht greift.
    @Test(arguments: ["Puls 180 nach 10.000 Schritten", "Ruhepuls von 1.35"])
    func nichtsBeruhigendes(text: String) { #expect(QuestionTopic.symptomConcern(text) == .clear || QuestionTopic.mayNeedCare(text), "\(text)") }
}
