#!/usr/bin/env bash
# Beispiele für Scripts/teile.sh, je Ereignis, und für alles, was daran hängt: gelaufen.sh, uhrbilder.sh, auswahl.sh, textstand.sh und den Commit-Status. Läuft ohne GitHub, Scripts/pruefe.sh ruft es auf.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0

# Aufruf: fall <Ereignis> <Aktion> <Label> <teile> <erwartet: „Teile|alle“ oder „Fehler“> [Basis des PR, sonst main]
fall() {
  local out got
  if out=$(EREIGNIS=$1 AKTION=$2 LABEL=$3 TEILE=$4 BASIS=${6-main} Scripts/teile.sh 2>/dev/null); then
    got="$(grep '^liste=' <<<"$out" | grep -o '"teil":"[^"]*"' | cut -d'"' -f4 | tr '\n' ' ' | sed 's/ $//')|$(sed -n 's/^alle=//p' <<<"$out")"
  else got=Fehler; fi
  [ "$got" = "$5" ] || { echo "Ereignis '$1' '$2' '$3' teile='$4': erwartet '$5', bekommen '$got'"; fail=1; }
}
alle=$(sed -n 's/^ALLE="\(.*\)"$/\1/p' Scripts/teile.sh)
[ -n "$alle" ] || { echo "ALLE in Scripts/teile.sh nicht gefunden"; exit 1; }

fall push "" "" "" "|false"
fall pull_request opened "" "" "|false"
fall pull_request synchronize "" "" "|false"
fall pull_request reopened "" "" "|false"
fall pull_request labeled alle-teile "" "$alle|true"
fall pull_request labeled bug "" "|false"
# Der volle Lauf gehört nur an einen PR nach main. Ohne das Label ist die Basis egal.
fall pull_request labeled alle-teile "" Fehler endstand
fall pull_request labeled alle-teile "" Fehler ""
fall pull_request synchronize "" "" "|false" endstand
fall pull_request labeled bug "" "|false" endstand
got=$(EREIGNIS=pull_request AKTION=labeled LABEL=alle-teile BASIS=endstand Scripts/teile.sh 2>&1)
grep -q '^::error .*„endstand“.*Lösung: ' <<<"$got" || { echo "Label an falscher Basis: Meldung mit Lösung fehlt: $got"; fail=1; }
grep -qF 'BASIS: "${{ github.base_ref }}"' .github/workflows/ci.yml || { echo "ci.yml übergibt die Basis des PR nicht an Scripts/teile.sh"; fail=1; }
fall pull_request synchronize alle-teile "" "|false"
fall pull_request opened "" alle "|false"
fall workflow_dispatch "" "" "" Fehler
fall workflow_dispatch "" "" "[]" "|false"
fall workflow_dispatch "" "" " [ ] " "|false"
fall workflow_dispatch "" "" alle "$alle|true"
fall workflow_dispatch "" "" "[\"${alle// /\",\"}\"]" "$alle|true"
fall workflow_dispatch "" "" '["Ablauf", "Wecker"]' "Ablauf Wecker|false"
fall workflow_dispatch "" "" '["Ablauf","Ablauf"]' "Ablauf|false"
fall workflow_dispatch "" "" '["KIServer/testAbbrechen"]' "KIServer/testAbbrechen|false"
fall workflow_dispatch "" "" '["ZyklusAblehnen/testDialogAbgelehnt"]' "ZyklusAblehnen/testDialogAbgelehnt|false"
fall workflow_dispatch "" "" '["KalenderEcht/testAmEchtenKalender"]' "KalenderEcht/testAmEchtenKalender|false"
fall workflow_dispatch "" "" '["Gibtsnicht"]' Fehler
fall workflow_dispatch "" "" '["WatchBilder"]' "WatchBilder|false"
fall workflow_dispatch "" "" '["WatchBilder","Labor/testLeer"]' "WatchBilder Labor/testLeer|false"
fall workflow_dispatch "" "" '["WatchBilder/testLeer"]' Fehler
fall workflow_dispatch "" "" "[\"WatchBilder\",\"$(sed 's/ /","/g; s/Ablauf","//' <<<"$alle")\"]" "WatchBilder ${alle#Ablauf }|false"
fall workflow_dispatch "" "" '["ZyklusAblehnen"]' Fehler
fall workflow_dispatch "" "" '["KIServer/testGibtsNicht"]' Fehler
fall workflow_dispatch "" "" '["Ablauf/testAbbrechen"]' Fehler
fall workflow_dispatch "" "" '["KIServerKlein/testKarten"]' Fehler
fall workflow_dispatch "" "" '["Ablauf/testMahlzeitEintragen/x"]' Fehler
fall workflow_dispatch "" "" 'Ablauf' Fehler
fall workflow_dispatch "" "" '["Ablauf"];echo x' Fehler
fall workflow_dispatch "" "" '["$(id)"]' Fehler

# Ein einzelner Test: Auswahl für xcodebuild und Artefaktname ohne Schrägstrich.
got=$(EREIGNIS=workflow_dispatch TEILE='["KIServer/testAbbrechen"]' Scripts/teile.sh)
want='liste=[{"teil":"KIServer/testAbbrechen","klasse":"KIServer","name":"KIServer-testAbbrechen","auswahl":"LichtstandUITests/KIServerTests/testAbbrechen"}]'
[ "$(head -1 <<<"$got")" = "$want" ] || { echo "Matrix für einen Test falsch: $got"; fail=1; }

# Mehrere einzelne Tests teilen sich einen Mac-Job, ganze Teile und der echte Kalender bleiben für sich.
fall workflow_dispatch "" "" '["KIServer/testAbbrechen","Ablauf","Ablauf/testMahlzeitEintragen"]' "Ablauf Einzeltests 1 (2)|false"
fall workflow_dispatch "" "" '["KIServer/testAbbrechen","KIServer/testAbbrechen"]' "KIServer/testAbbrechen|false"
fall workflow_dispatch "" "" '["KIServer/testAbbrechen","KalenderEcht/testAmEchtenKalender","Labor/testLeer"]' "KalenderEcht/testAmEchtenKalender Einzeltests 1 (2)|false"
fall workflow_dispatch "" "" '["KIServer/testAbbrechen","Ablauf/testGibtsNicht"]' Fehler
got=$(EREIGNIS=workflow_dispatch TEILE='["KIServer/testAbbrechen","Labor/testLeer"]' Scripts/teile.sh)
want='liste=[{"teil":"Einzeltests 1 (2)","klasse":"Einzeltests","name":"Einzeltests-1","auswahl":"LichtstandUITests/KIServerTests/testAbbrechen LichtstandUITests/LaborTests/testLeer"}]'
[ "$(head -1 <<<"$got")" = "$want" ] || { echo "Matrix für zwei Tests falsch: $got"; fail=1; }

# Alle Tests aller Klassen einzeln genannt: auf mehrere Jobs verteilt, keiner verloren, und trotzdem nie „alle“.
jeder=$(awk '/^[^\/]*class +[A-Za-z0-9_]+Tests *:/ { k = $0; sub(/^.*class +/, "", k); sub(/Tests *:.*/, "", k) } k != "" && /^ *func +test[A-Za-z0-9_]*\(\)/ { t = $0; sub(/^ *func +/, "", t); sub(/\(.*/, "", t); print k "/" t }' UITests/*Tests.swift | sort -u)
got=$(EREIGNIS=workflow_dispatch TEILE="[$(sed 's/.*/"&"/' <<<"$jeder" | paste -sd, -)]" Scripts/teile.sh)
[ "$(tail -1 <<<"$got")" = alle=false ] || { echo "Alle Tests einzeln genannt gelten als „alle Teile“"; fail=1; }
[ "$(grep -oE 'LichtstandUITests/[A-Za-z0-9_]+Tests/test[A-Za-z0-9_]+' <<<"$got" | sed -E 's#^[^/]*/(.*)Tests/#\1/#' | sort)" = "$(sort <<<"$jeder")" ] || { echo "Beim Aufteilen auf Mac-Jobs geht ein Test verloren oder läuft doppelt"; fail=1; }
[ -z "$(grep -oE '"name":"[^"]*"' <<<"$got" | sort | uniq -d)" ] || { echo "Artefaktname doppelt"; fail=1; }
grep -oE '"name":"[^"]*"' <<<"$got" | grep -qvE '^"name":"[A-Za-z0-9_-]+"$' && { echo "Artefaktname mit verbotenem Zeichen"; fail=1; }

# Ein Lauf, dessen concurrency-Gruppe rund 400 Zeichen überschreitet, startet nicht. Eine Liste von Tests darf deshalb nicht roh darin stehen.
sed -n '/^concurrency:/,/^permissions:/p' .github/workflows/ci.yml | grep 'inputs\.teile' | grep -qF "(inputs.teile == 'alle' || inputs.teile == '[]') && inputs.teile || github.run_id" || { echo "ci.yml: Die Gruppe unter „concurrency“ enthält die Liste der Tests und wird zu lang"; fail=1; }

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
# Aufruf: gleich <Fall> <bekommen> <erwartet>
gleich() { [ "$2" = "$3" ] || { echo "$1: erwartet '$3', bekommen '$2'"; fail=1; }; }

# Durchgänge eines gemeinsamen Jobs: Jeder Test mit dem Rechte-Dialog bekommt einen eigenen.
U=LichtstandUITests
gleich "Durchgänge" "$(Scripts/teile.sh durchgaenge "$U/ZyklusAblehnenTests/testDialogAbgelehnt $U/LaborTests/testLeer $U/AblaufTests/testAppleHealthVerbinden $U/AblaufTests/testDetailsVonHeute")" "-only-testing:$U/LaborTests/testLeer -only-testing:$U/AblaufTests/testDetailsVonHeute
-only-testing:$U/ZyklusAblehnenTests/testDialogAbgelehnt
-only-testing:$U/AblaufTests/testAppleHealthVerbinden"
gleich "DIALOG in Scripts/teile.sh nennt jeden Test mit Bediener.healthDialog" "$(sed -n 's/^DIALOG="\(.*\)"$/\1/p' Scripts/teile.sh | tr ' ' '\n' | sort)" "$(awk '
  /^[^\/]*class +[A-Za-z0-9_]+/ { k = $0; sub(/^.*class +/, "", k); sub(/[^A-Za-z0-9_].*/, "", k) }
  /^ *func +/ { t = $0; sub(/^ *func +/, "", t); sub(/\(.*/, "", t) }
  /Bediener\.healthDialog/ { print k "/" t }' UITests/*Tests.swift | sort -u)"

# Jeder einzeln genannte Test muss bestanden haben. Aufruf: gelaufen <Fall> <erwartet: gut|rot> <Auswahl> <Zeile …>, Zeile „<Stand> <Klasse> <Test>“
gelaufen() {
  local name=$1 want=$2 auswahl=$3 stand klasse test got=gut; shift 3
  for zeile in "$@"; do
    read -r stand klasse test <<<"$zeile"
    case $stand in
      started) echo "Test Case '-[LichtstandUITests.$klasse $test]' started." ;;
      *) echo "2026-12-28 Test Case '-[LichtstandUITests.$klasse $test]' $stand (12.3 seconds)." ;;
    esac
  done >"$tmp/log"
  Scripts/gelaufen.sh "$tmp/log" $auswahl >"$tmp/aus" || got=rot
  gleich "gelaufen: $name" "$got" "$want"
  [ "$got" = gut ] || grep -q '^::error ' "$tmp/aus" || { echo "gelaufen: $name ohne Meldung"; fail=1; }
}
zwei="$U/LaborTests/testLeer $U/KIEssenTests/testKorb"
gelaufen "beide bestanden" gut "$zwei" "started LaborTests testLeer" "passed LaborTests testLeer" "started KIEssenTests testKorb" "passed KIEssenTests testKorb"
gelaufen "nichts gelaufen" rot "$zwei"
gelaufen "einer fehlt" rot "$zwei" "passed LaborTests testLeer"
gelaufen "vertippt, ein ähnlicher lief" rot "$zwei" "passed LaborTests testLeer" "passed KIEssenTests testKorbLeeren"
gelaufen "gleicher Name in anderer Klasse" rot "$zwei" "passed LaborTests testLeer" "passed KIEssenSeitenTests testKorb"
gelaufen "übersprungen" rot "$zwei" "passed LaborTests testLeer" "skipped KIEssenTests testKorb"
gelaufen "gescheitert" rot "$zwei" "passed LaborTests testLeer" "failed KIEssenTests testKorb"
gelaufen "Startfehler, zweiter Durchgang grün" gut "$zwei" "passed LaborTests testLeer" "failed KIEssenTests testKorb" "started KIEssenTests testKorb" "passed KIEssenTests testKorb"
gelaufen "zweiter Durchgang abgebrochen" rot "$zwei" "passed LaborTests testLeer" "passed KIEssenTests testKorb" "started KIEssenTests testKorb"
gelaufen "einzelner Test fehlt" rot "$U/LaborTests/testLeer"
gelaufen "ganze Klasse, hier nichts zu prüfen" gut "$U/LaborTests"
gelaufen "ohne Auswahl" gut ""
grep -qE '^"\$\(dirname "\$0"\)/gelaufen\.sh" uitests\.log \$\{3:-\} \|\| result=1$' Scripts/uitests.sh || { echo "Scripts/uitests.sh prüft nicht mehr, ob jeder genannte Test lief"; fail=1; }

# WatchBilder hat keinen Bedientest: Der Schritt dafür läuft nur mit Auswahl, der für die Bilder immer.
grep -A2 'name: Oberfläche bedienen' .github/workflows/ci.yml | grep -qF "matrix.auswahl != ''" && grep -A2 'name: Watch-Bilder$' .github/workflows/ci.yml | grep -qF "(matrix.teil == 'WatchBilder' ||" || { echo "ci.yml: WatchBilder macht keine Bilder oder startet Bedientests"; fail=1; }

# Jede Datei, aus der laut Scripts/pruefe.sh etwas hinausgeht oder die den Export kennt, macht testKanarie zur Pflicht. Gelesen aus den Regeln selbst.
hinaus=$(
  eval "$(grep -E '^(kit|actions)=' Scripts/pruefe.sh)"
  eval "printf '%s\n' $(grep -E '^for path in .*outside\+=' Scripts/pruefe.sh | sed -E 's/^for path in (.*); do \[ -e .*/\1/')"
  guarded() { shift 3; printf '%s\n' "$@"; }
  eval "$(awk '/^guarded "Datenexport"/ { f = 1 } f { print; if ($0 !~ /\\$/) exit }' Scripts/pruefe.sh)")
for datei in "Daten/Conversation.swift" "Daten/Ablage.swift" "Einstellungen/EinstellungenView.swift" "App/Kern/Server"; do
  grep -qE "$datei\$" <<<"$hinaus" || { echo "Aus Scripts/pruefe.sh nicht gelesen: $datei. Lösung: das Lesen von „outside“ und „Datenexport“ hier anpassen."; fail=1; }
done
hits=$(Scripts/auswahl.sh merker $(git -c safe.directory='*' ls-files -- $hinaus) | grep -vE '\|(.* )?kanarie( |$)')
[ -z "$hits" ] || { echo "Scripts/auswahl.sh verschweigt die Pflicht zu testKanarie, Merker „kanarie“ eintragen: $hits"; fail=1; }

# Vorschläge: Jeder Test der Zuordnung lässt sich starten.
for test in $(Scripts/auswahl.sh liste); do
  EREIGNIS=workflow_dispatch TEILE="[\"$test\"]" Scripts/teile.sh >/dev/null 2>&1 || { echo "Scripts/auswahl.sh schlägt einen Test vor, den es nicht gibt: $test"; fail=1; }
done

# Testklassen und uitests.sh
mkdir "$tmp/t"; cp UITests/*.swift "$tmp/t/"
gleich "heutiger Stand" "$(Scripts/teile.sh pruefen)" ""
: >"$tmp/leer.sh"
got=$(Scripts/teile.sh pruefen UITests "$tmp/leer.sh")
gleich "uitests.sh ohne Zweige" "$got" "Teil ohne Klasse, für den $tmp/leer.sh keinen Zweig hat: KIServerKlein
Teil ohne Klasse, für den $tmp/leer.sh keinen Zweig hat: EigeneKIKlein
Teil ohne Klasse, für den $tmp/leer.sh keinen Zweig hat: KalenderKlein
Teil ohne Klasse, für den $tmp/leer.sh keinen Zweig hat: RechercheKlein
Zusatzklasse, die $tmp/leer.sh nicht startet: ZyklusAblehnen
Zusatzklasse, die $tmp/leer.sh nicht startet: KalenderEcht"
printf 'class Basis: XCTestCase {}\nfinal class NeuTests: Basis {}\n' >"$tmp/t/Neu.swift"
gleich "Klasse mit eigener Basis" "$(Scripts/teile.sh pruefen "$tmp/t")" "Testklasse ohne Teil: NeuTests"
{ cat Scripts/uitests.sh; echo '  LichtstandUITests/ZweigOhneTeilTests) ;;'; } >"$tmp/zweig.sh"
gleich "Zweig ohne Teil" "$(Scripts/teile.sh pruefen UITests "$tmp/zweig.sh")" "Teil, den $tmp/zweig.sh kennt, der aber nicht in ALLE steht: ZweigOhneTeil"

# Mac-Jobs in den Workflows
mkdir "$tmp/w"
cat >"$tmp/w/x.yml" <<'YML'
on:
  pull_request:
jobs:
  gut:
    needs: [kern]
    if: needs.kern.outputs.liste != '[]'
    runs-on: macos-26
  linux:
    runs-on: ubuntu-latest
  xcode:
    runs-on: xcode-27
  archiv:
    name: Archiv für TestFlight (macOS)
    runs-on: ${{ inputs.mac || 'macos-26' }}
    steps: [{ run: Scripts/testflight.sh archiv }]
YML
# Aufruf: auslöser <Datei> <on-Teil>, je ein Mac-Job ohne kern
ausloeser() { printf '%b\njobs:\n  mac:\n    runs-on: macos-26\n' "$2" >"$tmp/w/$1"; }
ausloeser a.yml 'on: push'
ausloeser b.yaml 'on: [workflow_dispatch, pull_request]'
ausloeser c.yml 'on:\n  schedule:\n    - cron: "0 3 * * *"'
ausloeser hand.yml 'on:\n  workflow_dispatch:\n    inputs:\n      push: { type: boolean }'
ausloeser ruf.yml 'on: { workflow_call: {} }'
gleich "Mac-Jobs ohne kern" "$(Scripts/teile.sh jobs "$tmp/w" | sed "s#$tmp/w/##" | sort | tr '\n' ' ')" "a.yml: mac b.yaml: mac c.yml: mac x.yml: archiv x.yml: xcode "

# Wahl des Simulators. Aufruf: simulator <Fall> <erwartet: „Name Laufzeit“ oder „Fehler“> <System> <SDK> <Wünsche, mit „;“ getrennt> <„Laufzeit=Gerät;Gerät“ …>
simulator() {
  local name=$1 want=$2 system=$3 sdk=$4 wuensche got; IFS=';' read -ra wuensche <<<"$5"; shift 5
  got=$(perl -MJSON::PP -e 'print encode_json({ devices => { map { my ($runtime, $names) = split /=/; ("com.apple.CoreSimulator.SimRuntime.$runtime" => [map { { name => $_, udid => $_ } } split /;/, $names]) } @ARGV } })' "$@" \
    | Scripts/simulator.pl "$system" "$sdk" "${wuensche[@]}" 2>"$tmp/meldung" | awk -F'\t' '{ sub(/.*\./, "", $2); print $3 " " $2 }')
  gleich "Simulator, $name" "${got:-Fehler}" "$want"
}
gross='iPhone 17 Pro;iPhone 17'
simulator "neueste passende, egal in welcher Reihenfolge" "iPhone 17 iOS-27-2" iOS 27.2 "$gross" "iOS-27-2=iPhone 17" "iOS-27-0=iPhone 17"
simulator "kleines iPhone" "iPhone 17e iOS-27-2" iOS 27.2 "iPhone SE (3rd generation);iPhone 16e;iPhone 17e" "iOS-27-2=iPhone 17e" "iOS-27-0=iPhone 17e"
simulator "System geht vor Gerät" "iPhone 17 iOS-27-2" iOS 27.2 "$gross" "iOS-27-0=iPhone 17 Pro;iPhone 17" "iOS-27-2=iPhone 17"
simulator "nicht neuer als das SDK" "iPhone 17 iOS-27-2" iOS 27.2 "$gross" "iOS-27-3=iPhone 17" "iOS-27-2=iPhone 17"
simulator "10 ist neuer als 9" "iPhone 17 iOS-27-10" iOS 27.10 "$gross" "iOS-27-9=iPhone 17" "iOS-27-10=iPhone 17"
simulator "Laufzeit nur für ein Gerät" "iPhone 17 iOS-27-2" iOS 27.2 "$gross" "iOS-27-2-iPhone19-4=iPhone Duo" "iOS-27-2=iPhone 17"
simulator "Pro zuerst, bei gleichem System" "iPhone 17 Pro iOS-26-5" iOS 26.5 "$gross" "iOS-26-5=iPhone 17;iPhone 17 Pro"
simulator "Uhr" "Apple Watch Series 12 (42mm) watchOS-27-2" watchOS 27.2 "Series 12 (42mm);Apple Watch" "watchOS-27-2=Apple Watch SE 3 (40mm);Apple Watch Series 12 (42mm)" "iOS-27-2=iPhone 17"
simulator "ältere Hauptversion" Fehler iOS 27.2 "$gross" "iOS-26-5=iPhone 17 Pro" "watchOS-27-2=Apple Watch"
grep -q '^::error .*(iOS 27.2), höchstens 27.2. Vorhandene Laufzeiten: iOS-26-5$' "$tmp/meldung" || { echo "Simulator: Die Meldung nennt SDK und Laufzeiten nicht: $(cat "$tmp/meldung")"; fail=1; }

# Teile, Archiv und TestFlight bauen mit derselben Xcode-Version, sonst prüft die CI etwas anderes, als auf dem iPhone landet.
xcode=$(grep -hoE 'Xcode_[0-9.]+\.app' .github/workflows/*.yml)
[ "$(grep -c . <<<"$xcode")" = 3 ] && [ "$(sort -u <<<"$xcode" | grep -c .)" = 1 ] || { echo "Verschiedene Xcode-Versionen in .github/workflows. Lösung: in ci.yml (Teile, Archiv) und testflight.yml dieselbe eintragen. Gefunden: $(tr '\n' ' ' <<<"$xcode")"; fail=1; }

# Der Commit-Status: das Skript aus ci.yml, mit nachgestelltem gh.
awk '/# <<< stand/{f=0} f{sub(/^          /,""); print} /# >>> stand/{f=1}' .github/workflows/ci.yml >"$tmp/stand.sh"
[ -s "$tmp/stand.sh" ] || { echo "Skript „stand“ in ci.yml nicht gefunden"; fail=1; }
# Ein kleines Repo mit Verlauf und ein gh, das Dateien aus „api“ ausgibt. Ohne Datei scheitert die Anfrage.
mkdir -p "$tmp/r/Scripts" "$tmp/r/App" "$tmp/bin" "$tmp/api"
cat >"$tmp/bin/gh" <<'SH'
#!/bin/sh
[ "$2" != --paginate ] || shift
[ "$2" != -X ] || shift 2
case "$2" in
  */statuses/*) echo "$2 $4 $8 ${10}" >>"$GESETZT" ;;
  */commits/*) c=${2#*/commits/}; cat "$API/status-${c%%/*}" 2>/dev/null || true ;;
  */jobs*) r=${2#*/runs/}; cat "$API/jobs-${r%%/*}" ;;
  */runs/*) cat "$API/lauf-${2##*/}" ;;
  */pulls*) cat "$API/basis" ;;
  */compare/*) cat "$API/dateien" ;;
  *) exit 1 ;;
esac
SH
chmod +x "$tmp/bin/gh"
cp Scripts/teile.sh Scripts/textstand.sh "$tmp/r/Scripts/"
g() { git -C "$tmp/r" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
merke() { g add -A && g commit -q --allow-empty -m "$1" && g rev-parse HEAD; }
g init -q; echo a >"$tmp/r/README.md"; echo a >"$tmp/r/App/a.swift"; vorher=$(merke vorher)
echo b >"$tmp/r/App/a.swift"; gruen=$(merke gruen)
neuer_zweig() { g checkout -q --detach "${1:-$gruen}"; }

# Aufruf: stand <alle> <Ergebnis der Mac-Teile> <vorhandener Status: leer = keiner, ein Wort = vom Bot, sonst Zeilen „Urheber Stand Lauf“, neueste zuerst> <erwartet, leer = nichts gesetzt> [Text-Ausnahme erlaubt] [Commit]
stand() {
  local schon=$3; : >"$tmp/gesetzt"
  case "$schon" in "" | *" "*) ;; *) schon="github-actions[bot] $schon alt" ;; esac
  printf '%s' "${schon:+$schon
}" >"$tmp/api/status-${6:-abc}"
  (cd "$tmp/r" && PATH="$tmp/bin:$PATH" API="$tmp/api" GESETZT="$tmp/gesetzt" ALLE=$1 ERGEBNIS=$2 TEXT=${5:-false} REPO=o/r SHA=${6:-abc} LAUF=x MAC="${mac:-}" sh "$tmp/stand.sh" 2>/dev/null) || { echo "stand $*: Fehler"; fail=1; }
  rm "$tmp/api/status-${6:-abc}"
  gleich "stand alle=$1 ergebnis=$2 vorhanden=$3 text=${5:-false}" "$(cut -d' ' -f1,2 "$tmp/gesetzt")" "$4"
}
stand false skipped "" "repos/o/r/statuses/abc state=pending"
stand false skipped success ""
stand false skipped failure ""
stand false skipped pending ""
stand true success "" "repos/o/r/statuses/abc state=success"
stand true success failure "repos/o/r/statuses/abc state=success"
stand true failure success "repos/o/r/statuses/abc state=failure"
stand true skipped "" "repos/o/r/statuses/abc state=failure"
stand true cancelled "" "repos/o/r/statuses/abc state=pending"
stand true cancelled success "repos/o/r/statuses/abc state=pending"
stand true cancelled failure ""
stand true cancelled pending ""
# Grün gibt es nur mit iOS 27. Ein voller Lauf auf einem anderen Mac setzt höchstens „pending“ und lässt ein echtes Ergebnis stehen.
mac=xcode-27; stand true success "" "repos/o/r/statuses/abc state=success"; stand true failure "" "repos/o/r/statuses/abc state=failure"
mac=macos-26; stand true success "" "repos/o/r/statuses/abc state=pending"; stand true failure "" "repos/o/r/statuses/abc state=pending"
stand true success pending ""; stand true success failure ""; stand true success success ""; stand true cancelled success ""
mac=""
grep -qF 'MAC: ${{ inputs.mac }}' .github/workflows/ci.yml && grep -qE "^    runs-on: .*inputs\.mac \|\| .* \|\| 'xcode-27' \}\}$" .github/workflows/ci.yml || { echo "ci.yml übergibt die Mac-Art nicht an „Mac-Stand melden“, oder die Vorgabe ist nicht mehr xcode-27. Dann stimmt die Regel „grün nur mit iOS 27“ nicht."; fail=1; }
# Von Hand gesetzt: verdeckt den Stand der CI nicht und gilt allein als keiner.
hand="jemand success x"
stand false skipped "$hand" "repos/o/r/statuses/abc state=pending"
stand false skipped "$hand
github-actions[bot] failure alt" "repos/o/r/statuses/abc state=failure"
stand false skipped "$hand
github-actions[bot] pending alt" "repos/o/r/statuses/abc state=pending"
stand false skipped "$hand
github-actions[bot] success alt" "repos/o/r/statuses/abc state=success"
grep -q ' target_url=alt$' "$tmp/gesetzt" || { echo "stand: der wiederhergestellte Status zeigt nicht auf den alten Lauf"; fail=1; }
stand false skipped "github-actions[bot] failure neu
github-actions[bot] success alt" ""
stand true cancelled "$hand
github-actions[bot] failure alt" "repos/o/r/statuses/abc state=failure"
stand true cancelled "$hand" "repos/o/r/statuses/abc state=pending"

# Ausnahme „reine Text-Änderung“. grundstand: „gruen“ ist in Lauf 7 voll getestet, jeder Fall ändert daran eine Sache.
teile_jobs() { for teil in $alle; do echo "App, Watch und Widgets (macOS, $teil)"; done; echo "Archiv für TestFlight (macOS)"; echo "Rechenkern (Linux)"; }
grundstand() {
  rm -f "$tmp/api/"*
  echo "github-actions[bot] success https://github.com/o/r/actions/runs/7" >"$tmp/api/status-$gruen"
  echo ".github/workflows/ci.yml $gruen o/r o/r pull_request completed success main" >"$tmp/api/lauf-7"
  teile_jobs >"$tmp/api/jobs-7"
}
# Aufruf: text <Fall> <erwarteter Commit, leer = keine Ausnahme> [Commit, sonst der letzte]
text() {
  local got kopf=${3:-$(g rev-parse HEAD)}
  got=$(PATH="$tmp/bin:$PATH" API="$tmp/api" REPO=o/r "$tmp/r/Scripts/textstand.sh" "$kopf" 2>"$tmp/grund") && [ -n "$got" ] || got=""
  gleich "Text-Ausnahme, $1" "$got" "$2"
  [ -n "$got" ] || grep -q '^Keine Text-Ausnahme: ' "$tmp/grund" || { echo "Text-Ausnahme, $1: Grund fehlt: $(cat "$tmp/grund")"; fail=1; }
  if [ -n "$2" ]; then stand false skipped "" "repos/o/r/statuses/$kopf state=success" true "$kopf"; grep -q "$2" "$tmp/gesetzt" || { echo "Text-Ausnahme, $1: der getestete Commit fehlt in der Beschreibung"; fail=1; }
  else stand false skipped "" "repos/o/r/statuses/$kopf state=pending" true "$kopf"; fi
}
grundstand; neuer_zweig
echo b >"$tmp/r/README.md"; echo b >"$tmp/r/LICENSE"; nur_text=$(merke text)
text "README geändert, LICENSE neu" "$gruen"
stand false skipped pending "repos/o/r/statuses/$nur_text state=success" true "$nur_text"
stand false skipped failure "" true "$nur_text"
stand false skipped "$hand
github-actions[bot] failure alt" "repos/o/r/statuses/$nur_text state=failure" true "$nur_text"
echo "github-actions[bot] failure https://github.com/o/r/actions/runs/8" >"$tmp/api/status-$nur_text"
got=$(PATH="$tmp/bin:$PATH" API="$tmp/api" REPO=o/r "$tmp/r/Scripts/textstand.sh" "$nur_text" 2>/dev/null)
gleich "Text-Ausnahme, der neue Stand selbst ist rot" "$got" ""
rm "$tmp/api/status-$nur_text"
echo "$hand" >"$tmp/oben"; cat "$tmp/oben" "$tmp/api/status-$gruen" >"$tmp/api/neu"; mv "$tmp/api/neu" "$tmp/api/status-$gruen"
text "von Hand gesetzt über echtem Grün" "$gruen" "$nur_text"
stand false skipped "" "repos/o/r/statuses/$nur_text state=pending" false "$nur_text"
echo c >"$tmp/r/README.md"; zweiter=$(merke text2)
echo "github-actions[bot] success https://github.com/o/r/actions/runs/8" >"$tmp/api/status-$nur_text"
echo ".github/workflows/ci.yml $nur_text o/r o/r pull_request completed success main" >"$tmp/api/lauf-8"; echo "Rechenkern (Linux)" >"$tmp/api/jobs-8"
text "zweite Text-Änderung führt auf den getesteten Stand zurück" "$gruen"
echo "github-actions[bot] failure https://github.com/o/r/actions/runs/8" >"$tmp/api/status-$nur_text"
text "dazwischen rot" ""
# Status aus fremder Quelle oder aus einem anderen Lauf
faelscht() { grundstand; echo "$2" >"$tmp/api/$1"; text "$3" "" "$nur_text"; }
faelscht "status-$gruen" "jemand success https://github.com/o/r/actions/runs/7" "Status von Hand gesetzt"
faelscht "status-$gruen" "github-actions[bot] success https://github.com/fremd/r/actions/runs/7" "Lauf aus fremdem Repo verlinkt"
faelscht "status-$gruen" "github-actions[bot] success https://example.com/https://github.com/o/r/actions/runs/7" "fremde Adresse"
faelscht "status-$gruen" "github-actions[bot] success https://github.com/o/r/actions/runs/7/../8" "Lauf-Nummer mit Pfad"
faelscht "status-$gruen" "github-actions[bot] pending https://github.com/o/r/actions/runs/7" "noch nicht getestet"
faelscht "status-$gruen" "github-actions[bot] failure https://github.com/o/r/actions/runs/7" "Stand davor rot"
faelscht "status-$gruen" "$hand
github-actions[bot] failure https://github.com/o/r/actions/runs/7" "von Hand Grün über Rot"
faelscht "status-$gruen" "" "kein Status davor"
faelscht lauf-7 ".github/workflows/anders.yml $gruen o/r o/r pull_request completed success main" "anderer Workflow"
faelscht lauf-7 ".github/workflows/ci.yml $vorher o/r o/r pull_request completed success main" "Lauf für einen anderen Commit"
faelscht lauf-7 ".github/workflows/ci.yml $gruen o/r fremd/r pull_request completed success main" "Lauf aus einem Fork"
faelscht lauf-7 ".github/workflows/ci.yml $gruen o/r o/r push completed success main" "falsches Ereignis"
faelscht lauf-7 ".github/workflows/ci.yml $gruen o/r o/r pull_request completed failure main" "Lauf rot"
faelscht lauf-7 ".github/workflows/ci.yml $gruen o/r o/r pull_request in_progress  main" "Lauf noch nicht fertig"
faelscht lauf-7 ".github/workflows/ci.yml $gruen o/r o/r pull_request completed success endstand" "Lauf an einem PR mit anderer Basis"
faelscht lauf-7 ".github/workflows/ci.yml $gruen o/r o/r pull_request completed success endstand,main" "Lauf an mehreren PRs, einer nicht nach main"
faelscht lauf-7 ".github/workflows/ci.yml $gruen o/r o/r pull_request completed success " "Basis unbekannt"
grundstand; echo ".github/workflows/ci.yml $gruen o/r o/r workflow_dispatch completed success " >"$tmp/api/lauf-7"; text "voller Lauf von Hand" "$gruen" "$nur_text"
faelscht jobs-7 "$(teile_jobs | grep -v 'macOS, Wecker)')" "ein Teil fehlt"
faelscht jobs-7 "$(teile_jobs | grep -v Archiv)" "Archiv fehlt"
faelscht jobs-7 "$(teile_jobs | sed 's/macOS, .*)/macOS, Einzeltests 1 (25))/')" "nur Einzeltests"
grundstand; rm "$tmp/api/lauf-7"; text "Anfrage nach dem Lauf scheitert" "" "$nur_text"
grundstand; rm "$tmp/api/jobs-7"; text "Anfrage nach den Jobs scheitert" "" "$nur_text"
# Andere Änderungen. Aufruf: aendert <Fall> <Befehl im Repo>
aendert() { grundstand; neuer_zweig; (cd "$tmp/r" && eval "$2"); merke "$1" >/dev/null; text "$1" ""; }
aendert "Code geändert" 'echo c >App/a.swift'
aendert "Text und Code geändert" 'echo c >README.md; echo c >App/a.swift'
aendert "andere Textdatei" 'echo c >AGENTS.md'
aendert "README in einem Ordner" 'echo c >App/README.md'
aendert "andere Schreibweise" 'echo c >readme.md'
aendert "Name mit Zeilenumbruch" 'mkdir -p "x
README.md"; echo c >"x
README.md/y"'
aendert "README gelöscht" 'git rm -q README.md'
aendert "README umbenannt" 'git mv README.md LICENSE'
aendert "Code nach LICENSE umbenannt" 'git mv App/a.swift LICENSE'
aendert "README wird ausführbar" 'chmod +x README.md'
aendert "README wird Verweis" 'ln -sf App/a.swift README.md'
grundstand; neuer_zweig; echo c >"$tmp/r/App/a.swift"; merke code >/dev/null; echo c >"$tmp/r/README.md"; merke text >/dev/null
text "Code dazwischen" ""
grundstand; neuer_zweig "$vorher"; echo d >"$tmp/r/README.md"; merke text >/dev/null
text "getesteter Stand gehört nicht zum Verlauf" ""
grundstand; text "unbekannter Commit" "" 0123456789012345678901234567890123456789
# Die Liste darf nur nennen, was nicht in App oder Skripte eingeht.
gleich "Liste der Texte" "$(Scripts/textstand.sh texte)" "README.md LICENSE"
hits=$(grep -rnE 'README\.md|LICENSE' App Watch WatchWidgets Widgets WidgetsAnsichten WidgetsGemeinsam KomplikationAnsichten UITests Packages Config Vertrag project.yml Lichtstand.xcodeproj .github Scripts --exclude=textstand.sh --exclude=teile-test.sh --exclude=auswahl.sh --exclude-dir=.build | grep -vF 'text="Nur README/LICENSE neu')
[ -z "$hits" ] || { echo "README.md oder LICENSE gehen in App oder Skripte ein, dann gilt die Text-Ausnahme nicht mehr: $hits"; fail=1; }

# Watch-Bilder. Aufruf: uhr <Fall> <erwartet> <alle> <Basis> <Dateien>, „-“ = Anfrage scheitert
uhr() {
  rm -f "$tmp/api/"*; [ "$4" = - ] || echo "abc123 $4" >"$tmp/api/basis"; [ "$5" = - ] || printf '%s\n' "$5" >"$tmp/api/dateien"
  gleich "Watch-Bilder, $1" "$(PATH="$tmp/bin:$PATH" API="$tmp/api" ALLE=$3 REPO=o/r BRANCH=b SHA=abc Scripts/uhrbilder.sh 2>/dev/null)" "noetig=$2"
}
uhr "nur iPhone" false false main "App/Kern/AppModel.swift
Packages/LichtstandKit/Sources/LichtstandAktionen/Aktionen/ActionText.swift"
uhr "voller Lauf" true true main App/a.swift
uhr "Watch-Seite" true false main "App/a.swift
Watch/Seiten/WeckerPage.swift"
uhr "nur Komplikationen, die bilder.sh nicht zeigt" false "" main "KomplikationAnsichten/KomplikationAnsichten.swift
WidgetsGemeinsam/Stand.swift"
uhr "Farben" true false main Packages/LichtstandKit/Sources/LichtstandUI/Theme.swift
uhr "Rechenkern" true false main Packages/LichtstandKit/Sources/LichtstandKit/Rechnung/Schlaf.swift
uhr "Bilderskript" true false main Scripts/bilder.sh
uhr "Basis unklar" true false - App/a.swift
uhr "Vergleich scheitert" true false main -
uhr "GitHub kürzt die Liste" true false main "$(seq -f 'App/%g.swift' 300)"

# Vorschlag für eine Änderung. Aufruf: vorschlag <Fall> <Text, der dastehen muss> <Datei …>
cp Scripts/auswahl.sh Scripts/uhrbilder.sh "$tmp/r/Scripts/"; cp -r UITests "$tmp/r/"; neuer_zweig; merke tests >/dev/null; grund=$(g rev-parse HEAD)
vorschlag() {
  local name=$1 want=$2 got datei; shift 2
  neuer_zweig "$grund"; for datei in "$@"; do mkdir -p "$tmp/r/$(dirname "$datei")"; echo x >>"$tmp/r/$datei"; done; merke "$name" >/dev/null
  got=$("$tmp/r/Scripts/auswahl.sh" "$grund" 2>&1)
  grep -qF -- "$want" <<<"$got" || { echo "Vorschlag, $name: „$want“ fehlt in: $got"; fail=1; }
}
vorschlag "nur Doku" "Kein Mac nötig" docs/x.md README.md
vorschlag "Labor" "'teile=[\"KIServer/testKanarie\",\"Labor/testKanarie\",\"Labor/testSeiten\",\"Labor/testBefundEintragen\"]'" App/Bereiche/Labor/LaborwerteView.swift
vorschlag "Server" "testKanarie ist Pflicht" App/Kern/Server/ServerClient.swift
vorschlag "gemeinsam" "'teile=[\"Ablauf/testMahlzeitEintragen\",\"Ablauf/testDetailsVonHeute\"]'" App/Kern/RootView.swift Packages/LichtstandKit/Sources/LichtstandUI/Theme.swift
vorschlag "unbekannt" "  App/Bereiche/Neu/NeuView.swift" App/Bereiche/Neu/NeuView.swift
vorschlag "unbekannt wird gebaut" "'teile=[\"Ablauf/testDetailsVonHeute\"]'" App/Bereiche/Neu/NeuView.swift
vorschlag "Export" "testKanarie ist Pflicht" App/Bereiche/Einstellungen/EinstellungenView.swift
vorschlag "nur Watch" "'teile=[\"WatchBilder\"]'" Watch/Seiten/WeckerPage.swift
vorschlag "Watch und Labor" "\"Labor/testBefundEintragen\",\"WatchBilder\"]'" Watch/Seiten/WeckerPage.swift App/Bereiche/Labor/LaborwerteView.swift
vorschlag "nur Archiv" "'teile=[]' -f archiv=true" Scripts/testflight.sh
neuer_zweig "$grund"; perl -0pi -e 's/(func testLeer\(\) \{)/$1 \/\/ neu/' "$tmp/r/UITests/LaborTests.swift"; merke test >/dev/null
gleich "Vorschlag, geänderter Test" "$("$tmp/r/Scripts/auswahl.sh" "$grund" | grep '^gh ')" "gh workflow run ci.yml --ref DEIN-BRANCH -f 'teile=[\"Labor/testLeer\"]'"
# Ändert ein PR mehr Tests, als in einen Mac-Job passen, stehen trotzdem alle da.
neuer_zweig "$grund"; perl -pi -e 's/^( *func test\w+\(\) .*\{)/$1 \/\/ neu/' "$tmp/r/UITests/KIServerTests.swift"; merke viele >/dev/null
viele=$(g diff "$grund" -- UITests | grep -oE '^\+ *func test[A-Za-z0-9_]+' | sed 's/.*func //' | sort)
[ "$(wc -l <<<"$viele")" -gt 15 ] || { echo "Beispiel mit vielen geänderten Tests ist zu klein"; fail=1; }
gleich "Vorschlag, viele geänderte Tests" "$("$tmp/r/Scripts/auswahl.sh" "$grund" | grep '^gh ' | grep -oE 'KIServer/test[A-Za-z0-9_]+' | cut -d/ -f2 | sort)" "$viele"
g checkout -q -b "x'\$(id)"
gleich "Vorschlag, Branchname mit Sonderzeichen" "$("$tmp/r/Scripts/auswahl.sh" "$grund" | grep '^gh ' | cut -d' ' -f1-7)" "gh workflow run ci.yml --ref 'x'\\''\$(id)' -f"
exit $fail
