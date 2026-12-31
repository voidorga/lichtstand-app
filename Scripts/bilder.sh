#!/usr/bin/env bash
# Fotografiert die Watch-Seiten im Simulator (iPhone-Bilder machen die UI-Tests). Aufruf: Scripts/bilder.sh <Ordner mit gebauten Apps> <Zielordner> [nur Seiten, die so beginnen]
# Scripts/bilder.sh laeuft <Kennung>   liest die Ausgabe von „launchctl list“ und endet mit 0, wenn genau diese App läuft, nicht nur ihre Widgets.
set -uo pipefail
# Die Kennung steht mitten im Namen des Auftrags, etwa „UIKitApplication:de.app.watch[1a2b]“. Ein „-“ vorn heißt: kein Prozess.
laeuft() {
  python3 -c 'import re, sys
genau = re.compile(r"(?<![\w.-])" + re.escape(sys.argv[1]) + r"(?![\w.-])")
sys.exit(not any(genau.search(z) and z.split()[0] != "-" for z in sys.stdin))' "$1"
}
if [[ ${1:-} == laeuft ]]; then laeuft "$2"; exit; fi
app="$1/Debug-watchsimulator/LichtstandWatch.app"; out=$2; nur=${3:-}; mkdir -p "$out"
hier=$(dirname "$0"); fehler=$(mktemp -d); trap 'rm -r "$fehler"' EXIT      # was die App nach stderr schreibt, je Seite
id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
min=$(/usr/libexec/PlistBuddy -c 'Print MinimumOSVersion' "$app/Info.plist")
# Erste Uhr aus einer Wunschliste, auf der die App läuft: Auf manchen Macs liegen auch Uhren mit älterem watchOS
suche() { xcrun simctl list devices available -j | python3 -c "
import json,sys
num=lambda v: [int(t) for t in v.split('.')]
names=[(x['name'],x['udid']) for r,l in json.load(sys.stdin)['devices'].items() if 'watchOS-' in r and num(r.split('watchOS-')[1].replace('-','.'))>=num(sys.argv[1]) for x in l]
for want in sys.argv[2:]:
    for name,udid in names:
        if want in name: print(udid); raise SystemExit
raise SystemExit('Kein passender Watch-Simulator: '+', '.join(sys.argv[2:]))" "$min" "$@"; }
fail=0
# Aufruf: fotografiere <Gerät> <Namensanfang> <Seite> …
# Zusätze an der Seite: „+gross“ mit großer Schrift, „+unten“ bis ans Ende gescrollt.
fotografiere() {
  watch=$1; prefix=$2; shift 2
  xcrun simctl boot "$watch"; xcrun simctl bootstatus "$watch" -b >/dev/null
  xcrun simctl install "$watch" "$app" || exit 1
  for page in "$@"; do
    [[ $page == "$nur"* ]] || continue
    options=()
    [[ $page == *+gross* ]] && options+=(-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityM)
    [[ $page == *+unten* ]] && options+=(-unten)
    xcrun simctl terminate "$watch" "$id" >/dev/null 2>&1
    meldung="$fehler/$prefix-$page"; begonnen=$(date +%s); : >"$meldung"
    xcrun simctl launch --stderr="$meldung" "$watch" "$id" -pruefansicht "${page%%+*}" -AppleLanguages '(de)' -AppleLocale de_DE ${options[@]+"${options[@]}"} >/dev/null || { echo "START FEHLGESCHLAGEN: $page"; fail=1; }
    sleep 5
    xcrun simctl io "$watch" screenshot "$out/$prefix-${page//+/-}.png" >/dev/null 2>&1
    # Ganz nach unten gerollt darf neben der Uhrzeit nichts durchscheinen.
    # Trainingsseiten haben dort ihren Kopf, die prüft „--kopf“ weiter unten: Text, der hineinrollt, macht ihn höher.
    [[ $page != *+unten* || " ${training[*]} " == *" $page "* ]] || python3 "$hier/uhrkopf.py" "$out/$prefix-${page//+/-}.png" || fail=1
    running=$(xcrun simctl spawn "$watch" launchctl list)      # erst sammeln: grep -q schließt die Leitung zu früh, das zählte als Absturz
    if ! laeuft "$id" <<<"$running"; then
      echo "ABGESTÜRZT: $prefix $page"; fail=1
      python3 "$hier/absturz.py" LichtstandWatch "$begonnen" "$meldung"
    elif [[ " ${training[*]} " == *" $page "* ]]; then
      # Im Always-On-Zustand steht links neben der Uhrzeit nichts, sonst dort der Kopf der Seite.
      case $page in immeran*) python3 "$hier/uhrkopf.py" "$out/$prefix-${page//+/-}.png" ;; *) python3 "$hier/uhrkopf.py" --kopf "$out/$prefix-${page//+/-}.png" ;; esac || fail=1
      python3 "$hier/textwache.py" "$prefix $page" "$meldung" || fail=1
    fi
  done
  xcrun simctl shutdown "$watch"      # sonst bremst sie den iPhone-Simulator aus
}
# Krafttraining, in der Reihenfolge des Entwurfs
training=(auswahl satz laeuft pause gewicht wiederholungen pausiert uebungen anstrengung fertig immeran immeranpause halten beenden steuerung supersatz
  saetze ungewaehlt gesperrt langername langepause pausewechsel supersatzlang immeranlang satz+gross satz+gross+unten pause+gross)
wecker=(wecker weckerleer weckerproblem weckerstumm weckerstellt weckerweit weckerakku weckereinmal weckerlauscht weckerklingelt weckerstopp weckersendet weckeraus weckeroffline weckernoch weckerunklar weckermorgen
  weckerproblem+unten weckerakku+unten weckerstumm+unten weckerlauscht+unten
  # Große Schrift hier auf mehr Seiten: Den Wecker liest man im Halbschlaf.
  wecker+gross weckerproblem+gross weckerproblem+gross+unten weckerakku+gross weckerklingelt+gross weckerklingelt+gross+unten
  weckerunklar+gross weckerunklar+gross+unten weckernoch+gross weckernoch+gross+unten weckeroffline+gross weckeroffline+gross+unten)
normal=$(suche 'Series 11 (42mm)' 'Series 10 (42mm)' 'Series 11' 'Series 10' 'Apple Watch') || exit 1
fotografiere "$normal" watch leer stand energie stress nacht training wasser lauf "${training[@]}" \
  "${wecker[@]}"
# Die kleinste Uhr auf den dichten Seiten und im ganzen Krafttraining
if klein=$(suche '(40mm)' '(41mm)'); then fotografiere "$klein" watch-klein stand stress nacht wasser lauf "${training[@]}" \
  "${wecker[@]}"; fi
# Die größte Uhr nur mit zwei Seiten: Wo der Kopf steht, ist aus 40 und 42 mm berechnet, hier wird es nachgemessen.
if [[ satz == "$nur"* || pause == "$nur"* ]]; then
  if gross=$(suche 'Ultra 3 (49mm)' 'Ultra 2 (49mm)' '(49mm)' '(46mm)' '(45mm)'); then fotografiere "$gross" watch-gross satz pause; else fail=1; fi
fi
exit $fail
