#!/usr/bin/env python3
"""Liest, was `Textwache` in der Uhr-App gemessen hat: gekürzter Text, Text über Text und zu hohe Seiten. Aufruf: textwache.py <Name der Seite> <Datei mit stderr der App> [Sekunden warten]

Ohne Ergebnis oder mit misslungener Probe ist die Seite nicht geprüft, auch das zählt als Fehler."""
import sys
import time

name, datei = sys.argv[1:3]
bis = time.time() + float(sys.argv[3] if len(sys.argv) > 3 else 12)
while True:
    with open(datei, encoding="utf-8", errors="replace") as f:
        zeilen = [z.split("TEXTWACHE ", 1)[1].strip() for z in f if "TEXTWACHE " in z]
    fertig = any(z.startswith("fertig") for z in zeilen) and any(z.startswith("Probe") for z in zeilen)
    if fertig or time.time() >= bis:
        break
    time.sleep(0.5)
funde = [z for z in zeilen if z.startswith(("gekürzt", "überdeckt", "Höhe", "Probe schlecht"))]
if not fertig:
    funde.append("nicht gemessen, die App hat kein Ergebnis geschrieben")
for fund in dict.fromkeys(funde):
    if fund.startswith("Höhe"):
        print(f"SEITE ZU HOCH: {name}: {fund[6:]}. Lösung: weniger Inhalt in der engen Fassung, oder was mitwächst, nennt bei offener Höhe nicht sein kleinstes Maß (belowClock in Watch/Training/KraftBausteine.swift).")
        continue
    print(f"TEXT PASST NICHT: {name}: {fund}. Lösung: mehr Platz, kleinere Schrift oder UhrName benutzen (Watch/Kern/Textwache.swift).")
sys.exit(1 if funde else 0)
