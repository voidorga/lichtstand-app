#!/usr/bin/env bash
# Nennt die Tests, die nicht an der App scheiterten und deshalb einmal neu laufen dürfen, je Zeile „<Grund> <Test für -only-testing:>“:
# START: Der Simulator konnte die App nicht starten. HAENGER: XCTest bekam das Ende einer Animation nicht gemeldet und wartete vor dem Fehler schon eine
# Minute je Schritt. Die App steht dann nicht still, aber der Test verpasst, was nur kurz zu sehen ist (Issue 15).
# Nennt nichts, sobald in dem Durchgang irgendetwas anderes schiefging: Fehler der App werden nie wiederholt.
# Aufruf: Scripts/wiederholbar.sh <Protokoll eines einzelnen xcodebuild-Durchgangs>, Beispiele in Scripts/wiederholbar-test.sh
awk '
  /Restarting after unexpected exit|Lost connection to the application|[Cc]rashed/ { other = 1 }
  /App animations complete notification not received/ { if (now != "") waited[now] = 1 }
  /error: -\[/ {
    test = $0; sub(/^.*error: -\[/, "", test); text = test; sub(/\].*$/, "", test); sub(/^[^]]*\] : /, "", text)
    # Nur der erste Fehler eines Tests zählt, die weiteren folgen daraus.
    if (test in why) next
    # „<unknown>:0“: gemeldet vom System, nicht von einer Prüfung im Test. Der Rest muss ein abgelaufenes Zeitlimit beim Start sein.
    if ($0 ~ /^<unknown>:0: / && text ~ /^Failed to (get background assertion|get launch progress|launch) .*Timed out/) why[test] = "START"
    else if (test in waited) why[test] = "HAENGER"
    else other = 1
    next
  }
  /error: / { other = 1 }
  /^Test Case .* started\.?/ { open++; now = $0; sub(/^.*-\[/, "", now); sub(/\].*$/, "", now) }
  /^Test Case .* (passed|failed|skipped) \(/ { open--; now = "" }
  /Executed [0-9]+ tests?,/ { complete = 1 }
  /^Test Case .* failed \(/ { test = $0; sub(/^.*-\[/, "", test); sub(/\].*$/, "", test); failed[++n] = test }
  END {
    # Abgebrochen: Tests ohne Ergebnis liefen nie, eine Wiederholung nur der gescheiterten machte den Teil fälschlich grün.
    if (open != 0 || !complete) other = 1
    for (i = 1; i <= n; i++) if (!(failed[i] in why)) other = 1
    if (!other) for (i = 1; i <= n; i++) { name = failed[i]; gsub(/[. ]/, "/", name); print why[failed[i]], name }
  }' "${1:?Protokoll fehlt}"
