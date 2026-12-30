#!/usr/bin/env python3
"""Erzeugt den Weckton der App: App/Weckton.wav. Nur neu ausführen, wenn sich der Klang ändern soll.
Tiefe Rechteckpulse mit 520 Hz im Wechsel mit hohen Tönen um 3 kHz, dort ist das Ohr am empfindlichsten.
Laut ab dem ersten Ton, kein Einblenden, die Muster wechseln. Unter 30 Sekunden: Das verlangt iOS bei Mitteilungen, für Wecker nennt Apple keine Grenze."""
import math, pathlib, struct, wave

RATE = 44100
LOW, HIGH = 520, (2600, 3300)

def square(frequency, t):
    """Rechteck aus ungeraden Obertönen bis 9 kHz, ohne die Störtöne eines harten Rechtecks."""
    return sum(math.sin(2 * math.pi * frequency * k * t) / k for k in range(1, int(9000 / frequency) + 1, 2)) * 4 / math.pi

def pulse(seconds, gap, tone):
    """Ein Ton mit Pause. Zwei Millisekunden Flanke verhindern nur das Knacken."""
    count, edge, out = int(seconds * RATE), int(0.002 * RATE), []
    for i in range(count):
        level = min(1, (i + 1) / edge, (count - i) / edge)
        out.append(level * max(-1.0, min(1.0, 1.3 * tone(i / RATE))))
    return out + [0.0] * int(gap * RATE)

low = lambda t: square(LOW, t)
siren = lambda speed: lambda t: square(HIGH[int(t * speed) % 2], t)
both = lambda t: 0.6 * square(LOW, t) + 0.7 * square(HIGH[int(t * 12) % 2], t)

deep, shrill = pulse(0.32, 0.08, low), pulse(0.8, 0.08, siren(10))
fast, full = pulse(0.09, 0.05, siren(40)), pulse(0.5, 0.08, both)
blocks = [deep * 3 + shrill, fast * 6 + full * 2, deep * 2 + full * 2, shrill + fast * 8]
order = [0, 1, 2, 3, 1, 0, 3, 2, 0, 3, 1, 2]
samples = []
for index in order: samples += blocks[index]
samples = samples[:28 * RATE]

path = pathlib.Path(__file__).resolve().parent.parent / 'App/Weckton.wav'
with wave.open(str(path), 'wb') as file:
    file.setnchannels(1); file.setsampwidth(2); file.setframerate(RATE)
    file.writeframes(b''.join(struct.pack('<h', round(32000 * x)) for x in samples))
rms = math.sqrt(sum(x * x for x in samples) / len(samples))
print(f'{path.name}: {len(samples) / RATE:.1f} s, Mittel {20 * math.log10(rms):.1f} dB unter Vollaussteuerung')
