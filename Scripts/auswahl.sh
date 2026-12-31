#!/usr/bin/env bash
# Schlägt für die Änderungen gegen eine Basis die kleinste sinnvolle Testauswahl vor und nennt den fertigen Befehl. Startet nichts.
# Aufruf: Scripts/auswahl.sh <Basis> [Stand, sonst HEAD], z. B. Scripts/auswahl.sh origin/main origin/schlafseite
# Basis ist die Basis des PR, bei gestapelten PRs die unterste: Dann reicht ein Lauf an der Spitze.
# Scripts/auswahl.sh merker <Datei …>   nennt je Datei „Datei|Merker“.
# Scripts/auswahl.sh liste   nennt alle Tests der Zuordnung, Scripts/teile-test.sh prüft, dass es sie gibt.
set -uo pipefail
cd "$(dirname "$0")/.."

# Muster | Merker | Tests, der wichtigste zuerst. Die erste passende Zeile gilt, „*“ schließt Unterordner ein. Merker:
# linux: braucht keinen Mac. gemeinsam: wirkt fast überall, hier nur wenige Tests, der Rest im Endstand.
# kanarie: Daten an Claude, Server oder Export, testKanarie ist Pflicht, im Zweifel auch. uhr: Bau und Watch-Bilder (Teil WatchBilder). archiv: das Archiv für TestFlight dazu.
ZUORDNUNG='
docs/*|linux|
*.md|linux|
LICENSE|linux|
.gitignore|linux|
.gitattributes|linux|
.devcontainer/*|linux|
Packages/LichtstandKit/Tests/*|linux|
Scripts/pruefe.sh|linux|
Scripts/mehrzeilig.pl|linux|
Scripts/kern.sh|linux|
Scripts/vertrag.sh|linux|
Scripts/auswahl.sh|linux|
Scripts/textstand.sh|linux|
Scripts/*-test.sh|linux|
Scripts/testflight.sh|archiv|
Scripts/archiv_pruefen.py|archiv|
Scripts/upload_fehler.py|linux|
.github/workflows/testflight.yml|linux|
.github/workflows/ci.yml||Ablauf/testAssistentAntwortet Ablauf/testDetailsVonHeute
Scripts/bilder.sh|uhr|
Scripts/uhrkopf.py|uhr|
Scripts/*||Ablauf/testAssistentAntwortet Ablauf/testDetailsVonHeute
UITests/Hilfen.swift|gemeinsam|Ablauf/testMahlzeitEintragen Ablauf/testDetailsVonHeute
UITests/*||
project.yml|archiv gemeinsam|Ablauf/testDetailsVonHeute
Config/*|archiv gemeinsam|Ablauf/testDetailsVonHeute
Lichtstand.xcodeproj/*|archiv gemeinsam|Ablauf/testDetailsVonHeute
*.plist|archiv|Ablauf/testDetailsVonHeute
*.entitlements|archiv|Ablauf/testDetailsVonHeute
*.xcprivacy|archiv|Ablauf/testDetailsVonHeute
Vertrag/*|kanarie|
Watch/*|uhr|
WatchWidgets/*||Unterseiten/testWidgets
KraftKnoepfe/*||Kraft/testInsel
WidgetsAnsichten/KraftAktivitaetAnsicht.swift||Unterseiten/testLiveAktivitaet Kraft/testInsel
Widgets/KraftAktivitaetWidget.swift||Kraft/testInsel
Widgets*||Unterseiten/testWidgets Unterseiten/testLiveAktivitaet
KomplikationAnsichten/*||Unterseiten/testWidgets
App/Kern/Kalender/KalenderDienst.swift|kanarie|KalenderEcht/testAmEchtenKalender Kalender/testPlanLandetImKalender
App/Kern/Kalender/KalenderEchtprobe.swift||KalenderEcht/testAmEchtenKalender
App/Kern/Kalender/*|kanarie|Kalender/testPlanLandetImKalender Kalender/testZustimmung
App/Bereiche/Einstellungen/KalenderFragen.swift|kanarie|Kalender/testPlanLandetImKalender Kalender/testEinschaltenUndBehalten
App/Bereiche/Einstellungen/KalenderView.swift|kanarie|Kalender/testPlanLandetImKalender Kalender/testZustimmung
*/LichtstandAktionen/Kalender/*|kanarie|Kalender/testPlanLandetImKalender Kalender/testAssistentLiestTermine
App/Kern/Server/*Recherche*|kanarie|Recherche/testSuchen
App/Bereiche/Assistent/Recherche*|kanarie|Recherche/testSuchen Recherche/testNotfall
*/LichtstandAktionen/Gespraech/Research*|kanarie|Recherche/testSuchen Recherche/testNotfall
App/Kern/Server/*arten*|kanarie|CheckIn/testKarten
*/LichtstandAktionen/Gespraech/Karten.swift|kanarie|CheckIn/testKarten
*/LichtstandAktionen/Gespraech/CardServer.swift|kanarie|CheckIn/testKarten
App/Kern/CheckIn*|kanarie|CheckIn/testListe CheckIn/testMitteilungAngetippt
App/Bereiche/Assistent/CheckIn*|kanarie|CheckIn/testListe CheckIn/testAnlegen
*/LichtstandAktionen/*/CheckIn*|kanarie|CheckIn/testListe CheckIn/testAnlegen
App/Kern/Server/Abgleich.swift|kanarie|FremdeAenderung/testPlanUebernehmenUndZurueck EigeneKI/testUebersicht
*/LichtstandAktionen/Abgleich/*|kanarie|FremdeAenderung/testPlanUebernehmenUndZurueck EigeneKI/testUebersicht
App/Bereiche/Verbinden/FremdeVorschlaege.swift|kanarie|FremdeAenderung/testPlanUebernehmenUndZurueck
App/Bereiche/Verbinden/*|kanarie|EigeneKI/testUebersicht EigeneKI/testEinrichtenUndVerbinden
App/Kern/Server/*|kanarie|KIServer/testMahlzeitPruefen KIServer/testAbbrechen
App/Bereiche/Assistent/Ess*|kanarie|KIServer/testEssenKanarie KIServer/testEssenSchaetzen KIEssen/testVertraulicherKorb
App/Bereiche/Assistent/*oto*|kanarie|KIServer/testEssenKanarie KIEssen/testFoto
App/Bereiche/Tagebuch/EssenFoto.swift|kanarie|KIServer/testEssenKanarie KIEssen/testFoto
App/Bereiche/Tagebuch/EssenSchaetzung.swift|kanarie|KIServer/testEssenKanarie KIServer/testEssenSchaetzen
App/Bereiche/Assistent/Gedaechtnis*|kanarie|Gespraeche/testKanarie Gespraeche/testGedaechtnis
App/Bereiche/Assistent/Persoenlichkeit*|kanarie|GespraecheBilder/testPersoenlichkeit
App/Bereiche/Assistent/GespraechsDiagramm.swift|kanarie|Gespraeche/testDiagramm
App/Bereiche/Assistent/Gespraeche*|kanarie|Gespraeche/testListe Gespraeche/testVertraulich
App/Bereiche/Assistent/ClaudeEinrichtung.swift|kanarie|KIServer/testEinrichtung
App/Bereiche/Assistent/Aktionszeile.swift|kanarie|Aktionen/testCoachTraegtEin Aktionen/testHinweisUeberAktionszeile
App/Bereiche/Assistent/*|kanarie|Ablauf/testAssistentAntwortet KIServer/testMahlzeitPruefen
*/LichtstandAktionen/Gespraech/Plan*|kanarie|PlanErstellen/testMitKI PlanErstellen/testMitKIAendern
*/LichtstandAktionen/*|kanarie gemeinsam|Aktionen/testVorschlagUebernehmenUndZuruecknehmen KIServer/testMahlzeitPruefen
App/Kern/ActionHost.swift|kanarie|Aktionen/testVorschlagUebernehmenUndZuruecknehmen
App/Bereiche/Einstellungen/Daten*|kanarie|Ablauf/testEinstellungenUnterseiten Dokumente/testDokumentSichern
App/Bereiche/Einstellungen/CoachEinstellungenView.swift|kanarie|KIServer/testEinrichtung Ablauf/testEinstellungenUnterseiten
App/Bereiche/Einstellungen/Aenderungen*||Aktionen/testSeiten Aktionen/testRueckfrageUndFehler
App/Bereiche/Einstellungen/EinstellungenView.swift|kanarie|Ablauf/testEinstellungenUnterseiten
App/Bereiche/Einstellungen/ProfilFoto.swift|kanarie|Ablauf/testProfilbild
App/Bereiche/Einstellungen/Profilbild*|kanarie|Ablauf/testProfilbild Ablauf/testProfilbildGross Ablauf/testProfilbildFehler
App/Bereiche/Einstellungen/FotoBeispiel.swift||Ablauf/testProfilbild Ablauf/testFotomappe
App/Bereiche/Einstellungen/BildKanarie.swift|kanarie|
App/Bereiche/Einstellungen/ProfilKopf.swift|kanarie|Ablauf/testProfilbild Ablauf/testProfilbildGross Ablauf/testEinstellungenUnterseiten
App/Bereiche/Einstellungen/MeinZiel.swift|kanarie|Ablauf/testMeinZiel Ablauf/testMeinZielGross Ablauf/testZielAlteZustimmung
App/Kern/Trainingsfotos.swift|kanarie|Kraft/testTrainingsfotos Kraft/testTrainingsfotosFehler Kraft/testAuswahlNachDemLoeschen Kraft/testTrainingsfotoNeustartUndLoeschen Ablauf/testFotomappe
App/Kern/Fotomappe.swift|kanarie|Kraft/testTrainingsfotoNeustartUndLoeschen Ablauf/testProfilbild Ablauf/testFotomappe Ablauf/testProfilbildLoeschen
*/Sources/LichtstandKit/*/Foto*|kanarie|Ablauf/testProfilbild Ablauf/testFotomappe Kraft/testTrainingsfotos
App/Bereiche/Einstellungen/KalorienSeite.swift||Ablauf/testZielKalorien Ablauf/testZieleInErnaehrung Ablauf/testZieleGross
App/Bereiche/Einstellungen/WasserSeite.swift||Unterseiten/testStandardgetraenke Ablauf/testZielWasser Ablauf/testZieleInErnaehrung Ablauf/testZieleGross
App/Bereiche/Einstellungen/GewichtSeite.swift||Ablauf/testZielGewicht Ablauf/testZielKalorien Ablauf/testZieleGross
App/Bereiche/Einstellungen/ZielBausteine.swift||Ablauf/testZielKalorien Ablauf/testZielWasser Ablauf/testZielGewicht Ablauf/testZieleInErnaehrung Ablauf/testZieleGross
App/Bereiche/Einstellungen/ProfilZielwerte.swift||Ablauf/testProfilZielwerte Ablauf/testZielKalorien Ablauf/testZielWasser Ablauf/testZielGewicht Ablauf/testZieleInErnaehrung Ablauf/testZieleGross
App/Bereiche/Einstellungen/GeburtsdatumBlatt.swift||Ablauf/testGeburtsdatum
App/Bereiche/Einstellungen/Getraenk*||Unterseiten/testStandardgetraenke Unterseiten/testGetraenkeLeerUndVoll Unterseiten/testGetraenkeGross
App/Bereiche/Einstellungen/KoffeinSeite.swift||Unterseiten/testGetraenkeLeerUndVoll Unterseiten/testGetraenkeGross
App/Bereiche/Tagebuch/TagebuchTrinken.swift||Unterseiten/testEintragsblaetter Unterseiten/testEintragsblaetterBedienen Unterseiten/testStandardgetraenke Ablauf/testWasserEintragenUndZuruecknehmen
App/Bereiche/Einstellungen/Profil*||Ablauf/testEinstellungenUnterseiten Ablauf/testProfilZielwerte Ablauf/testMaximalpuls
App/Bereiche/Einstellungen/AppearanceView.swift||Ablauf/testAppearance Ablauf/testAppearanceGesperrt Ablauf/testSchalterTippen Schrift/testAppearance
App/Bereiche/Einstellungen/*||Ablauf/testEinstellungenUnterseiten
App/Bereiche/Heute/HeuteView.swift||Bilder/testHauptseiten Ablauf/testDetailsVonHeute
App/Bereiche/Heute/HeuteKarten.swift||Bilder/testHauptseiten Ablauf/testDetailsVonHeute
App/Bereiche/Heute/Hinweise.swift||Ablauf/testHinweisNachfragen Bilder/testHauptseiten
App/Bereiche/Heute/SchlafzielBlatt.swift||Bilder/testSchlafziel Ablauf/testProfilZielwerte
App/Bereiche/Heute/*||Bilder/testTagesdetails Ablauf/testDetailsVonHeute
App/Bereiche/Koerper/VerlaufView.swift||Bilder/testWeitereSeiten Unterseiten/testWeitereBlaetter
App/Bereiche/Koerper/KoerperView.swift||Bilder/testHauptseiten Dokumente/testMenueBleibtOffen
App/Bereiche/Koerper/Koerperwert*|kanarie|Labor/testKanarie Dokumente/testKoerperwerte Dokumente/testKoerperwertInHealth
App/Bereiche/Koerper/*||Unterseiten/testWeitereBlaetter Bilder/testHauptseiten
App/Bereiche/Labor/*efund*|kanarie|Labor/testKanarie Dokumente/testBefundAuslesen Dokumente/testWaagenApp
App/Bereiche/Labor/Dok*|kanarie|Labor/testKanarie Dokumente/testDokumentAblegen Dokumente/testAusDokument
App/Bereiche/Labor/*|kanarie|Labor/testKanarie Labor/testSeiten Labor/testBefundEintragen
App/Bereiche/Start/*||Ablauf/testErsterStartOhneDaten
App/Bereiche/Tagebuch/JournalKanarie.swift|kanarie|
App/Bereiche/Tagebuch/TagebuchFreigabe.swift|kanarie|Ablauf/testWasserEintragenUndZuruecknehmen
App/Bereiche/Tagebuch/Ess*||Ablauf/testMahlzeitEintragen Unterseiten/testWeitereBlaetter
App/Bereiche/Tagebuch/Ernaehrung*||Ablauf/testMahlzeitEintragen Bilder/testWeitereSeiten
App/Bereiche/Tagebuch/Einblicke*||Bilder/testWeitereSeiten
App/Bereiche/Tagebuch/*||Ablauf/testWasserEintragenUndZuruecknehmen Bilder/testBlaetter
App/Bereiche/Training/Auswertung*||Auswertungen/testSeiten Auswertungen/testGrosseSchrift Auswertungen/testUmschalten
App/Bereiche/Training/TrainingBelastungView.swift||Auswertungen/testSeiten Auswertungen/testUmschalten
App/Bereiche/Training/TrainingMuskelnView.swift||Auswertungen/testSeiten Auswertungen/testUmschalten
App/Bereiche/Training/TrainingAusdauerView.swift||Auswertungen/testSeiten Auswertungen/testUmschalten
App/Bereiche/Training/TrainingKraftverlaufView.swift||Auswertungen/testSeiten Auswertungen/testUmschalten
App/Bereiche/Training/TrainingStand.swift||Auswertungen/testWege Bilder/testHauptseiten
App/Bereiche/Training/UebungEigene.swift||Uebungen/testEigeneUebung KraftLeiste/testEntwuerfe Uebungen/testGrosseSchrift
App/Bereiche/Training/Uebung*||Uebungen/testListeSucheFilterUndDetail Uebungen/testFilterUndKeinTreffer Uebungen/testUebungsseite Uebungen/testEigeneUebung Uebungen/testGrosseSchrift
App/Bereiche/Training/MuskelKarte.swift||Uebungen/testUebungsseite Uebungen/testEigeneUebung
App/Bereiche/Training/PlanBeispiel.swift||Plaene/testSeiten PlanErstellen/testSeiten
App/Bereiche/Training/PlanEntstehung.swift|kanarie|PlanErstellen/testMitKI PlanErstellen/testMitKIAendern PlanErstellen/testOhneNetz PlanErstellen/testKontingent PlanErstellen/testRiesig
App/Bereiche/Training/PlanBauen.swift|kanarie|PlanErstellen/testMitKI PlanErstellen/testZustimmung PlanErstellen/testBeispieldaten PlanErstellen/testVorlage PlanErstellen/testRiesig
App/Bereiche/Training/PlanFragen.swift||PlanErstellen/testMitKI PlanErstellen/testRiesig
App/Bereiche/Training/PlanVorschau.swift||PlanErstellen/testVorlage PlanErstellen/testStartWartet PlanErstellen/testPlanWechseln PlanErstellen/testSeiten PlanErstellen/testGrosseSchrift
App/Bereiche/Training/PlanVorlagen.swift||PlanErstellen/testVorlage PlanErstellen/testSeiten
App/Bereiche/Training/PlanSelbst.swift||PlanErstellen/testSelbstBauen PlanErstellen/testVorlage PlanErstellen/testSeiten
App/Bereiche/Training/Plan*||Plaene/testSeiten Plaene/testGrosseSchrift Plaene/testPausierenUndVerschieben Plaene/testVerpasstesVerschieben Ablauf/testPlanBearbeiten
App/Bereiche/Training/VorDemStart.swift||Uebungen/testStartAusDerListe Uebungen/testGeraet Uebungen/testNurAufDerUhr Uebungen/testUhrAntwortetNicht Plaene/testSeiten Plaene/testGrosseSchrift Plaene/testAuslassenUndStarten Plaene/testVerpasstesVerschieben
App/Bereiche/Training/Routine*||Uebungen/testRoutineBearbeiten Uebungen/testRoutinenOrdnen Uebungen/testLeer Uebungen/testStartAusDerListe Uebungen/testNeueUebungInRoutine Uebungen/testGrosseSchrift KIServer/testRoutineOeffnenUndZurueck
App/Bereiche/Training/KraftKlein.swift||KraftLeiste/testZustaende KraftLeiste/testAndereBlaetter KraftLeiste/testDoppeltipp KraftLeiste/testNeustartUndLoeschen KraftLeiste/testDatenwechsel KraftLeiste/testGrosseSchrift
App/Bereiche/Training/TrainingAblauf.swift||KraftLeiste/testZustaende KraftLeiste/testAndereBlaetter KraftLeiste/testEntwuerfe KraftLeiste/testDoppeltipp KraftLeiste/testNeustartUndLoeschen KraftLeiste/testDatenwechsel KraftLeiste/testZweiterStart
App/Bereiche/Training/KraftAbschluss.swift||KraftLeiste/testEntwuerfe Kraft/testAbschluss Kraft/testRoutineAnpassen Kraft/testAbschlussOhneRoutine Kraft/testAbschlussGross Ablauf/testKrafttrainingVonAnfangBisEnde
App/Bereiche/Training/KraftErgebnis.swift||Kraft/testAbschluss Kraft/testRoutineAnpassen Kraft/testAbschlussOhneRoutine Kraft/testAbschlussGross Ablauf/testKrafttrainingVonAnfangBisEnde
App/Bereiche/Training/TrainingsfotosKanarie.swift|kanarie|
App/Bereiche/Training/Teil*||Kraft/testTeilenVorschau Kraft/testTeilenFertig Kraft/testTeilenSchatten Kraft/testTeilenOhneFoto Kraft/testTeilenOhnePlatz Kraft/testTeilenSofortZu Kraft/testTeilenHaengt Kraft/testTeilenBlatt Kraft/testTeilenGross Kraft/testAbschlussfoto
App/Bereiche/Training/KraftFotokarte.swift||Kraft/testAbschlussfoto Kraft/testAbschlussfotoSofortZu Kraft/testAbschluss Kraft/testAbschlussGross
App/Bereiche/Training/TrainingsfotosEinstellungen.swift||Kraft/testTrainingsfotosEinstellungen Kraft/testTrainingsfotosVerlauf Kraft/testTrainingsfotosGross
App/Bereiche/Training/TrainingsfotosBeispiel.swift||Kopfleiste/testTraining Kraft/testTeilenVorschau
App/Bereiche/Training/Fotosicherung.swift||Kraft/testTrainingsfotoInFotosSichern Kraft/testFotoSofortZu Kraft/testFristGenauEinmal Kraft/testFehlerUnterTeilen Kraft/testTeilenSofortZu Kraft/testTeilenFertig Kraft/testTeilenHaengt
App/Bereiche/Training/FotoGross.swift||Kraft/testTrainingsfotoInFotosSichern Kraft/testFotoSofortZu Kraft/testFristGenauEinmal Kraft/testFehlerUnterTeilen Kraft/testTrainingsfotosGross
App/Bereiche/Training/Fotostreifen.swift||Kraft/testTrainingsfotosImDetail Kraft/testTeilenFertig
App/Bereiche/Training/Trainingsfotos*||Kraft/testTrainingsfotos Kraft/testTrainingsfotosFehler Kraft/testAuswahlNachDemLoeschen Kraft/testFristGenauEinmal Kraft/testTrainingsfotosGross Kopfleiste/testTraining
App/Bereiche/Training/TrainingKamera.swift||Kraft/testTrainingsfotos Kraft/testTrainingsfotosFehler Kraft/testWiederholungenNachDerKamera
App/Bereiche/Training/Kamera*||Kraft/testTrainingsfotos Kraft/testTrainingsfotosFehler
App/Bereiche/Training/Foto*||Kraft/testTrainingsfotos Kraft/testTrainingsfotosFehler Kraft/testAbschlussfotoSofortZu Kraft/testTrainingsfotosGross
App/Bereiche/Training/KraftAnzeige.swift||Kraft/testInsel Unterseiten/testLiveAktivitaet KraftLeiste/testNeustartUndLoeschen KraftLeiste/testDatenwechsel
App/Bereiche/Training/KraftUhr.swift||Uebungen/testGeraet Uebungen/testNurAufDerUhr Uebungen/testUhrAntwortetNicht Kraft/testErstPlayDannHaken
App/Bereiche/Training/KraftFern.swift||Kraft/testInsel
App/Bereiche/Training/KraftEinstellungen.swift||Kraft/testEinstellungen Kraft/testTrainingsfotosEinstellungen
App/Bereiche/Training/KraftKonfetti.swift||Kraft/testAbschluss Kraft/testAbschlussGross
App/Bereiche/Training/TrainingDetailView.swift||Kraft/testRoutineAnpassen Unterseiten/testTrainingsseiten
App/Bereiche/Training/KraftRoutineAnpassen.swift||Kraft/testAbschluss Kraft/testRoutineAnpassen Kraft/testAbschlussOhneRoutine Kraft/testAbschlussGross Ablauf/testKrafttrainingVonAnfangBisEnde
App/Bereiche/Training/Kraft*||Kraft/testErstPlayDannHaken Kraft/testDoppeltippZaehltEinmal Kraft/testPauseAendern Kraft/testRueckblickUndNotizen Kraft/testPausierenUndUeberspringen Kraft/testTippenUndAusfuellen Kraft/testGrosseSchrift Kraft/testAbschluss Kraft/testRoutineAnpassen Ablauf/testKrafttrainingVonAnfangBisEnde
App/Bereiche/Training/*||Ablauf/testKrafttrainingVonAnfangBisEnde Unterseiten/testTrainingsseiten
App/Bereiche/Wecker/*|kanarie|Wecker/testHauptseiten Wecker/testStellenAendernAusschalten
App/Kern/Wecker*|kanarie|Wecker/testHauptseiten Wecker/testStellenAendernAusschalten
App/Kern/AlarmKitDienst.swift|kanarie|Wecker/testStellenAendernAusschalten
App/Weckton.wav||Wecker/testStellenAendernAusschalten
App/Bereiche/Zyklus/*|kanarie|Zyklus/testKanarie Zyklus/testBilder Zyklus/testEinstiege
App/Kern/ZyklusStand.swift|kanarie|Zyklus/testKanarie Zyklus/testEinstiege
App/Kern/FoodSearch.swift||Ablauf/testMahlzeitEintragen
App/Kern/WeatherService.swift||Bilder/testWetter
App/Kern/AppRouter.swift|gemeinsam|KraftLeiste/testAndereBlaetter Ablauf/testPlusMenue Ablauf/testDetailsVonHeute
App/Kern/RootView.swift|gemeinsam|KraftLeiste/testAndereBlaetter Ablauf/testPlusMenue Ablauf/testDetailsVonHeute
App/Kern/AppModel.swift|kanarie gemeinsam|Ablauf/testMahlzeitEintragen Ablauf/testDetailsVonHeute
App/Kern/LocalStore.swift|kanarie gemeinsam|Ablauf/testMahlzeitEintragen Ablauf/testDetailsVonHeute
App/Kern/*|gemeinsam|Ablauf/testMahlzeitEintragen Ablauf/testDetailsVonHeute
App/LichtstandApp.swift|gemeinsam|Ablauf/testErsterStartOhneDaten Ablauf/testDetailsVonHeute
App/Assets.xcassets/*|gemeinsam|Ablauf/testDetailsVonHeute
*/Sources/LichtstandKit/Modelle/KraftAktivitaet.swift||Kraft/testInsel Unterseiten/testLiveAktivitaet
*/Sources/LichtstandKit/Ablauf/Notizentwurf.swift||KraftLeiste/testAndereBlaetter Kraft/testRueckblickUndNotizen
*/Sources/LichtstandKit/Ablauf/Trainingsleiste.swift||KraftLeiste/testZustaende KraftLeiste/testLeerUndAllesErledigt
*/Sources/LichtstandKit/Ablauf/Blattwechsel.swift|gemeinsam|KraftLeiste/testAndereBlaetter Aktionen/testVorschlagUebernehmenUndZuruecknehmen
*/Sources/LichtstandKit/Planbau/*|kanarie|PlanErstellen/testMitKI PlanErstellen/testVorlage PlanErstellen/testSelbstBauen
*/Sources/LichtstandKit/Daten/Trennstellen.swift||KIServer/testTrennstellen
*/Sources/LichtstandKit/Daten/Uebung*||Uebungen/testListeSucheFilterUndDetail
*/Sources/LichtstandKit/*/Zyklus*|kanarie|Zyklus/testKanarie Zyklus/testBilder
*/Sources/LichtstandKit/*/Befund*|kanarie|Labor/testKanarie Dokumente/testBefundAuslesen Dokumente/testWaagenApp
*/Sources/LichtstandKit/*/Koerper[wsf]*|kanarie|Labor/testKanarie Dokumente/testKoerperwerte Dokumente/testKoerperwertInHealth
*/Sources/LichtstandKit/*/Labor*|kanarie|Labor/testKanarie Labor/testSeiten
*/Sources/LichtstandKit/Daten/Ablage.swift|kanarie|Ablauf/testEinstellungenUnterseiten Ablauf/testMahlzeitEintragen
*/Sources/LichtstandKit/Daten/Conversation*|kanarie|Gespraeche/testListe
*/Sources/LichtstandKit/Daten/Gedaechtnis.swift|kanarie|Gespraeche/testKanarie Gespraeche/testGedaechtnis
*/Sources/LichtstandKit/Daten/CheckIn*|kanarie|CheckIn/testListe
*/Sources/LichtstandKit/Daten/Essensschaetzung.swift|kanarie|KIServer/testEssenKanarie KIServer/testEssenSchaetzen
*/Sources/LichtstandKit/Daten/ResearchCard.swift|kanarie|Recherche/testSuchen
*/Sources/LichtstandKit/Daten/WebFindings.swift|kanarie|Recherche/testSuchen
*/Sources/LichtstandKit/*|kanarie gemeinsam|Ablauf/testMahlzeitEintragen Ablauf/testDetailsVonHeute
*/LichtstandHealth/*|gemeinsam|Ablauf/testAppleHealthVerbinden
Packages/LichtstandKit/*|gemeinsam|Ablauf/testMahlzeitEintragen Ablauf/testDetailsVonHeute
'
KANARIE=KIServer/testKanarie
# Unbekanntes und reine Bau-Fragen: ein kurzer Test, denn jeder baut App, Watch und Widgets.
BAU=Ablauf/testDetailsVonHeute
# So viele Tests aus der Zuordnung. Vom PR geänderte Tests und die Kanarienprobe kommen immer alle dazu, Scripts/teile.sh verteilt sie
# notfalls auf mehrere Mac-Jobs. Aus der Zuordnung kommt nur hinzu, was noch in den ersten passt.
HOECHSTENS=6

if [ "${1:-}" = liste ]; then
  { echo "$KANARIE $BAU"; cut -d'|' -f3 <<<"$ZUORDNUNG"; } | tr ' ' '\n' | grep . | sort -u; exit 0
fi

# Setzt muster, merker und tests zu einer Datei, scheitert ohne Treffer.
zuordnen() {
  while IFS='|' read -r muster merker tests; do
    [ -n "$muster" ] || continue
    # shellcheck disable=SC2254
    case "$1" in $muster) return 0 ;; esac
  done <<<"$ZUORDNUNG"
  return 1
}
if [ "${1:-}" = merker ]; then
  shift; for datei in "$@"; do zuordnen "$datei" || merker=unbekannt; echo "$datei|$merker"; done; exit 0
fi

ende() { echo "$1" >&2; exit 2; }
basis=${1:-} stand=${2:-HEAD}
[ -n "$basis" ] || ende "Aufruf: Scripts/auswahl.sh <Basis> [Stand]"
git rev-parse --verify --quiet "$basis^{commit}" >/dev/null || ende "Basis „$basis“ gibt es nicht. Vorher git fetch?"
git rev-parse --verify --quiet "$stand^{commit}" >/dev/null || ende "Stand „$stand“ gibt es nicht. Vorher git fetch?"
if [ "$stand" = HEAD ]; then branch=$(git branch --show-current); else branch=${stand#origin/}; fi
dateien=$(git -c core.quotePath=false diff --name-only --no-renames "$basis...$stand" --) || ende "Der Vergleich ging nicht."
[ -n "$dateien" ] || { echo "Gegen $basis ist nichts geändert."; exit 0; }

enthaelt() { case " $1 " in *" $2 "*) return 0 ;; esac; return 1; }
gibt_es() { git grep -qE "^ *func +${1#*/}\(\)" "$stand" -- UITests; }
# Tests, deren Zeilen der Stand gegen die Basis ändert.
geaenderte_tests() {
  git diff -U0 --no-renames "$basis...$stand" -- "$1" | sed -nE 's/^@@ -[0-9,]+ \+([0-9]+)(,([0-9]+))? @@.*/\1 \3/p' >"$tmp/zeilen"
  git show "$stand:$1" 2>/dev/null | awk '
    NR == FNR { n++; von[n] = $1; bis[n] = $1 + ($2 == "" || $2 == 0 ? 1 : $2) - 1; next }
    /^[^\/]*(class|extension) +[A-Za-z0-9_]+/ { k = $0; sub(/^.*(class|extension) +/, "", k); sub(/[^A-Za-z0-9_].*/, "", k); test = "" }
    /^ *(@[A-Za-z]+ +|private +|fileprivate +|static +)*(func|init|var|let) *[A-Za-z0-9_]*/ && /^ ? ? ? ?[^ ]/ { test = ""
      if ($0 ~ /^ *func +test[A-Za-z0-9_]*\(\)/) { test = $0; sub(/^ *func +/, "", test); sub(/\(.*/, "", test) } }
    test != "" && k ~ /Tests$/ { for (i = 1; i <= n; i++) if (FNR >= von[i] && FNR <= bis[i]) { t = k; sub(/Tests$/, "", t); if (!da[test]++) print t "/" test } }' "$tmp/zeilen" -
}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

eigene="" zugeordnet="" pflicht="" gemeinsam="" unbekannt="" archiv="" uhr="" mac="" ohne_test=""
while IFS= read -r datei; do
  if ! zuordnen "$datei"; then unbekannt="$unbekannt  $datei"$'\n'; mac=1; continue; fi
  enthaelt "$merker" linux && continue
  enthaelt "$merker" archiv && archiv=1
  [ "$merker" = archiv ] && [ -z "$tests" ] && continue
  if enthaelt "$merker" uhr; then uhr=1; continue; fi
  mac=1
  enthaelt "$merker" kanarie && pflicht=$KANARIE
  enthaelt "$merker" gemeinsam && gemeinsam="$gemeinsam  $datei"$'\n'
  if [[ $datei == UITests/* ]]; then
    neu=$(geaenderte_tests "$datei"); eigene="$eigene $neu"
    [ -n "$neu" ] || [ -n "$tests" ] || ohne_test="$ohne_test  $datei"$'\n'
  fi
  # Je Datei zuerst der wichtigste Test, die übrigen danach.
  nummer=0; for test in $tests; do nummer=$((nummer + 1)); echo "$nummer $test" >>"$tmp/tests"; done
done <<<"$dateien"
[ ! -f "$tmp/tests" ] || zugeordnet=$(sort -s -n -k1,1 "$tmp/tests" | cut -d' ' -f2)

echo "Geändert gegen $basis: $(grep -c . <<<"$dateien") Dateien"
if [ -z "$mac$archiv$uhr" ]; then echo "Kein Mac nötig, Linux prüft alles davon."; exit 0; fi

auswahl="" zahl=0 aus_liste=0 weg="" fehlt=""
nimm() {  # Aufruf: nimm <Test> [Grenze für alle]
  if enthaelt "$auswahl" "$1" || enthaelt "$weg" "$1"; then return 1; fi
  if ! gibt_es "$1"; then enthaelt "$fehlt" "$1" || fehlt="$fehlt $1"; return 1; fi
  if [ $zahl -ge "${2:-9999}" ]; then weg="$weg $1"; return 1; fi
  auswahl="$auswahl $1"; zahl=$((zahl + 1))
}
je_job=$(sed -n 's/^JE_JOB=//p' Scripts/teile.sh)
# Gespraeche, Labor und Zyklus haben eigene Proben, sie zählen wie die Pflicht.
for test in $pflicht $(tr ' ' '\n' <<<"$zugeordnet" | grep -E 'Kanarie$'); do nimm "$test"; done
for test in $eigene; do nimm "$test"; done
for test in $zugeordnet; do
  if [ $aus_liste -ge $HOECHSTENS ]; then enthaelt "$auswahl$weg" "$test" || weg="$weg $test"; else nimm "$test" "$je_job" && aus_liste=$((aus_liste + 1)); fi
done
[ -z "$mac" ] || [ $zahl -gt 0 ] || nimm "$BAU" "$je_job"

[ -z "$pflicht" ] || echo "Daten an Claude, Server oder Export berührt: testKanarie ist Pflicht."
[ -z "$gemeinsam" ] || printf 'Gemeinsame Dateien, hier nur Bau und wenige Tests, der Rest im Endstand:\n%s' "$gemeinsam"
[ -z "$unbekannt" ] || printf 'Nicht in der Zuordnung, passende Tests selbst wählen (und in Scripts/auswahl.sh eintragen):\n%s' "$unbekannt"
[ -z "$ohne_test" ] || printf 'Testdatei ohne erkennbar geänderten Test, etwa nur Hilfsfunktionen. Betroffene Tests selbst wählen:\n%s' "$ohne_test"
[ -z "$fehlt" ] || echo "Auf diesem Stand nicht vorhanden:$fehlt"
[ -z "$weg" ] || echo "Erst im Endstand:$weg"
if [ -z "$uhr" ] && Scripts/uhrbilder.sh betrifft <<<"$dateien"; then echo "Watch-Bilder: Die Watch-App benutzt etwas davon. Sie kommen in der Vorprobe im Endstand. Ändert sich ihr Aussehen, schon jetzt \"WatchBilder\" in die Liste."; fi
echo
if [ $zahl -gt 0 ]; then
  jobs=$(((zahl + je_job - 1) / je_job))
  echo "Vorschlag, $zahl Tests in $jobs Mac-Job$([ $jobs = 1 ] || echo s), geschätzt $((jobs * 8 + zahl * 2)) Mac-Minuten (Annahme: 8 je Job für Start und Bau, 2 je Test):"
  for test in $auswahl; do echo "  $test"; done
  [ $zahl = 1 ] || git show "$stand:Scripts/teile.sh" 2>/dev/null | grep -q '^JE_JOB=' || echo "Achtung: Dieser Stand kennt gemeinsame Mac-Jobs noch nicht und baute für jeden Test neu. Erst die Basis mit Scripts/teile.sh hereinholen."
fi
[ -z "$uhr" ] || echo "Vorschlag: WatchBilder, nur Bau und Watch-Bilder in einem eigenen Mac-Job, geschätzt 23 Mac-Minuten."
[ -z "$archiv" ] || echo "Vorschlag: das Archiv, 7 bis 10 Mac-Minuten."
[ -z "$uhr" ] || git show "$stand:Scripts/teile.sh" 2>/dev/null | grep -q '^NUR_BILDER=' || echo "Achtung: Dieser Stand kennt WatchBilder noch nicht. Erst die Basis mit Scripts/teile.sh hereinholen."
echo
[ -z "$uhr" ] || auswahl="$auswahl WatchBilder"
# Ein Branchname darf Zeichen enthalten, die die Shell deutet.
ref=${branch:-DEIN-BRANCH}
[[ $ref =~ ^[A-Za-z0-9._/-]+$ ]] || ref="'$(sed "s/'/'\\\\''/g" <<<"$ref")'"
teile=$(tr ' ' '\n' <<<"$auswahl" | grep . | sed 's/.*/"&"/' | paste -sd, -)
echo "gh workflow run ci.yml --ref $ref -f 'teile=[$teile]'${archiv:+ -f archiv=true}"
echo "Erst starten, wenn Linux grün und der Code geprüft ist."
