#!/usr/bin/env python3
"""Prüft in Uhr-Bildern die Zeile mit der Uhrzeit. Liest PNG ohne fremde Pakete.

uhrkopf.py <Bild> …          Neben und über der Uhrzeit scheint nichts durch.
uhrkopf.py --kopf <Bild> …   Links steht der Kopf der Seite: hell, klein und auf derselben Höhe wie die Uhrzeit.

Links von der Uhrzeit liegt nur der dunkle Grund. Text, der beim Rollen dorthin läuft, wäre viel heller."""
import struct
import sys
import zlib


def zeilen(pfad, anteil):
    """Die obersten Zeilen des Bildes, je Punkt der hellste seiner drei Farbwerte."""
    daten = open(pfad, "rb").read()
    stelle, gepackt = 8, b""
    while stelle < len(daten):
        laenge, = struct.unpack(">I", daten[stelle:stelle + 4])
        art, inhalt = daten[stelle + 4:stelle + 8], daten[stelle + 8:stelle + 8 + laenge]
        stelle += 12 + laenge
        if art == b"IHDR":
            breite, hoehe, tiefe, farbe = struct.unpack(">IIBB", inhalt[:10])
        elif art == b"IDAT":
            gepackt += inhalt
    kanaele, je = {2: 3, 6: 4}[farbe], tiefe // 8
    punkt, zeile = kanaele * je, breite * kanaele * je
    roh, davor, bild = zlib.decompress(gepackt), bytearray(breite * kanaele * je), []
    for y in range(int(hoehe * anteil)):
        anfang = y * (zeile + 1)
        art, jetzt = roh[anfang], bytearray(roh[anfang + 1:anfang + 1 + zeile])
        for x in range(zeile):
            a = jetzt[x - punkt] if x >= punkt else 0
            b, c = davor[x], davor[x - punkt] if x >= punkt else 0
            if art == 1:
                jetzt[x] = (jetzt[x] + a) & 255
            elif art == 2:
                jetzt[x] = (jetzt[x] + b) & 255
            elif art == 3:
                jetzt[x] = (jetzt[x] + (a + b) // 2) & 255
            elif art == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                jetzt[x] = (jetzt[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        davor = jetzt
        bild.append([max(jetzt[x * punkt + k * je] for k in range(3)) for x in range(breite)])
    return bild


def hellster_punkt(pfad):
    # Die Uhrzeit endet auf der großen Uhr bei 12, auf der kleinen bei 10 Prozent der Höhe und beginnt frühestens bei 65 Prozent der Breite.
    return max(max(reihe[int(len(reihe) * 0.03):int(len(reihe) * 0.62)]) for reihe in zeilen(pfad, 0.12))


def band(bild, von, bis, grenze):
    """Erstes Band heller Zeilen zwischen zwei Anteilen der Breite: erste und letzte Zeile."""
    hell = [max(reihe[int(len(reihe) * von):int(len(reihe) * bis)]) >= grenze for reihe in bild]
    if True not in hell:
        return None
    anfang = hell.index(True)
    return anfang, next((y for y in range(anfang, len(hell)) if not hell[y]), len(hell)) - 1


def kopf(pfad):
    """Was am Kopf der Seite nicht stimmt, sonst nichts. Zwei Bildpunkte sind ein Punkt."""
    bild = zeilen(pfad, 0.3)
    uhr, wort = band(bild, 0.64, 0.97, 200), band(bild, 0.03, 0.6, 180)
    if uhr is None:
        return "keine Uhrzeit gefunden"
    if wort is None or wort[0] > uhr[1]:
        return "links neben der Uhrzeit steht nichts"
    if abs(wort[0] - uhr[0]) > 6:
        return f"der Kopf beginnt {abs(wort[0] - uhr[0]) / 2:g} Punkt {'über' if wort[0] < uhr[0] else 'unter'} der Uhrzeit"
    # Buchstaben wie g reichen etwas tiefer als Ziffern. Alles darüber hinaus ist große Schrift oder Inhalt, der hineinragt.
    if wort[1] - uhr[1] > 12:
        return "der Kopf ist zu groß oder stößt an den Inhalt darunter"
    return None


fehler = 0
prueft_kopf = sys.argv[1:2] == ["--kopf"]
for bild in sys.argv[2 if prueft_kopf else 1:]:
    if prueft_kopf:
        grund = kopf(bild)
        if grund:
            fehler = 1
            print(f"KOPF DER SEITE: {bild}: {grund}. Lösung: UhrKopf in Watch/Training/KraftBausteine.swift.")
        continue
    hell = hellster_punkt(bild)
    if hell >= 90:
        fehler = 1
        print(f"TEXT UNTER DER UHRZEIT: {bild}, hellster Punkt {hell} von 255. Lösung: UhrRollseite statt ScrollView benutzen.")
sys.exit(fehler)
