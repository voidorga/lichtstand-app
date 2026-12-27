#!/usr/bin/env bash
# Beispiele für Scripts/wiederholbar.sh. Die Zeilen sind gekürzt, aber aus echten Protokollen. Scripts/pruefe.sh ruft es auf.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0; log=$(mktemp); trap 'rm -f "$log"' EXIT

# Aufruf: fall <Name> <erwartet, Zeilen mit | getrennt>, das Protokoll kommt über die Eingabe
fall() {
  local got; cat > "$log"; got=$(Scripts/wiederholbar.sh "$log" | paste -sd'|' -)
  [ "$got" = "$2" ] || { echo "$1: erwartet '$2', bekommen '$got'"; fail=1; }
}
an() { echo "Test Case '-[LichtstandUITests.GespraecheTests $1]' started."; }
aus() { echo "Test Case '-[LichtstandUITests.GespraecheTests $1]' $2 (12.3 seconds)."; }
warten() { echo "    t =   136.95s App animations complete notification not received, will attempt to continue."; }
fehler() { echo "/Users/x/UITests/GespraecheTests.swift:165: error: -[LichtstandUITests.GespraecheTests $1] : failed - „kam keine Antwort“ erscheint nicht"; }
start() { echo "<unknown>:0: error: -[LichtstandUITests.GespraecheTests $1] : Failed to launch de.beispiel: Timed out while launching"; }
ende() { echo "	 Executed 2 tests, with 1 failure (0 unexpected) in 20.1 (20.2) seconds"; }
ziel=LichtstandUITests/GespraecheTests

{ an testA; aus testA passed; ende; } | fall "alles grün" ""
{ an testA; warten; aus testA passed; ende; } | fall "gewartet, aber grün" ""
{ an testA; start testA; aus testA failed; ende; } | fall "Start gescheitert" "START $ziel/testA"
{ an testA; warten; fehler testA; fehler testA; aus testA failed; an testB; aus testB passed; ende; } | fall "Hänger vor dem Fehler" "HAENGER $ziel/testA"
{ an testA; fehler testA; warten; aus testA failed; ende; } | fall "Fehler vor dem Hänger" ""
{ an testA; warten; aus testA passed; an testB; fehler testB; aus testB failed; ende; } | fall "Hänger nur im Test davor" ""
{ an testA; warten; fehler testA; aus testA failed; an testB; fehler testB; aus testB failed; ende; } | fall "ein echter Fehler daneben" ""
{ an testA; warten; fehler testA; aus testA failed; an testB; start testB; aus testB failed; ende; } | fall "beides" "HAENGER $ziel/testA|START $ziel/testB"
{ an testA; warten; fehler testA; } | fall "Zeitgrenze mitten im Test" ""
{ an testA; warten; echo "Restarting after unexpected exit, crash, or test timeout"; fehler testA; aus testA failed; ende; } | fall "Absturz" ""
exit $fail
