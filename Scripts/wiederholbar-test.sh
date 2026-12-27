#!/usr/bin/env bash
# Beispiele für Scripts/wiederholbar.sh. Die Zeilen sind gekürzt, aber aus echten Protokollen. Scripts/pruefe.sh ruft es auf.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0; log=$(mktemp); trap 'rm -f "$log"' EXIT

# Aufruf: fall <Name> <erwartet, Zeilen mit | getrennt> <Zeile …>, jede Zeile „<Art> <Test>“
fall() {
  local name=$1 want=$2 got step kind test; shift 2; : > "$log"
  for step in "$@"; do
    kind=${step%% *}; test="LichtstandUITests.GespraecheTests ${step#* }"
    case $kind in
      an) echo "Test Case '-[$test]' started." ;;
      app) echo "    t =     0.11s     Launch de.beispiel" ;;
      warten) echo "    t =   136.95s App animations complete notification not received, will attempt to continue." ;;
      fehler) echo "/Users/x/UITests/GespraecheTests.swift:165: error: -[$test] : failed - „kam keine Antwort“ erscheint nicht" ;;
      wirkungslos) echo "/Users/x/UITests/Hilfen.swift:228: error: -[$test] : failed - Der Tipp auf „Prüfen“ kam in der App an und bewirkte nichts" ;;
      ruhelos) echo "/Users/x/UITests/KIEssenTests.swift:425: error: -[$test] : failed - gross-Die App kommt nicht zur Ruhe: 3" ;;
      start) echo "<unknown>:0: error: -[$test] : Failed to launch de.beispiel: Timed out while launching" ;;
      absturz) echo "Restarting after unexpected exit, crash, or test timeout" ;;
      gut) echo "Test Case '-[$test]' passed (12.3 seconds)." ;;
      rot) echo "Test Case '-[$test]' failed (12.3 seconds)." ;;
      ende) echo "	 Executed 2 tests, with 1 failure (0 unexpected) in 20.1 (20.2) seconds" ;;
      *) echo "Unbekannte Zeile im Beispiel: $step" >&2; exit 2 ;;
    esac >> "$log"
  done
  got=$(Scripts/wiederholbar.sh "$log" | paste -sd'|' -)
  [ "$got" = "$want" ] || { echo "$name: erwartet '$want', bekommen '$got'"; fail=1; }
}
A=LichtstandUITests/GespraecheTests/testA B=LichtstandUITests/GespraecheTests/testB

fall "alles grün" "" "an testA" app "gut testA" ende
fall "gewartet, aber grün" "" "an testA" app warten "gut testA" ende
fall "Start gescheitert" "START $A" "an testA" app "start testA" "rot testA" ende
fall "Start gescheitert, der Rest folgt daraus" "START $A" "an testA" app "start testA" "fehler testA" "rot testA" ende
fall "Hänger vor dem Fehler" "HAENGER $A" "an testA" app warten "fehler testA" "fehler testA" "rot testA" "an testB" app "gut testB" ende
fall "beides" "HAENGER $A|START $B" "an testA" app warten "fehler testA" "rot testA" "an testB" app "start testB" "rot testB" ende
fall "Fehler vor dem Hänger" "" "an testA" app "fehler testA" warten "rot testA" ende
fall "Fehler vor und nach dem Hänger" "" "an testA" app "fehler testA" warten "fehler testA" "rot testA" ende
fall "Hänger nur im Test davor" "" "an testA" app warten "gut testA" "an testB" app "fehler testB" "rot testB" ende
fall "Hänger nur vor dem letzten Start" "" "an testA" app warten app "fehler testA" "rot testA" ende
fall "Hänger nur in der Wiederholung davor" "" "an testA" app warten "gut testA" "an testA" "fehler testA" "rot testA" ende
fall "Fehler nach gelungenem zweiten Start" "" "an testA" app "start testA" app "fehler testA" "rot testA" ende
fall "ein echter Fehler daneben" "" "an testA" app warten "fehler testA" "rot testA" "an testB" app "fehler testB" "rot testB" ende
fall "Tipp ohne Wirkung nach einem Hänger" "" "an testA" app warten "wirkungslos testA" "rot testA" ende
fall "Test prüft selbst auf Ruhe" "" "an testA" app warten "ruhelos testA" "rot testA" ende
fall "Zeitgrenze mitten im Test" "" "an testA" app warten "fehler testA"
fall "Absturz" "" "an testA" app warten absturz "fehler testA" "rot testA" ende
exit $fail
