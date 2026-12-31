#!/usr/bin/env python3
"""Schreibt nach einem Absturz im Simulator kurz den Grund ins Protokoll. Aufruf: absturz.py <Name der App> <seit, Sekunden seit 1970> <Datei mit stderr der App> [Ordner mit Absturzberichten] [Sekunden warten]

Zuerst die letzten Zeilen der App selbst (dort steht der Satz eines `fatalError`), dann der neueste Bericht von macOS: Art, Grund und die obersten Aufrufe des abgestürzten Threads."""
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import time

AUFRUFE, LAENGE = 14, 400
name, seit, meldung = sys.argv[1], float(sys.argv[2]), sys.argv[3]
ordner = sys.argv[4] if len(sys.argv) > 4 else os.path.expanduser("~/Library/Logs/DiagnosticReports")
warten = float(sys.argv[5]) if len(sys.argv) > 5 else 20


def zeige(text):
    print("  " + " ".join(str(text).split())[:LAENGE])


def neuester():
    # Der Name endet am Bindestrich vor dem Datum, sonst zählte auch ein Bericht der Widgets.
    berichte = [p for p in glob.glob(os.path.join(ordner, "**", name + "-*.ips"), recursive=True) if os.path.getmtime(p) >= seit]
    return max(berichte, key=os.path.getmtime, default=None)


def lesbar(namen):
    """Swift-Namen in Klartext, wenn das Werkzeug da ist."""
    if not shutil.which("xcrun"):
        return namen
    try:
        aus = subprocess.run(["xcrun", "swift-demangle", "--simplified"], input="\n".join(namen), capture_output=True, text=True, timeout=20).stdout.splitlines()
    except (OSError, subprocess.SubprocessError):
        return namen
    return aus if len(aus) == len(namen) else namen


try:
    with open(meldung, encoding="utf-8", errors="replace") as f:
        eigene = [z.strip() for z in f if z.strip() and (not z.startswith("TEXTWACHE") or z.startswith("TEXTWACHE Höhe"))]
except OSError:
    eigene = []
for zeile in [z for z in eigene if re.search("fatal error|TEXTWACHE Höhe", z, re.I)] or eigene[-3:]:
    zeige("App: " + zeile)

# macOS schreibt den Bericht erst einige Sekunden nach dem Absturz.
ende, pfad = time.time() + warten, neuester()
while pfad is None and time.time() < ende:
    time.sleep(1)
    pfad = neuester()
if pfad is None:
    zeige(f"Kein Absturzbericht zu {name} in {ordner}")
    sys.exit()
try:
    with open(pfad, encoding="utf-8", errors="replace") as f:
        f.readline()      # Kopfzeile, danach kommt der Bericht als ein JSON
        bericht = json.load(f)
    fehler, ende_ = bericht.get("exception") or {}, bericht.get("termination") or {}
    zeige(f"Bericht: {os.path.basename(pfad)}")
    zeige("Art: " + " ".join(str(w) for w in (fehler.get("type"), fehler.get("signal"), fehler.get("subtype"), ende_.get("indicator")) if w))
    for zeilen in (bericht.get("asi") or {}).values():
        for zeile in zeilen:
            zeige("Grund: " + zeile)
    faeden = bericht.get("threads") or []
    faden = next((t for t in faeden if t.get("triggered")), None) or faeden[bericht.get("faultingThread", 0)]
    bilder = bericht.get("usedImages") or []
    aufrufe = (faden.get("frames") or [])[:AUFRUFE]
    namen = lesbar([a.get("symbol") or f"+{a.get('imageOffset', 0)}" for a in aufrufe])
    for nummer, (a, symbol) in enumerate(zip(aufrufe, namen)):
        bild = a.get("imageIndex", -1)
        woher = bilder[bild].get("name", "?") if 0 <= bild < len(bilder) else "?"
        stelle = f" ({a['sourceFile']}:{a.get('sourceLine', '?')})" if a.get("sourceFile") else ""
        zeige(f"{nummer:2} {woher}: {symbol}{stelle}")
except (OSError, ValueError, LookupError, TypeError, AttributeError) as grund:
    zeige(f"Bericht {pfad} ist nicht lesbar: {grund!r}")
