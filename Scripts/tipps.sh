#!/usr/bin/env bash
# Macht am Lauf sichtbar, was `Bediener.touch` und `Bediener.tap(_:until:)` über die Tipps eines Bedientests festhalten. Aufruf: Scripts/tipps.sh <uitests.log>
# TIPP OHNE WIRKUNG: Die Berührung kam in der App an und bewirkte nichts. Der Test ist dann schon rot, hier stehen Ort und Ursache.
# UNRUHE nach fehlendem Text: Etwas erscheint nicht. Hier stehen die letzten Tipps davor, wo und worauf sie trafen und ob iOS sie abbrach.
# TIPP VERLOREN: Der Simulator lieferte die Berührung nicht aus, danach kam ein zweiter Tipp. Vereinzelt normal, mehr als zehn je Teil machen ihn rot.
# SCHALTER: Ergebnis der Messung in `testSchalterTippen`. „auf der rollenden Seite“ macht ihn nicht rot, soll am Lauf aber zu sehen sein.
# KEINE ANTWORT: Die App antwortet eine Minute lang nicht oder meldet keine Berührungen mehr. Dann ist die Unterscheidung blind, immer rot.
awk '/Test Case .* started/ { test = $0; sub(/^.*Tests /, "", test); sub(/\].*/, "", test) }
  /t = .*TIPP OHNE WIRKUNG / { what = $0; sub(/^.*TIPP OHNE WIRKUNG /, "", what)
    printf "::warning title=Ein Tipp bewirkte nichts::%s: %s. Lag dort eine Animation, ein Blatt oder eine Fläche ohne allowsHitTesting(false)?\n", test, what }
  /t = .*UNRUHE nach wirkungslosem Tipp/ { what = $0; sub(/^.*UNRUHE nach wirkungslosem Tipp: /, "", what)
    printf "::notice title=Bewegung beim wirkungslosen Tipp::%s: %s\n", test, what }
  /t = .*UNRUHE nach fehlendem Text/ { what = $0; sub(/^.*Zuletzt berührt: /, "", what)
    printf "::notice title=Tipps vor dem fehlenden Text::%s: %s\n", test, what }
  /t = .*TIPP VERLOREN / { what = $0; sub(/^.*TIPP VERLOREN /, "", what); lost++
    printf "::warning title=Simulator verlor einen Tipp::%s: %s. Die App bekam die Berührung nicht, der Test tippte ein zweites Mal.\n", test, what }
  /t = .*TIPP ZWEIMAL VERLOREN / { what = $0; sub(/^.*TIPP ZWEIMAL VERLOREN /, "", what)
    printf "::warning title=Auch der zweite Tipp kam nicht an::%s: %s. Liegt die Stelle unter der Home-Geste oder unter einem Fenster von iOS?\n", test, what }
  /t = .*SCHALTER [0-9]+ von / { what = $0; sub(/^.*SCHALTER /, "", what)
    printf "::notice title=Schalter in Listen::%s: Tipps %s\n", test, what }
  /t = .*KEINE ANTWORT der App/ { mute++; printf "::error title=Die App antwortet nicht::%s: Nach einem Tipp kam eine Minute lang nichts zurück. Hängt sie, oder heißen die Rufe in App/Kern/Zuruf.swift und UITests/Hilfen.swift verschieden?\n", test }
  END { if (lost > 10) printf "::error title=Zu viele verlorene Tipps::%d in diesem Teil, erlaubt sind zehn. Der Mac ist überlastet, oder ein Fenster von iOS liegt über der App.\n", lost
    if (lost > 10 || mute) exit 1 }' "${1:?Protokoll fehlt}"
