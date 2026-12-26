#!/usr/bin/env bash
# Macht am Lauf sichtbar, was `Bediener.touch` und `Bediener.tap(_:until:)` über die Tipps eines Bedientests festhalten. Aufruf: Scripts/tipps.sh <uitests.log>
# NACHGETIPPT: Die Berührung kam in der App an und bewirkte nichts. Das spricht für einen Fehler der App, mehr als zwei je Teil machen ihn rot.
# TIPP VERLOREN: Der Simulator lieferte die Berührung nicht aus, danach kam ein zweiter Tipp. Vereinzelt normal, mehr als zehn je Teil machen ihn rot.
# KEINE ANTWORT: Die App antwortet eine Minute lang nicht oder meldet keine Berührungen mehr. Dann ist die Unterscheidung blind, immer rot.
awk '/Test Case .* started/ { test = $0; sub(/^.*Tests /, "", test); sub(/\].*/, "", test) }
  /t = .*NACHGETIPPT / { what = $0; sub(/^.*NACHGETIPPT /, "", what); n++
    printf "::warning title=Ein Tipp bewirkte nichts::%s: %s. Das Bild zeigt die Seite davor: Lag dort eine Animation, ein Blatt oder eine Fläche ohne allowsHitTesting(false)?\n", test, what }
  /t = .*UNRUHE nach wirkungslosem Tipp/ { what = $0; sub(/^.*UNRUHE nach wirkungslosem Tipp: /, "", what)
    printf "::notice title=Bewegung beim wirkungslosen Tipp::%s: %s\n", test, what }
  /t = .*TIPP VERLOREN / { what = $0; sub(/^.*TIPP VERLOREN /, "", what); lost++
    printf "::warning title=Simulator verlor einen Tipp::%s: %s. Die App bekam die Berührung nicht, der Test tippte ein zweites Mal.\n", test, what }
  /t = .*TIPP ZWEIMAL VERLOREN / { what = $0; sub(/^.*TIPP ZWEIMAL VERLOREN /, "", what)
    printf "::warning title=Auch der zweite Tipp kam nicht an::%s: %s. Liegt die Stelle unter der Home-Geste oder unter einem Fenster von iOS?\n", test, what }
  /t = .*KEINE ANTWORT der App/ { mute++; printf "::error title=Die App antwortet nicht::%s: Nach einem Tipp kam eine Minute lang nichts zurück. Hängt sie, oder heißen die Rufe in App/Kern/Zuruf.swift und UITests/Hilfen.swift verschieden?\n", test }
  END { if (n > 2) printf "::error title=Zu viele Tipps ohne Wirkung::%d in diesem Teil, erlaubt sind zwei. Das ist kein Zufall mehr, die Ursache liegt vermutlich in der App.\n", n
    if (lost > 10) printf "::error title=Zu viele verlorene Tipps::%d in diesem Teil, erlaubt sind zehn. Der Mac ist überlastet, oder ein Fenster von iOS liegt über der App.\n", lost
    if (n > 2 || lost > 10 || mute) exit 1 }' "${1:?Protokoll fehlt}"
