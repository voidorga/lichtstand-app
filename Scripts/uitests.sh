#!/usr/bin/env bash
# Bedient die App im iPhone-Simulator und holt die Bilder aus dem Testergebnis. Aufruf: Scripts/uitests.sh <DerivedData> <Zielordner> [Testklasse, z. B. LichtstandUITests/AblaufTests]
set -uo pipefail
data=$1; out=$2; mkdir -p "$out"
runs=("${3:+-only-testing:$3}")
# Nur Wegwerf-Branch: „Gespraeche/testKanarie“ startet die ganze Auswahl zum Plus-Menü. Auf iOS 27 läuft nur, was das Menü bedient, das Schließen dreimal.
neu=""; xcodebuild -version | grep -q "Xcode 27" && neu=ja
[ "${3:-}" = LichtstandUITests/GespraecheTests/testKanarie ] && runs=("-only-testing:LichtstandUITests/GespraecheTests/testKanarie -only-testing:LichtstandUITests/AblaufTests/testPlusSchliessen -only-testing:LichtstandUITests/AblaufTests/testPlusMenue -only-testing:LichtstandUITests/AblaufTests/testPlusKnoepfe -only-testing:LichtstandUITests/AblaufTests/testPlusRueckgaengig -only-testing:LichtstandUITests/AblaufTests/testPlusRueckgaengigGross -only-testing:LichtstandUITests/AblaufTests/testPlusDoppeltippAufKapsel -only-testing:LichtstandUITests/AblaufTests/testPlusDoppeltippAufPlus -only-testing:LichtstandUITests/AblaufTests/testPlusUeberMitternacht -only-testing:LichtstandUITests/AblaufTests/testPlusBleibtNachDoppeltipp -only-testing:LichtstandUITests/AblaufTests/testPlusGegenprobe")
[ -n "$neu" ] && runs=("-only-testing:LichtstandUITests/AblaufTests/testPlusSchliessen -test-iterations 3" "-only-testing:LichtstandUITests/AblaufTests/testPlusBleibtNachDoppeltipp -test-iterations 5" "-only-testing:LichtstandUITests/AblaufTests/testPlusGegenprobe" "-only-testing:LichtstandUITests/AblaufTests/testPlusMenue -only-testing:LichtstandUITests/AblaufTests/testPlusKnoepfe -only-testing:LichtstandUITests/AblaufTests/testPlusDoppeltippAufPlus -only-testing:LichtstandUITests/AblaufTests/testPlusDoppeltippAufKapsel")
# Den Rechte-Dialog gibt es je Simulator nur einmal: Wer ihn ein zweites Mal braucht, läuft danach im zurückgesetzten.
[ "${3:-}" = LichtstandUITests/ZyklusTests ] && runs+=("-only-testing:LichtstandUITests/ZyklusAblehnenTests")
# Einzige Tests am echten Kalender von iOS, deshalb für sich im zurückgesetzten Simulator. Sie laufen vor den Kalenderseiten auf dem kleinen iPhone, so dauern beide Teile gleich lang.
real=-only-testing:LichtstandUITests/KalenderEchtTests
[ "${3:-}" = LichtstandUITests/KalenderKleinTests ] && runs=("$real")
# „KIServerKlein“, „EigeneKIKlein“ und „RechercheKlein“ sind dieselben Seiten nur auf dem kleinen iPhone, beides zusammen dauert zu lange.
[[ "${3:-}" =~ ^LichtstandUITests/(KIServer|EigeneKI|Recherche)KleinTests$ ]] && runs=()
phone=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=[(x['name'],x['udid']) for r,l in json.load(sys.stdin)['devices'].items() if 'iOS' in r for x in l]
for want in ('iPhone 18 Pro','iPhone 17 Pro','iPhone 17','iPhone 16 Pro'):
    for name,udid in reversed(d):
        if name==want: print(udid); raise SystemExit
