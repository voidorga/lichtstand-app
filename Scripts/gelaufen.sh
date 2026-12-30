#!/usr/bin/env bash
# Hat jeder einzeln genannte Test wirklich bestanden? xcodebuild übergeht einen Namen, den es nicht kennt, und bleibt grün.
# Es zählt der letzte Durchgang des Tests: Nach einem Startfehler des Simulators läuft er einmal neu (Scripts/wiederholbar.sh). Übersprungen gilt als nicht geprüft.
# Aufruf: Scripts/gelaufen.sh <uitests.log> [LichtstandUITests/<Klasse>/<Test> …], ganze Klassen werden übergangen. Beispiele in Scripts/teile-test.sh
set -uo pipefail
log=${1:?Protokoll fehlt}; shift
awk -v auswahl="$*" '
  match($0, /Test Case .-\[LichtstandUITests\.[A-Za-z0-9_]+ [A-Za-z0-9_]+\]. (started|passed|failed|skipped)/) {
    zeile = substr($0, RSTART, RLENGTH); stand = zeile; sub(/^.* /, "", stand)
    sub(/^.*-\[LichtstandUITests\./, "", zeile); sub(/\].*$/, "", zeile); sub(/ /, "/", zeile); letzter[zeile] = stand
  }
  END {
    text["started"] = "begann, hat aber kein Ergebnis"; text["failed"] = "ist gescheitert"; text["skipped"] = "wurde übersprungen"; text[""] = "lief nicht"
    n = split(auswahl, gewollt, /[ \t\n]+/)
    for (i = 1; i <= n; i++) {
      if (split(gewollt[i], stueck, "/") != 3) continue
      test = stueck[2] "/" stueck[3]
      if (letzter[test] != "passed") { printf "::error title=Test nicht bestanden::%s %s.\n", test, text[letzter[test]]; rot = 1 }
    }
    exit rot
  }' "$log"
