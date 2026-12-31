import Foundation

extension LineBreaks {
    /// Wörter ab 10 Buchstaben passen in größter Schrift auf dem kleinen iPhone nicht sicher in eine Zeile, breite auf einem fetten Knopf schon ab 9 nicht („Rücknahme“).
    /// `|`: Hier darf ein Trennstrich stehen. Alles steht mit kleinem Anfangsbuchstaben da und gilt auch für den großen.
    /// `Scripts/pruefe.sh` verlangt jedes ab 10 Buchstaben, das die App zeigt.
    public static let longWords = """
        ab|schluss|foto da|zunehmen aus|dauernder nach|mittag trai|nierst muskel|gruppen trainings|belastung rad|fahrten spazier|gänge ent|wickeln ent|sperren
        aus|geschaltete start|seite aktivi|täten trai|nierte
        appear|ance durch|scheinen redu|zieren spiege|lung trans|parenz
        schlaf|ziel wechseln|den
        abbau|produkt abkühl|satz abduktoren|maschine ab|gebrochen ab|geschlossen ab|geschlos|sene ab|geschlos|senen ab|gestützter ab|schwächung absenk|phase ab|sicherung
        ab|verlangen ab|wechselnd abwehr|zellen achter|kreisen adduktoren|maschine aktuali|siere aktuali|sieren aktuali|siert aktuali|sierung all|gemeines
        alltags|werte alltags|werten alters|gruppe alters|skala aneinander|gedrückt aneinander|gehängt an|gefangener an|gehalten an|geheftete an|gehobenem
        an|genommenen an|gestrengt auseinander|liegen
        an|gewinkelt an|gewinkelten an|gezogenen an|melde|verfahren an|strengend an|strengung an|vertraust an|weisungen apfel|schnitze apo|lipo|protein
        ar|beitenden arbeits|satz arbeits|seite arbeits|sätze assis|tenten atem|frequenz aufeinander|folgenden auf|forderung auf|fälligen auf|fälliger
        auf|gebraucht auf|gegessen auf|geklappt auf|geschrieben auf|gestellt auf|gezeichnet auf|gezeich|neten aufhänge|punkt auf|munternd aufnahme|daten
        auf|schlagen auf|schreibst aufwärm|satz aufwärm|sätze ausdauer|basis ausdauer|training ausein|ander auseinander|gleiten auseinander|ziehen
        ausfall|kniebeuge ausfall|schritt ausfall|schritte aus|führlicher aus|geblendet aus|geglichen aus|gelassen aus|gelastet aus|gewogen aus|gerechnet
        aus|geschaltet aus|geschal|tetem aus|gesucht aus|schnitt sport|arten aus|gewertet aus|gewählte aus|gewählten aussage|kräftig aussage|kräftiger
        aus|schalten aus|scheiden aus|schlagen aus|strecken auto|matisch
        auto|matische auto|matischen außen|drehung außen|rotation außer|gewöhn|lichen balance|polster ballast|stoffe band|unter|stützung bank|drücken
        bauch|roller bauch|speichel|drüse be|antworten be|antwortet be|arbeitest be|einflusst be|herrschen beid|armigen bis|heriges ein|stellst bein|einsatz bein|hebe|stütz
        bein|schlagen bein|schläge bein|schwung bein|strecker bei|tragenden be|lastungen belastungs|ziel be|nach|richtigt
        benutzer|definierten be|obachtungs|studien bereit|liegt bereit|schaft berg|steiger be|richtigen beschleu|nigen be|schreiben be|schreibung
        be|schrei|bungen be|schwerden bestand|teil bestand|teile bestand|teilen be|stätigung be|teiligten beweg|lichkeit bio|logischen bio|logisches
        bizeps|maschine blut|abnahme blut|abnahmen blut|befunden blut|bildung blut|farbstoff blut|farbstoffs blut|gerinnung blut|körperchen blut|plättchen
        blut|sauerstoff blut|senkung blutungs|tage boden|kontakte brauch|bares brust|drücken brust|polster brust|presse brust|schmerz brust|warzen|linie
        bulga|rische bulga|rischen champi|gnons chole|sterin cholesterin|anteile connec|toren cross|trainer cross|training crunch|maschine dahinter|stecken
        dahinter|steckt daneben|liegen daten|quellen daten|schutz dazu|gekommen deutsch|land diagonal|sprünge dia|stolisch dia|stolischer dip|maschine
        doppel|tippen drei|viertel druck|fehler dupli|zieren durch|drücken durch|gehend durch|gestreckt durch|gezogene durch|hängen durch|reichen durch|sacken
        durch|schlafen durch|schlagen durch|schnitt durch|schnitt|liche durch|schnitt|licher durch|schnitt|liches durch|schnitts|puls durch|strecken
        durch|suchen ein|beiniger ein|beiniges ein|gehakten ein|gerichtet ein|geschaltet ein|geschal|tetem ein|geschlafen ein|geschätzt ein|gestellten
        ein|getragen ein|getragene einladungs|code ein|richtest ein|richtung ein|schalten ein|schaltest ein|schlafen ein|stellungen ein|verstanden einzel|heiten
        ein|zutragen eiweiß|stoff|wechsel empfind|lich energie|bilanz energie|kurve energie|stoff|wechsel energie|vorrat energie|wert energy|drink
        ent|lastungs|wochen ent|scheidest ent|scheidet ent|schieden ent|wicklung ent|zündungen eosino|phile erd|geschoss erholungs|wert er|wachsenen
        er|wachsener erythro|zyten essens|qualität fang|stangen fang|stiften fang|stopper fehl|geschlagen ferritin|wert fersen|rutschen fett|teilchen
        filter|kaffee filter|leistung finger|rollen finger|spitzen fisch|stäbchen fort|geschritten fort|geschrit|tene fort|laufend fort|schritt fort|schritte
        foto|grafieren foto|grafierst frage|zeichen franken|stein frei|gegeben frei|gegebene frei|gegebenen front|ablage front|kniebeuge frosch|sprünge
        frucht|barkeit frucht|gummi frucht|joghurt früchte|müsli funktio|nieren fußball|spiel fußball|training gallen|wegen ganz|tägigen ge|antwortet
        geburts|datum geburts|tage ge|brauchen ge|frierender gegen|einander|pressen gegen|einander|schlagen gegen|ellbogen gegen|gewicht gegen|gleich gegenüber|liegenden
        gegenüber|liegendes gelenk|freundlich gemüse|suppe genauig|keit ge|polsterte geräte|sicherung gesamt|chole|sterin gesamt|eiweiß gesamt|menge
        ge|schlechts geschlechts|hormon ge|schlossenen ge|schrieben ge|schätzten ge|schätzter ge|schätztes ge|schützter ge|schütztes ge|speichert
        ge|speicherte ge|spreizten ge|strecktem ge|streckten ge|streckter ge|strecktes ge|strichelt ge|strichelte gesund|heits|werte ge|wichtetes
        gewichts|gürtel gewichts|ziel gewohn|heiten gleich|gewicht gleich|mäßig gleich|mäßige gleich|zeitig grie|chischer griff|stelle grund|bedarf
        grund|lebens|mittel grund|sprüngen grund|technik grund|umsatz grund|übungen grätsch|sprung gymnastik|ball hacken|schmidt hack|kniebeuge hafer|flocken
        halb|marathon halbwerts|zeit halte|übungen hand|flächen handgelenk|curl handgelenk|drehen hand|gelenke hand|gelenken handgelenk|strecken handgelenk|temperatur
        hand|trainer hand|wandern hand|wechsel hantel|scheibe hantel|schwung haselnuss|mus haupt|muskel haupt|muskeln haupt|schlaf haupt|straße
        haut|temperatur hebel|maschine heran|ziehen heraus|suchen herein|ziehen herunter|rutschen herunter|steigen herz|frequenz herz|frequenz|varia|bilität
        herz|infarkt herz|schläge herz|schlägen hier|bleiben hinder|nissen hinter|grund hintergrund|aktuali|sierung hinzu|gefügt hoch|drücken hoch|schieben hoch|springen
        hoch|steigen hoch|wuchten hoch|zureißen holo|trans|cobalamin homo|cystein hähnchen|brust hämoglobin|konzen|tration hämo|globins höchst|grenzen
        hüft|strecken innen|rotation innen|schenkel instal|liere intelli|gence internet|verbindung intervall|training irgend|einem kalender|alter kalender|probe
        kalorien|ziel kalorien|ziels kamera|zugriff kanarien|stoff kartoffel|chips kasten|schritte kasten|sprung kettle|bells kicher|erbsen kidney|bohnen
        kilo|kalorien klatsch|liege|stütz klatsch|liege|stützen knie|anziehen kniebeuge|maschine kniebeugen|halten knie|beugung koch|schinken kohlen|hydrate
        kohlen|hydraten kontakt|zeit kontrol|lieren kontrol|liert konzen|trations|curl kosten|losen kraft|bereich kraft|training kraft|trainings kraft|volumen
        kreatin|kinase kurz|hanteln körper|einsatz körperfett|anteil körper|gewicht körper|größe körper|liche körper|lichen körper|linie körper|mitte
        körper|schwung körper|werte labor|befunde labor|werte laktat|dehydro|genase lande|fläche langhantel|curl langhantel|drücken langzeit|zucker
        latzug|maschine lebens|erwartung lebens|jahre lebens|mittel lebens|mitteln leber|zellen leicht|athletik liege|position liegestütz|griffe
        liegestütz|halten liegestütz|position linsen|suppe lipo|protein loesch|auftrag lympho|zyten lösch|auftrag maschinen|kniebeuge maximal|puls
        maximal|pulses medika|mente medizin|ball medizi|nischer medizin|produkt menstru|ation milch|produkt mindest|breite mindest|zahl mineral|stoff mineral|stoffe
        mit|einander mit|gelieferte mittag|essen mit|teilungen mittel|werte mitter|nacht mit|zudrehen molken|protein morgen|bericht multi|presse muskel|größe
        muskel|erholung muskel|kater nach|einander nach|fragen nach|getragen nach|getragene nach|gewiesenen nach|richten nach|strecken nacht|werten nach|zufragen
        nach|zuschlagen nahrungs|ergänzung natur|joghurt neben|muskeln negativ|bank neutro|phile nicker|chen niedri|geren niedrig|ster niesel|regen
        normaler|weise nutzungs|regeln oberkörper|schwung ober|schenkel ober|schenkeln online|suche orangen|saft orien|tierung partner|widerstand
        persön|lichem persön|lichen persön|licher persön|lichkeit phos|phatase plan|änderungen protein|riegel protein|ziel prozent|punkte puls|absenkung
        puls|erholung puls|messung puls|messungen puls|reserve puls|verlauf punkte|kurven raketen|sprung rechen|größe regel|mäßigkeit
        reihen|folge richtungs|wechsel rinder|steak rollschuh|laufen rotations|wurf ruhepuls|werte rumpf|drehen rumpf|training rumä|nisches rutsch|festen
        rücken|lehne rücken|strecken rücken|strecker rückwärts|gang rückwärts|gehen sandsack|stoß satz|zeichen sauerstoff|sättigung scheiben|rechner scheiben|drücken
        scheiben|lenken schien|beine schien|beinen schiff|schaukel schild|drüse schild|drüsen|hormon schild|drüsen|hormons schlaf|bedarf schlaf|blöcke
        schlaf|daten schlaf|dauer schlaf|defizit schlaf|effizienz schlafens|zeit schlaf|fokus schlaf|konto schlaf|messung schlaf|phasen schlaf|position schlaf|regel|mäßigkeit
        schlaf|tracking schlaf|verlauf schlaf|wert schlaf|zimmer schlag|anfall schlangen|stütz schlech|terem schlitten|griffe schlitten|zug schluss|zeichen
        schlüssel|bund schnee|schauer schritt|stellung schritt|weite schnee|regen schnee|sturm schnee|treiben schrägbank|drücken schräg|brust|presse schulter|ablage schulter|blatt schulter|blatt|zug
        schulter|blätter schulter|breit schulter|drücken schulter|heben schulter|höhe schulter|presse schulter|tippen schwanger|schaft schweine|schnitzel
        schwung|drücken schwäch|sten schät|zungen schätzungs|weise seil|klettern seil|springen seiten|wechsel seit|sprünge silben|trennung sitz|polster
        skater|sprung ski|langlauf snow|boarden sonntag|abend spazier|gang speicher|form speise|karte sperr|bildschirm spiri|tuose sprach|modell sprung|kniebeuge
        sprung|kraft spuren|element stand|weitsprung stangen|enden start|datum statis|tischen statt|dessen steh|stunden sterbe|risiko sterb|lichkeit stern|sprung stock|werke
        steuer|zeichen stirn|drücken stress|hormon studien|reihe stumm|schaltung stütz|position such|begriff systo|lischer süß|kartoffel tages|belastung
        tages|durch|schnitt tages|mittel tages|planung tages|summen tages|verlauf tages|werten team|training technik|übung teilchen|zahl telefon|Seelsorge
        telefon|nummern testo|steron thrombo|zyten tipp|fehlers tisch|tennis trai|niertes trainings|frei trainings|minuten trainings|plan trainings|pläne
        trocken|obst trainings|punkte trainings|reize trainings|routine trainings|stand trainings|tag trainings|vorlagen trainings|zeit|plan trans|ferrin
        trans|ferrins transferrin|sättigung treppen|steigen treppen|tragen tri|glyzeride tritt|sicher trizeps|drücken trizeps|kopf trizeps|maschine
        trizeps|strecken tropen|sturm um|gekehrter um|gerechnet umlenk|rolle
        um|schließen umsetz|griff um|sortieren un|bekannter un|gewöhn|lich un|günstigere un|günstiger un|verändert un|regel|mäßig un|sichtbare unterarm|curl unterarm|rolle unterarm|stütz
        unter|brochen unter|fangen unter|halten unter|haltung unter|scheiden unter|schenkeln unter|schied unter|schiede unter|schied|lich unter|stützt
        unter|stützung unter|suchung un|ver|schlüsselt un|voll|ständig varia|bilität ver|bindungen ver|bundenen ver|fälschen ver|gangenen ver|gleich|bar
        ver|gleichen ver|gleichs|basis ver|gleichs|tage ver|gleichs|wert ver|gleichs|werte ver|glichener ver|kleinern ver|kleinert ver|kleinertes ver|letzungen
        ver|längerung ver|läss|licher ver|schieben ver|schieden ver|schiedene ver|schlüsselt ver|schobenes ver|schwinden ver|schwindet ver|ständ|lich
        ver|teilungs|breite ver|traulich ver|trauliche ver|traulichen ver|traulicher ver|trauliches ver|weigerst ver|worfene ver|weigerte ver|änderung ver|öffent|lichte
        viertel|stunde vital|werten vollkorn|brot vollkorn|nudeln vollkorn|reis vollmilch|schokolade voll|ständig vorbei|führen vor|bereitet vor|gebeugtes
        vor|genommen vor|geschlagen vor|handenen vor|schlagen vorschlag|hammer vor|sichtige vor|strecken vorwärts|drücken vorüber|gehend waage|rechten
        wach|zustand waden|drücken waden|maschine wahr|scheinlich wande|rungen wasser|gymnastik wasser|haushalt wechsel|griff wechsel|haft wechsel|sprung
        wechsel|sprünge weck|fenster weck|zeiten weg|schieben wein|trauben weiter|atmen weiter|fragen weiter|führen weiter|machen weiter|schlafen wetter|daten
        wetter|dienst wettkampf|stil widerstands|band wider|stehen wieder|erkennt wieder|holte wieder|holung wieder|holungen wippen|drücken wirbel|säule
        wochen|rückblick wund|heilung wöchent|lich zahlen|mensch zartbitter|schokolade zehen|richtung zehen|spitzen zeilen|umbrüche zeilen|umbrüchen
        zell|teilung zell|volumen ziel|bereich ziel|bereichs ziel|gewicht zirkus|hantel zu|bettgehen zu|geworfenen zurück|bleibt zurück|drücken zurück|führen
        zurück|gelehnt zurück|genommen zurück|gesetzt zurück|gezogen zurück|gleiten zurück|holen zurück|lehnen zurück|liegen zurück|liegt zurück|nehmen
        zurück|schieben zurück|schnellen zurück|setzen zurück|steigen zurück|stoßen zurück|werfen zurück|ziehen zusammen|bringen zusammen|drücken
        zusammen|fassen zusammen|führen zusammen|gefasst zusammen|gehören zusammen|hang zusammen|hänge zusammen|hängen zusammen|hängt zusammen|setzt zusammen|pressen
        zusammen|schlagen zusammen|setzung zusammen|ziehen zusatz|gewicht zu|sätz|liche zwirbel|wort zwischen|blutung zwischen|durch zwischen|produkt
        zyklus|daten zyklus|hälfte zyklus|hälften zyklus|kalender über|gelegtem überkopf|kniebeuge überkopf|kniebeugen überkopf|tragen überkopf|wurf
        über|lastung über|schneiden über|schreibt über|schrieben über|springen über|strecken über|tragung über|wiegend überzug|maschine übungs|liste
        akku|hinweis auf|zeichnen bewegungs|sensor hallen|fußball zwischen|datei zwischen|stand
        mindes|tens ände|rungen mahl|zeiten blut|zucker hinzu|fügen vital|werte lang|hantel kettle|bell zu|stimmung ober|körper ge|schlafen ab|gelaufen
        tief|schlaf sauer|stoff kurz|hantel ein|stellen ver|bindung tempe|ratur hoch|ziehen hand|gelenk gedächt|nis emp|fehlung be|festigen viel|leicht
        ver|braucht ober|grenze in|zwischen fest|halten be|arbeiten auf|richten an|spannung zu|einander waage|recht ver|hältnis über|tragen schräg|bank
        rück|gängig nach|tragen liege|stütz körper|fett hand|rücken ge|schlecht ge|sättigte blut|werten bäuch|lings aus|geführt arzt|praxis wider|stand
        wach|phasen vor|schläge ver|glichen ver|gleicht ver|bundene unter|griff über|nommen über|nimmst über|nehmen trai|nieren spätes|tens sicher|heit
        seit|licher schwä|chere profil|bild kreuz|heben inter|valle ent|lastung donners|tag be|schreibt zenti|meter weg|drücken vor|gebeugt ver|standen
        ver|gleiche ver|größern ver|größert um|benennen stress|wert schlum|mern mit|teilung man|schette mager|masse kraft|werte holz|hacker hand|fläche ge|sprächen front|heben
        er|scheinen erreich|bar ein|richten brust|mitte aus|gewählt ärzt|lichen an|genommen an|geheftet zusätz|lich zu|geklappt ziga|retten wochen|tage
        weit|sprung waden|heben vor|schlägt vorhe|riger vor|handene vier|füßler ver|rechnen ver|bindest unter|sucht un|bekannte tages|ziele tages|werte
        tages|licht sitz|sprung seit|liches schien|bein rutsch|pads regel|mäßig medi|tation lese|rechte kontin|gent kern|schlaf hammer|curl ge|schützte
        ge|messenen ge|änderten frei|willig fort|setzen for|schende ent|wickelt ent|spricht ein|klemmen ein|beinige ein|armiges ein|armiger da|zwischen
        copen|hagen bizeps|curl be|rechnung bein|presse bein|beuger aus|führung auf|rechtem an|gespannt an|gemeldet an|gekommen an|einander ab|weichung
        ab|spreizen zu|gestimmt will|kommen wieder|holt weiter|gibt warm|werden waden|wippe wach|zeiten wachsen|dem vor|geneigt vor|gedehnt volley|ball
        ver|wandter ver|steckte ver|schoben ver|schiebe ver|gangene ver|doppelt ver|bessert unter|armen un|günstige über|schuss über|morgen über|lastet
        türki|sches tief|sprung text|blöcke tages|ziels tages|stand tages|menge systo|lisch strich|code stres|siger still|stand stick|stoff stern|stütz
        steige|rung stabi|lität sprung|haft sicht|baren seit|neigen schöpf|wurf scho|nender schmet|tern schlich|ter schleu|dert schleu|dern schlech|ter
        ruder|gerät rinder|hack rich|tungen reis|pfanne puten|brust pausen|ende ohr|stöpsel nied|rigste niedri|gere nähr|werten mozza|rella milli|liter
        mess|werten mess|fehler mess|punkte mess|grenze mehr|deutig marghe|rita mager|quark leuko|zyten leich|teste latis|simus kraft|sätze knie|beugen knäcke|brot
        klimm|zügen kartof|feln kampf|sport kamera|bild joch|tragen inten|sität in|einander hütten|käse hüft|senken hüft|beuger hüft|beugen hormo|nelle
        hoch|tragen hoch|stoßen hoch|rollen hoch|führen hoch|federn hoch|curlen hinzu|sehen hinaus|geht häufigs|tes hand|tücher hämo|globin hämato|krit
        halte|übung hals|ansatz hafer|drink günsti|gere grund|liste grund|lagen grund|kraft gewohn|heit gewich|tete ge|trocknet gesund|heit ge|streckte
        ge|stellten ge|schluckt ge|schätzte ge|rundeter ge|rundeten ge|mischtes ge|faltetes ganz|körper frühes|tens frucht|bare frisch|käse freund|lich
        fest|legung fest|gelegt faust|regel fach|wörter erwach|sene er|ledigter erledig|ten erledig|tes erhö|hungen ergeb|nisse erdnuss|mus ent|zündung ent|spannen emp|fohlene
        ein|zugeben ein|teilung ent|hüllung ein|geladen ein|flüssen ein|armigen durch|hängt corn|flakes chroni|sche buch|staben brust|punkt brauch|bare blut|zellen
        blatt|salat bishe|riger bild|schirm biblio|thek beweg|liche be|urteilen bett|zeiten be|stätigst be|schädigt be|rechnete belie|bigen bein|beugen
        beid|händig beid|beinig be|antworte bauch|nabel basket|ball aus|weichen aus|rechnen aus|gefüllt aus|bleiben auf|teilung auf|stellen auf|steigen
        auf|rechtes auf|rechten auf|gewacht auf|gehoben auf|fällige arm|wischen an|zuhalten an|schauung an|gewendet ange|nehmer all|gemeine alka|lische
        adduk|toren ab|springen ab|gleichen ab|genommen ab|gehakter abend|runde abend|essen connec|tors raum|wärme schwim|men rück|nahme mit|kommen auf|kommen ruhe|woche ruhe|wochen
        wach|phase um|benannt mes|sungen mess|reihen herz|schlag aus|sortiert magne|sium an|meldung auf|wärmen ab|schalten ab|weichungen an|gebracht aus|geruhter aus|gewogener aus|klingen
        doku|menten probe|dokument arzt|briefe körper|scan körper|scans labor|bericht labor|berichte auffällig|keiten freund|lichen tri|glyceride körper|analyse wieder|gefundenes ge|wechselt muskel|masse körper|wasser knochen|masse viszeral|fett bauch|umfang körper|wert
        ge|trocknetes hülsen|früchte hülsen|früchten pflanzen|öle un|gesät|tigten ver|arbeitetes zu|gesetzter ab|geleitet gesamt|zucker un|bedenk|lich dokumen|tation zu|gesetzten
        grenz|werte grenz|werten um|rechnung zusammen|hing emp|feh|lungen pflanzen|öl gesät|tigten schwings|hackl zu|gesetz|tem aus|drücklich ein|stufung curry|wurst salami|pizza fach|gesell|schaften ver|tretbar zar|garza|deh dahinter|steht
        durch|atmen ein|gestuft for|dernder gemüt|licher ge|steigert hin|gehörte ordent|lich ordent|liche schwäch|ster schwie|rige
        un|gewöhn|liche un|gewohnte un|gewohnter ver|fassung ver|nünftig vorher|sagen vor|sichtig
        abge|legtes aller|dings an|gekreuzt diffe|rence dran|bleibst druck|datum gesamt|dauer körper|werten muskel|protein normal|gewicht recht|liches
        über|gewicht über|schrift unter|gewicht von|einander weg|gelassen kraft|einheit trainings|einheit aus|rüstung be|gonnener muskel|aufbau unter|körper trainings|foto trainings|fotos hinzu|zu|fügen
        standard|getränke schwarz|tee trink|flasche koffein|getränk
        """.split(whereSeparator: \.isWhitespace).map(String.init)
}
