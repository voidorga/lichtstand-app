#!/usr/bin/env bash
# Gegenproben für das, was Scripts/bilder.sh an den Uhr-Bildern prüft: uhrkopf.py, textwache.py und absturz.py. Läuft ohne Simulator, Scripts/pruefe.sh ruft es auf.
set -uo pipefail
cd "$(dirname "$0")/.."
command -v python3 >/dev/null || { echo "python3 fehlt, ohne es gibt es keine Gegenproben. Lösung: apt-get install python3"; exit 1; }
dir=$(mktemp -d); trap 'rm -r "$dir"' EXIT; fail=0

# Aufruf: gleich <Name> <bekommen> <erwarteter Teil, leer = gar nichts>
gleich() {
  if [ -z "$3" ]; then [ -z "$2" ] && return; elif [[ $2 == *"$3"* ]]; then return; fi
  echo "$1: erwartet '$3', bekommen '$2'"; fail=1
}

# Ein Bild so groß wie auf der Uhr mit 42 mm, Uhrzeit rechts bei Zeile 34 bis 56. Dazu links ein Kasten: erste und letzte Zeile, Helligkeit.
bild() {
  python3 -I - "$dir/bild.png" "$@" <<'PY'
import struct, sys, zlib
pfad, von, bis, hell = sys.argv[1], *map(int, sys.argv[2:5])
def punkt(x, y):
    if 34 <= y <= 56 and 288 <= x < 344: return b"\xff\xff\xff"
    if von <= y <= bis and 30 <= x < 130: return bytes([hell, hell // 2, 0])
    return b"\x20\x14\x08"
roh = b"".join(b"\0" + b"".join(punkt(x, y) for x in range(374)) for y in range(446))
teil = lambda art, inhalt: struct.pack(">I", len(inhalt)) + art + inhalt + struct.pack(">I", zlib.crc32(art + inhalt))
open(pfad, "wb").write(b"\x89PNG\r\n\x1a\n" + teil(b"IHDR", struct.pack(">IIBBBBB", 374, 446, 8, 2, 0, 0, 0)) + teil(b"IDAT", zlib.compress(roh)) + teil(b"IEND", b""))
PY
}
kopf() { bild "$2" "$3" "$4"; gleich "Kopf, $1" "$(python3 Scripts/uhrkopf.py --kopf "$dir/bild.png")" "$5"; }
kopf "neben der Uhrzeit" 35 57 255 ""
kopf "mit Unterlänge" 34 62 255 ""
kopf "unter der Uhrzeit, wie watchOS den Titel setzt" 70 92 255 "steht nichts"
kopf "grau statt farbig" 35 57 120 "steht nichts"
kopf "zu tief" 44 66 255 "5 Punkt unter der Uhrzeit"
kopf "Inhalt beim Rollen über dem Kopf" 20 57 255 "über der Uhrzeit"
kopf "Inhalt ragt hinein" 35 90 255 "stößt an den Inhalt"
bild 0 0 0; gleich "Always-On, links frei" "$(python3 Scripts/uhrkopf.py "$dir/bild.png")" ""
bild 35 57 200; gleich "Always-On, links Text" "$(python3 Scripts/uhrkopf.py "$dir/bild.png")" "TEXT UNTER DER UHRZEIT"

text() { printf '%b' "$2" >"$dir/stderr"; gleich "Text, $1" "$(python3 Scripts/textwache.py seite "$dir/stderr" 0)" "$3"; }
text "alles passt" 'Rauschen\nTEXTWACHE Probe gut\nTEXTWACHE fertig, 7 Texte\n' ""
text "gekürzt" 'TEXTWACHE Probe gut\nTEXTWACHE gekürzt bei x 60 bis 80, y 50 bis 70\nTEXTWACHE fertig, 7 Texte\n' "gekürzt bei x 60"
text "übereinander" 'TEXTWACHE Probe gut\nTEXTWACHE überdeckt bei a und b\nTEXTWACHE fertig, 7 Texte\n' "überdeckt bei a und b"
text "Probe versagt" 'TEXTWACHE Probe schlecht: [false, false]\nTEXTWACHE fertig, 7 Texte\n' "Probe schlecht"
text "Seite rollt" 'TEXTWACHE Höhe: pause rollt und braucht 170 von 156 Punkt\nTEXTWACHE Probe gut\nTEXTWACHE fertig, 7 Texte\n' "SEITE ZU HOCH: seite: pause rollt und braucht 170 von 156 Punkt"
text "gar nicht gemessen" 'Rauschen\n' "nicht gemessen"

# Ein Bericht, wie macOS ihn schreibt: erst eine Kopfzeile, dann der Bericht.
berichte="$dir/Berichte"; mkdir "$berichte"
absturz() { python3 Scripts/absturz.py LichtstandWatch "$1" "$dir/stderr" "$berichte" 0; }
echo 'Watch/Seiten/WatchBausteine.swift:140: Fatal error: Fertig ist ohne Scrollen nicht ganz zu sehen' >"$dir/stderr"
gleich "Absturz ohne Bericht, Satz der App" "$(absturz 0)" "Fertig ist ohne Scrollen nicht ganz zu sehen"
printf 'TEXTWACHE Höhe: pause rollt und braucht 170 von 156 Punkt\nTEXTWACHE Probe gut\n' >>"$dir/stderr"
gleich "Absturz, Seite zu hoch" "$(absturz 0)" "pause rollt und braucht 170"
gleich "Absturz ohne Bericht" "$(absturz 0)" "Kein Absturzbericht"
python3 -I - "$berichte/LichtstandWatch-2026-01-01-000000.ips" <<'PY'
import json, sys
faden = {"triggered": True, "frames": [{"imageOffset": 7, "symbol": "_assertionFailure", "imageIndex": 0}] + [{"imageOffset": n, "imageIndex": 1, "sourceFile": "WatchBausteine.swift", "sourceLine": 140} for n in range(40)]}
bericht = {"exception": {"type": "EXC_BREAKPOINT", "signal": "SIGTRAP"}, "termination": {"indicator": "Trace/BPT trap: 5"}, "asi": {"libswiftCore.dylib": ["Fatal error: Grund aus dem Bericht"]},
           "faultingThread": 1, "threads": [{"frames": [{"symbol": "falscher_thread", "imageIndex": 0}]}, faden], "usedImages": [{"name": "libswiftCore.dylib"}, {"name": "LichtstandWatch"}]}
open(sys.argv[1], "w").write('{"app_name":"LichtstandWatch"}\n' + json.dumps(bericht, indent=1))
PY
got=$(absturz 0)
gleich "Absturz, Art" "$got" "EXC_BREAKPOINT SIGTRAP Trace/BPT trap: 5"
gleich "Absturz, Grund" "$got" "Grund aus dem Bericht"
gleich "Absturz, Aufruf" "$got" "0 libswiftCore.dylib: _assertionFailure"
gleich "Absturz, Stelle" "$got" "LichtstandWatch: +0 (WatchBausteine.swift:140)"
[[ $got == *falscher_thread* ]] && { echo "Absturz: zeigt den falschen Thread"; fail=1; }
[ "$(wc -l <<<"$got")" -le 20 ] || { echo "Absturz: Bericht nicht gekürzt"; fail=1; }
mv "$berichte/LichtstandWatch-2026-01-01-000000.ips" "$berichte/LichtstandWatchWidgets-2026-01-01-000000.ips"
gleich "Absturz, Bericht der Widgets zählt nicht" "$(absturz 0)" "Kein Absturzbericht"
mv "$berichte/LichtstandWatchWidgets-2026-01-01-000000.ips" "$berichte/LichtstandWatch-2026-01-01-000000.ips"
gleich "Absturz, alter Bericht zählt nicht" "$(absturz 9999999999)" "Kein Absturzbericht"
echo 'kaputt' >"$berichte/LichtstandWatch-2026-01-01-000000.ips"
gleich "Absturz, Bericht kaputt" "$(absturz 0)" "nicht lesbar"

# Aufruf: lauf <Name> <ja|nein> <Zeilen von launchctl list>
lauf() { got=nein; if printf '%b' "$3" | Scripts/bilder.sh laeuft de.app.watch; then got=ja; fi; gleich "Läuft, $1" "$got" "$2"; }
lauf "die App" ja 'PID\tStatus\tLabel\n71\t0\tUIKitApplication:de.app.watch[1a2b][rb-legacy]\n'
lauf "nur die Widgets" nein '72\t0\tUIKitApplication:de.app.watch.widgets[1a2b][rb-legacy]\n'
lauf "Widgets und App" ja '72\t0\tde.app.watch.widgets\n71\t0\tde.app.watch\n'
lauf "App mit längerem Namen" nein '73\t0\tUIKitApplication:de.app.watcher[1a2b]\n74\t0\tx.de.app.watch\n'
lauf "kein Prozess mehr" nein '-\t0\tUIKitApplication:de.app.watch[1a2b][rb-legacy]\n'
lauf "gar nichts" nein ''
exit $fail