raise SystemExit('Kein iPhone-Simulator')") || exit 1
export_pictures() {  # Bilder aus ergebnis.xcresult, Aufruf: export_pictures <Vorsilbe>
  xcrun xcresulttool export attachments --path ergebnis.xcresult --output-path roh >/dev/null && python3 - "$out" "${1:-}" <<'PY'
import json, re, shutil, sys
for test in json.load(open('roh/manifest.json')):
    for item in test['attachments']:
        if not item['suggestedHumanReadableName'].endswith('.png'): continue
        name = re.sub(r'_\d+_[0-9A-F-]{36}(?=\.png$)', '', item['suggestedHumanReadableName'])
        shutil.copy('roh/' + item['exportedFileName'], f"{sys.argv[1]}/{sys.argv[2]}{name}")
PY
}
crash_reports() { find "$HOME/Library/Logs/DiagnosticReports" -name 'Lichtstand*' -newer "$start" 2>/dev/null; }
# Jedes Ergebnis steht sofort im Protokoll: Bricht die Zeitgrenze den Lauf ab, sind die fertigen trotzdem zu sehen.
live() { tee -a uitests.log | { grep --line-buffered -oE "Test Case .*(passed|failed) \(.*" || true; }; }
# Kommt die App nicht zur Ruhe, schweigt das Protokoll. Dann zeigt eine Stichprobe, was sie gerade tut, höchstens fünf je Durchgang.
watch_quiet() {
  local pid n=0
  while [ $n -lt 5 ]; do
    sleep 15; pid=$(pgrep -x Lichtstand | head -1)
    [ -n "$pid" ] && [ -f durchgang.log ] && [ $(($(date +%s) - $(stat -f %m durchgang.log))) -gt 40 ] || continue
    n=$((n + 1)); { echo "--- $(date +%T) Protokoll still, letzte Zeile: $(tail -n 1 durchgang.log | cut -c1-200)"; sample "$pid" 3 2>/dev/null | sed -n '/^Call graph:/,/^Total number/p' | head -150; } >> haenger.log
  done
}
run_once() {  # Aufruf: run_once <Vorsilbe> <Testauswahl …>, das Protokoll nur dieses Durchgangs steht in durchgang.log
  local prefix=$1 code guard; shift
  watch_quiet & guard=$!
  rm -rf ergebnis.xcresult roh
  xcodebuild test-without-building -xctestrun "$(ls "$data"/Build/Products/*.xctestrun | head -1)" -destination "id=$phone" \
    "$@" -resultBundlePath ergebnis.xcresult 2>&1 | tee durchgang.log | live; code=${PIPESTATUS[0]}
  kill "$guard" 2>/dev/null; wait "$guard" 2>/dev/null
  export_pictures "$prefix"
  return $code
}
# Eine Auswahl, die xcodebuild nicht kennt, übergeht es. Ein Durchgang ohne bestandenen Test hat nichts geprüft.
geprueft() {
  grep -q "Test Case .* passed" durchgang.log || { echo "::error title=Nichts geprüft::In einem Durchgang hat kein einziger Test bestanden."; result=1; }
}
# Konnte der Simulator die App nicht starten oder hing XCTest, laufen genau diese Tests einmal neu. Ein Fehler oder Absturz der App bleibt sofort rot.
run_tests() {
  local prefix=$1 tests arg options=(); shift
  run_once "$prefix" "$@" && { geprueft; return; }
  # Andere Vorgaben, etwa dreimal hintereinander, gelten auch für die Wiederholung.
  for arg in "$@"; do [[ "$arg" == -only-testing:* ]] || options+=("$arg"); done
  tests=$("$(dirname "$0")/wiederholbar.sh" durchgang.log)
  if [ -z "$tests" ] || [ -n "$(crash_reports)" ]; then result=1; return; fi
  sed -nE -e 's/^START (.*)/::warning title=Simulator konnte die App nicht starten::\1 läuft einmal neu. Häuft sich das, ist der Mac überlastet oder die App startet zu langsam./p' \
    -e 's/^HAENGER (.*)/::warning title=XCTest hing::\1 läuft einmal neu, weil schon vor dem Fehler jeder Schritt eine Minute dauerte. Scheitert er wieder, liegt es an der App./p' <<<"$tests"
  if run_once "$prefix" $(awk '{ print "-only-testing:" $2 }' <<<"$tests") ${options[@]+"${options[@]}"}; then geprueft; else result=1; fi
}
result=0; : > uitests.log; rm -f haenger.log durchgang.log; start=$(mktemp)
for ((n = 0; n < ${#runs[@]}; n++)); do
  if [ -z "$neu" ] && [ "$n" -gt 0 ] || [[ "${runs[$n]}" == "$real"* ]]; then xcrun simctl shutdown "$phone" 2>/dev/null; xcrun simctl erase "$phone"; fi
  xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b >/dev/null
  [ -n "$neu" ] && sleep 120
  xcrun simctl status_bar "$phone" override --time 9:41 --batteryState charged --batteryLevel 100
  if [[ "${runs[$n]}" == "$real"* ]]; then
    # Auch für einen einzelnen Test daraus. Das Recht vergibt simctl nur an eine App, die schon da ist.
    app=$(ls -d "$data"/Build/Products/*-iphonesimulator/Lichtstand.app | head -1)
    xcrun simctl install "$phone" "$app" && xcrun simctl privacy "$phone" grant calendar "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")"
  fi
  run_tests "" ${runs[$n]}
done
# Nur Wegwerf-Branch: Menü und Schließen mit „Bewegung reduzieren“.
if [ -z "$neu" ] && [ "${3:-}" = LichtstandUITests/GespraecheTests/testKanarie ]; then
  xcrun simctl spawn "$phone" defaults write com.apple.Accessibility ReduceMotionEnabled -bool true
  xcrun simctl shutdown "$phone"; xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b >/dev/null
  run_tests ruhig- -only-testing:LichtstandUITests/AblaufTests/testPlusSchliessen -only-testing:LichtstandUITests/AblaufTests/testPlusMenue
fi
# Zyklus-, Labor-, Änderungs-, Wecker- und Gesprächsseiten und der Notrufhinweis zusätzlich auf dem kleinsten vorhandenen iPhone.
pages=()
case "${3:-}" in
  LichtstandUITests/ZyklusTests) pages=(-only-testing:LichtstandUITests/ZyklusTests/testBilder -only-testing:LichtstandUITests/ZyklusTests/testEinstiege) ;;
  LichtstandUITests/LaborTests) pages=(-only-testing:LichtstandUITests/LaborTests/testSeiten) ;;
  LichtstandUITests/BilderTests) pages=(-only-testing:LichtstandUITests/BilderTests/testUebersichtskarten) ;;
  LichtstandUITests/AblaufTests) for t in testHinweisSichtbar testPlusMenue testPlusSchliessen testPlusBleibtNachDoppeltipp testPlusRueckgaengig testPlusRueckgaengigGross; do pages+=("-only-testing:LichtstandUITests/AblaufTests/$t"); done ;;
  LichtstandUITests/AktionenTests) for t in testSeiten testCoachTraegtEin testRueckfrageUndFehler testHinweisUeberAktionszeile testHinweisBeiAblehnung; do pages+=("-only-testing:LichtstandUITests/AktionenTests/$t"); done ;;
  LichtstandUITests/KIServerKleinTests) pages=(-only-testing:LichtstandUITests/KIServerTests/testLangerVerlauf -only-testing:LichtstandUITests/KIServerTests/testGroessteSchrift -only-testing:LichtstandUITests/KIServerTests/testGrosseSchriftMitTastatur -only-testing:LichtstandUITests/KIServerTests/testOhneServerGespraech -only-testing:LichtstandUITests/KIServerTests/testEinrichtung -only-testing:LichtstandUITests/KIServerTests/testKarten -only-testing:LichtstandUITests/KIServerTests/testHinweisMitClaude -only-testing:LichtstandUITests/KIServerTests/testKleineSeiten -only-testing:LichtstandUITests/KIServerTests/testEssenNotfall -only-testing:LichtstandUITests/KIServerTests/testNotrufSteht -only-testing:LichtstandUITests/KIServerTests/testHinweisMitTastatur -only-testing:LichtstandUITests/KIServerTests/testModellNichtVerfuegbar -only-testing:LichtstandUITests/KIServerTests/testZugangFehlt -only-testing:LichtstandUITests/KIServerTests/testZurueckgezogenGross) ;;
  LichtstandUITests/EigeneKIKleinTests) for t in testEinrichtenUndVerbinden testUebersicht testGrosseSchrift testGroessteSchrift testAnleitungen testAblehnungenDesServers; do pages+=("-only-testing:LichtstandUITests/EigeneKITests/$t"); done ;;
  LichtstandUITests/FremdeAenderungTests) for t in testPlanUebernehmenUndZurueck testKonflikt testOhneNachfrage testHinweisZurueckgenommen testRechte testRechtNichtBestaetigt testGroessteSchrift; do pages+=("-only-testing:LichtstandUITests/FremdeAenderungTests/$t"); done ;;
  LichtstandUITests/KIEssenSeitenTests) for t in KIEssenSeitenTests/testBlattGross KIEssenTests/testFotoFehler KIEssenSeitenTests/testSchaetzseite KIEssenSeitenTests/testTrotzdemSchaetzen KIEssenSeitenTests/testLaborwortGeaendert; do pages+=("-only-testing:LichtstandUITests/$t"); done ;;
  LichtstandUITests/GespraecheTests) for t in testVertraulich testVertraulichOhneNetz testVertraulichBleibt testZurueckgelegtBleibtLesbar testDiagramm testMerken testUngelesen testFremderTextAendertNichts testGedaechtnis; do pages+=("-only-testing:LichtstandUITests/GespraecheTests/$t"); done ;;
  LichtstandUITests/GespraecheBilderTests) for t in testSeiten testGrosseSchrift testEngeStellen testGespeichert testUnlesbar; do pages+=("-only-testing:LichtstandUITests/GespraecheBilderTests/$t"); done ;;
  LichtstandUITests/RechercheKleinTests) for t in testSuchen testNotfall testZustaende testGrosseSchrift testTastatur; do pages+=("-only-testing:LichtstandUITests/RechercheTests/$t"); done ;;
  LichtstandUITests/CheckInTests) for t in testAnlegen testListe testMitteilungAngetippt testOffenerCheckIn testKarten testKnopfVerdecktNichts testGrosseSchrift testGrossImGespraech; do pages+=("-only-testing:LichtstandUITests/CheckInTests/$t"); done ;;
  LichtstandUITests/WeckerTests) pages=(-only-testing:LichtstandUITests/WeckerTests/testHauptseiten -only-testing:LichtstandUITests/WeckerTests/testAbgelehnt -only-testing:LichtstandUITests/WeckerTests/testFehler) ;;
  LichtstandUITests/KalenderKleinTests) for t in testPlanLandetImKalender testEinschaltenUndBehalten testZustimmung testAssistentLiestTermine testBefehlImTermin testZustaende testFehlt testFehltNebenGleichemNamen testPlaeneUnlesbar testGrosseSchrift; do pages+=("-only-testing:LichtstandUITests/KalenderTests/$t"); done ;;
  LichtstandUITests/GespraecheTests/testKanarie) [ -z "$neu" ] && pages=(-only-testing:LichtstandUITests/AblaufTests/testPlusBleibtNachDoppeltipp -only-testing:LichtstandUITests/AblaufTests/testPlusSchliessen -only-testing:LichtstandUITests/AblaufTests/testPlusMenue -only-testing:LichtstandUITests/AblaufTests/testPlusRueckgaengigGross) ;;
  *) pages=() ;;
esac
if [ ${#pages[@]} -gt 0 ]; then
  small=""
  # Labor, Änderungen und Notrufhinweis auf 375 Punkt Breite; fehlt das Gerät im Simulator, wird es angelegt.
  [ "${3:-}" != LichtstandUITests/ZyklusTests ] && small=$(xcrun simctl create Lichtstand-375 "iPhone SE (3rd generation)" 2>/dev/null)
  [ -n "$small" ] || small=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d={x['name']:x['udid'] for r,l in json.load(sys.stdin)['devices'].items() if 'iOS' in r for x in l}
print(next((d[n] for n in ('iPhone SE (3rd generation)','iPhone 16e','iPhone 17e','iPhone 13 mini') if n in d), ''))")
  if [ -n "$small" ]; then
    echo "Kleines iPhone: $(xcrun simctl list devices | grep "$small" | sed -E 's/ *\(.*//; s/^ *//')"
    xcrun simctl shutdown "$phone"; phone=$small
    xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b >/dev/null
    xcrun simctl status_bar "$phone" override --time 9:41 --batteryState charged --batteryLevel 100
    run_tests klein- "${pages[@]}"
    # Hier kam die App einmal nicht zur Ruhe, die Ursache ist offen. Deshalb dreimal, beim ersten Fehler ist Schluss.
    [ "${3:-}" = LichtstandUITests/KIEssenSeitenTests ] && run_tests klein- -only-testing:LichtstandUITests/KIEssenSeitenTests/testPlatz -test-iterations 3 -run-tests-until-failure
  else echo "::error::Kein kleines iPhone im Simulator, die Tests dafür liefen nicht"; result=1; fi
fi
grep -E "Test Case .*failed|: error:" uitests.log | sed -E 's/^.*(UITests\/)/\1/' | sort -u
"$(dirname "$0")/ruhe.sh" uitests.log
"$(dirname "$0")/tipps.sh" uitests.log || result=1
# Für den Fall, dass gar kein Durchgang lief.
grep -q "Test Case .* passed" uitests.log || { echo "::error title=Nichts geprüft::Kein einziger Test hat bestanden. Stimmt die Auswahl „${3:-}“?"; result=1; }
ls "$out" | wc -l
# Bei Rot die Ursache ins Protokoll holen. Das Protokoll ist öffentlich, deshalb ohne Rechner- und Nutzernamen.
if [ $result -ne 0 ]; then
  {
    echo "--- Ende von uitests.log"; tail -n 120 uitests.log
    [ -f haenger.log ] && { echo "--- Stichproben, während das Protokoll still war"; tail -n 400 haenger.log; }
    pid=$(pgrep -x Lichtstand | head -1)
    if [ -n "$pid" ]; then echo "--- Die App läuft noch, Stichprobe ihrer Aufrufe"; sample "$pid" 3 2>/dev/null | sed -n '/^Call graph:/,/^Total number/p' | head -150; fi
    echo "--- Absturzberichte seit Testbeginn"
    crash_reports | head -2 | while read -r report; do head -c 12000 "$report"; echo; done
  } | sed -E -e "s#$HOME#~#g" -e 's#/Users/[^/ "]+#/Users/x#g' -e "s#$(hostname)#rechner#g" -e "s#$(hostname -s)#rechner#g"
fi
exit $result
