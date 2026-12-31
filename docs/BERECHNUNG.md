# So rechnet Lichtstand

Dieses Dokument beschreibt jeden Wert der App: Eingaben, Formel, Begründung, Quellen und Grenzen.
Der Code dazu liegt in `Packages/LichtstandKit/Sources/LichtstandKit/Rechnung/`.

**Was ist Wissenschaft, was ist eigene Festlegung?**

- Mit **[Q]** markierte Zahlen stammen aus der verlinkten Quelle.
- **Alles andere ist eine eigene Festlegung:** alle Gewichte, Punktekurven, Schwellen, Deckel und die Skala 0 bis 100. Sie sind begründet und mit Tests abgesichert, aber nicht an echten Nutzerdaten geprüft. Die Scores sind mit denen anderer Apps nicht vergleichbar.
- Lichtstand ist kein Medizinprodukt. Kein Wert ist eine Diagnose.

## Grundregeln

- **Fehlt eine Messung, fehlt der Wert** (`nil`), nie eine 0. Fehlt ein Bestandteil eines Scores, verteilt sich sein Gewicht anteilig auf die übrigen. Ausnahme ist die [Erholung](#erholung).
- **Kurven** sind Stützpunkte `x→Punkte`, dazwischen linear, außerhalb gilt der Randwert.
- **Persönlicher üblicher Bereich:** Mittel und Streuung der 60 Tage *vor* dem bewerteten Tag, der Tag selbst zählt nicht. Bei wenigen Nächten wird die Streuung zu einem festen Vorwert gezogen, der wie 5 zusätzliche Nächte wirkt. So entstehen am Anfang keine Ausschläge aus Zufall. `z` ist der Abstand vom Mittel in Streuungen.
- **HRV wird logarithmiert**, weil sie schief verteilt ist. Üblich in der Sportforschung: [Plews 2013](https://pubmed.ncbi.nlm.nih.gov/23852425/).
- **Tage** folgen dem Kalender, auch mit 23 oder 25 Stunden bei der Zeitumstellung. Eine Nacht gehört zum Tag des Aufwachens.
- **Reisen:** Apple Health liefert zu Schlafdaten meist die Zeitzone mit, in der geschlafen wurde. Aufwachzeiten und die Einordnung als Nacht folgen ihr. Fehlt sie, gilt die Zeitzone des Geräts. Zu welchem Kalendertag eine Nacht gehört, richtet sich immer nach dem Gerät.
- Doppelt erfasste Trainings (über 50 % Überlappung) zählen einmal. Unmögliche Messwerte werden verworfen.

## Schlaf

**Eingaben:** Schlafphasen, Bettzeit, Puls, Nickerchen, Belastung des Vortags, Alter, Geschlecht, eigenes Schlafziel.

### Score

| Teil | Gewicht | Kurve |
|---|---|---|
| Schlafdauer ÷ Bedarf | 45 % | 0,3→0 · 0,5→18 · 0,7→43 · 0,8→60 · 0,9→80 · 1→97 · 1,05→100 |
| Effizienz: Schlaf ÷ (Schlaf + Wachzeit) | 20 % | 80 %→0 · 84 %→15 · 87,5 %→40 · 92 %→75 · 96 %→100 |
| Regelmäßigkeit: Abweichung in Min. | 11 % | 0→100 · 30→90 · 60→65 · 120→25 · 180→0 |
| Durchschlafen: Wachphasen ab 5 Min. | 7 % | 1→100 · 2→75 · 3→55 · 4→38 · 6→10 · 8→0 |
| Tiefschlaf ÷ Ziel | 6 % | 0→0 · 0,5→45 · 0,8→80 · 1→95 · 1,2→100 |
| REM ÷ Ziel | 6 % | wie Tiefschlaf |
| Pulsabsenkung | 5 % | −5 %→0 · 0→20 · 5 %→45 · 10 %→75 · 15 %→92 · 20 %→100 |

Über 85 sehr gut, 70 bis 85 normal, unter 70 schwach. Es zählt der gerundete Wert, wie er in der App steht.

**Begründung:** Dauer ist am zuverlässigsten messbar und am besten untersucht, daher der größte Teil. Schlafphasen schätzt eine Uhr nur ungefähr, und [Fachleute sind sich nicht einig](https://pubmed.ncbi.nlm.nih.gov/28346153/), ob ihre Anteile guten Schlaf anzeigen [Q], deshalb zusammen 12 %. Die Prozentwerte neben den Phasen beziehen sich auf die ganze Nacht mit der wachen Zeit und ergeben zusammen 100 %.

- **Wach in der Nacht:** Richtwerte der [National Sleep Foundation 2017](https://pubmed.ncbi.nlm.nih.gov/28346153/) sind höchstens 20 Min. und eine Wachphase, bei Älteren 30 Min. und zwei, dazu höchstens 30 Min. zum Einschlafen [Q]. Bis dahin gibt es alle Punkte: 20 Min. in 8 Std. sind 96 %. Bis zu 30 Min. zum Einschlafen und ab 65 Jahren 10 weitere Min. zählen nicht als Wachzeit. Die Effizienz bewertet nur, wie lange man wach lag, das Durchschlafen nur, wie oft. So kostet dieselbe Minute nicht zweimal. Die Kurve fällt danach steil, weil Uhren die Wachzeit [zu kurz messen](https://pmc.ncbi.nlm.nih.gov/articles/PMC12038347/) [Q].
- **Regelmäßigkeit:** Mittel der Abweichungen beim Einschlafen und beim Aufwachen von den eigenen üblichen Zeiten der 14 Tage davor (Median, Ortszeit des Schlafs). In einer [Beobachtungsstudie](https://pubmed.ncbi.nlm.nih.gov/37738616/) hing sie stärker mit der Sterblichkeit zusammen als die Dauer [Q]. Der Teil fehlt bei weniger als 5 Nächten davor und ohne übliche Zeit: wenn 3 Nächte mehr als 4 Std. daneben liegen oder 40 % der Nächte mehr als 75 Min. Das trifft vor allem wechselnde Schichten, aber auch, wer sehr unregelmäßig schläft. Ein spätes Wochenende zählt normal. Bis das erkannt ist, kosten die ersten Nächte nach einem Wechsel bis zu 11 Punkte. Mehr als 11 % zählt sie nie, auch wenn andere Teile fehlen. Der Teil steht nur auf der Schlafseite und geht an keine KI.
- **Tiefschlafziel:** 13 % (Mann) bzw. 14 % (Frau) des Bedarfs bis 30 Jahre, fällt bis 70 um 4 Prozentpunkte. Unbekannt: 12,5 %.
- **REM-Ziel:** 21 % des Bedarfs.
- **Pulsabsenkung:** 1 − [Puls im Schlaf](#hrv-und-puls-im-schlaf) ÷ Wachpuls der 16 Stunden davor, ohne Trainings und die 30 Minuten danach. Braucht mindestens 24 Wachmessungen. Wache Zeiten in der Nacht zählen nicht zum Puls im Schlaf.

### Eine Nacht oder zwei

- Einträge mehrerer Quellen: Phasen gehen vor reinen Schlafzeiten, die Uhr vor dem iPhone. Quellen, die weniger als halb so viel Schlaf kennen wie die längste, zählen nicht.
- Pausen bis 1 Stunde gehören immer zur selben Schlafzeit.
- Längere Pausen bis 3 Stunden verbinden zwei Blöcke zu einer Nacht, wenn die Pause ganz zwischen 22 und 8 Uhr liegt. Sie zählt dann als Wachzeit, auch in den Schlafphasen, ihre Pulswerte und HRV zählen nicht zur Nacht.
- Alles andere bleibt getrennt. Der längste Schlaf, der an einem Tag endet, ist der Hauptschlaf: ab 3 Stunden zu jeder Uhrzeit, ab 90 Minuten mitten in der Nacht. Der Rest zählt als Nickerchen.

Die Grenzen sind eigene Festlegungen.

### HRV und Puls im Schlaf

Beide zählen nur in Abschnitten mit Schlaf im Hauptschlaf: nicht wach, nicht „im Bett“, nicht in Lücken zwischen zwei Schlafblöcken.

**HRV als RMSSD** aus den einzelnen Herzschlägen, die die Uhr in kurzen Messreihen speichert:

1. Abstand = Zeit zwischen zwei benachbarten Schlägen. Fehlen davor Schläge, gibt es keinen Abstand, und über die Lücke hinweg wird nichts verglichen.
2. Es zählen nur Abstände von 300 bis 2000 ms (30 bis 200 Schläge pro Minute).
3. Ein Abstand gilt als gestört, wenn er vom örtlichen Median (je 5 Abstände davor und danach) weiter abweicht als `3,5 × Median aller dieser Abweichungen in der Messreihe + 10 ms` oder als 45 %. Unterschied = Abstand minus voriger Abstand, nur wenn beide gültig sind. Bleibt der Puls beim neuen Abstand, zählt er danach weiter.
4. `RMSSD = √(Mittel der quadrierten Unterschiede)`, in Millisekunden.
5. Eine Messreihe zählt nur mit mindestens 20 gültigen Unterschieden und höchstens 15 % gestörten und unmöglichen Abständen. Lücken, die die Uhr selbst meldet, sind keine Störung. Auch der Rest darf nicht sprunghaft sein: Sind die größten Unterschiede (90 %) mehr als `3,5 × (die kleineren (35 %) + 4 ms)` und zugleich aufeinanderfolgende gegenläufig (Autokorrelation unter −0,3), zählt die Messreihe nicht. Dasselbe gilt, wenn mehr als 10 % der gültigen Abstände um über 20 % des mittleren Abstands vom örtlichen Median abweichen und aufeinanderfolgende Abstände gegenläufig sind (Autokorrelation unter −0,2). Das greift, wenn so viele Schläge falsch sind, dass kleine Unterschiede zum Vergleich fehlen.
6. Wert der Nacht = Mittel der Messreihen, die ganz im Schlaf liegen und zählen. Ab drei guten fallen vorher die weg, die über dem Doppelten oder unter der Hälfte ihres Medians liegen. Eine Uhr misst oft nur alle vier Stunden, das sind ein oder zwei Messreihen je Nacht, selten drei. Der Faktor 2 greift dann fast nie. Wie viele zählten, steht auf der Seite des Werts. Ohne eine gute hat die Nacht keinen Wert, und es gibt für sie keine Erholung.
7. Der Wert erscheint erst, wenn alle Messreihen der Nacht gelesen sind. Auf eine, die sich nicht lesen lässt, wartet die Nacht eine Stunde, eine ältere Nacht gar nicht.

Beispiel für die Formel: Abstände von 1000, 1030, 1070, 1000 ms ergeben die Unterschiede 30, 40 und −70, also √(7400 ÷ 3) = 49,7 ms.

RMSSD beschreibt die schnellen Schwankungen von Schlag zu Schlag, die vor allem der Vagusnerv steuert ([Shaffer 2017](https://pubmed.ncbi.nlm.nih.gov/29034226/)). Alle Grenzen, die 20 Unterschiede und der Faktor 2 aus Schritt 6 sind eigene Festlegungen. Der örtliche Median und ein Maßstab aus der Streuung lehnen sich an [Lipponen und Tarvainen 2019](https://doi.org/10.1080/03091902.2019.1640306) an. Anders als dort gilt der Maßstab für die ganze Messreihe, weil diese nur rund eine Minute lang ist, und falsche Schläge werden weggelassen statt korrigiert.

**Warum der Maßstab mitwächst:** Ein Schlag an falscher Stelle macht einen Abstand zu lang und den nächsten zu kurz. Bei ruhiger HRV fällt schon wenig auf, bei hoher ist dieselbe Abweichung normales Atmen. Feste Grenzen wie 250 ms oder ein Anteil am Abstand treffen deshalb immer eine Seite falsch. Verglichen mit **nachgestellten** Messreihen von 62 Sekunden mit ungleich langen und tiefen Atemzügen. Die 0 % ohne Störung gelten nur für sie, [echte Schlagfolgen](#an-echten-schlagfolgen-geprüft) verlieren mehr. Verschobene Schläge sitzen 50 bis 250 ms falsch. Mittlere Abweichung vom wahren Wert (Median), in Klammern der Anteil der Messreihen, die zählen. „Vorher“ ist die Regel mit 30 %, 250 ms und 5,2 × halbem Quartilsabstand der Unterschiede:

| Abstand, wahre RMSSD | verschobene Schläge | vorher | jetzt |
|---|---|---|---|
| 1150 ms, 50 ms | keine | 0 % (100 %) | 0 % (99 %) |
| 1150 ms, 130 ms | keine | −10 % (100 %) | 0 % (98 %) |
| 850 ms, 130 ms | keine | −16 % (100 %) | 0 % (100 %) |
| 1150 ms, 180 ms | keine | −22 % (25 %) | 0 % (97 %) |
| 1150 ms, 50 ms | 3 % | +1 % (100 %) | +1 % (96 %) |
| 1150 ms, 130 ms | 3 % | −10 % (96 %) | +2 % (97 %) |
| 1150 ms, 50 ms | 10 % | +26 % (90 %) | +16 % (79 %) |
| 1150 ms, 90 ms | 10 % | +4 % (83 %) | +16 % (82 %) |
| 1150 ms, 50 ms | 25 % | +68 % (20 %) | +103 % (18 %) |
| 1150 ms, 90 ms | 25 % | +18 % (17 %) | +62 % (43 %) |
| 1150 ms, 50 ms | jeder vierte | +120 % (12 %) | +219 % (48 %) |
| 1150 ms, 90 ms | jeder vierte | +36 % (3 %) | +97 % (48 %) |
| 1150 ms, 50 ms | 50 % | – (0 %) | +272 % (7 %) |
| 1150 ms, 90 ms | 50 % | – (0 %) | +122 % (10 %) |
| 1150 ms, 50 ms | 95 % | – (0 %) | +449 % (3 %) |
| 1150 ms, 90 ms | 95 % | – (0 %) | +230 % (6 %) |

**Warum das Mittel ohne grobe Ausreißer:** In ruhigen Nächten ist das Mittel genauer als der Median. Eine unerkannte Störung zieht es aber weit nach oben, denn sie macht aus der HRV leicht das Doppelte und mehr. Deshalb fallen ab drei guten Messreihen die weg, die weiter als Faktor 2 von ihrem Median entfernt sind. Bei ein oder zwei Messreihen ändert die Regel nichts. Verglichen mit nachgestellten Nächten bei rund 50 ms, deren HRV von Messreihe zu Messreihe um etwa 20 % schwankt. Gestört heißt zu gleichen Teilen: 10, 25 oder 50 % verschobene Schläge, jeder vierte falsch, vier Extrasystolen. Einen Teil davon verwirft schon Schritt 5. Je Zelle: Abweichung vom wahren Mittel über alle Schlafphasen, die 9 von 10 Nächten einhalten, und Anteil der Nächte, die mehr als 50 % zu hoch liegen:

| Aufnahmen je Nacht | davon gestört | Median (vorher) | Mittel aller | jetzt |
|---|---|---|---|---|
| 3 | keine | 23 %, 0 % | 20 %, 0 % | 19 %, 0 % |
| 3 | 10 % | 24 %, 0,7 % | 24 %, 3,4 % | 22 %, 0,9 % |
| 3 | 30 % | 29 %, 4,5 % | 47 %, 9,4 % | 28 %, 4,7 % |
| 5 | keine | 18 %, 0 % | 16 %, 0 % | 16 %, 0 % |
| 5 | 10 % | 18 %, 0,1 % | 19 %, 2,2 % | 17 %, 0,1 % |
| 5 | 30 % | 23 %, 1,4 % | 49 %, 9,7 % | 21 %, 1,7 % |
| 90 | 30 % | 7 %, 0 % | 18 %, 0 % | 5 %, 0 % |

Bei 35 ms ist das Muster gleich. Bei 90 ms hilft der Ausschluss weniger und ist bei vielen Störungen etwas schlechter als der Median: Bei 5 Aufnahmen, 30 % davon gestört, sind es 25 % und 2,0 % (Median 23 % und 1,1 %, Mittel aller 31 % und 2,1 %). Sechs erfundene Nächte, Werte der guten Messreihen in ms:

| Messreihen | vorher | jetzt | gezählt |
|---|---|---|---|
| 52 | 52 | 52 | 1 |
| 44, 58 | 51 | 51 | 2 |
| 41, 48, 64 | 48 | 51 | 3 |
| 46, 50, 131 | 50 | 48 | 2 |
| 19, 47, 118 | 47 | 47 | 1 |
| 38, 45, 52, 60, 85 | 52 | 56 | 5 |

#### An echten Schlagfolgen geprüft

Drei Datensätze mit gekennzeichneten Herzschlägen, alle von [PhysioNet](https://physionet.org) unter der [ODC-By 1.0](https://physionet.org/content/nsrdb/view-license/1.0.0/): [MIT-BIH Normal Sinus Rhythm](https://physionet.org/content/nsrdb/1.0.0/) (18 Personen), [Normal Sinus Rhythm RR Interval](https://physionet.org/content/nsr2db/1.0.0/) (54) und [Fantasia](https://physionet.org/content/fantasia/1.0.0/) (40, 2 Stunden wach im Liegen, Iyengar 1996, [doi:10.1152/ajpregu.1996.271.4.R1078](https://doi.org/10.1152/ajpregu.1996.271.4.R1078)) (Goldberger 2000, [doi:10.1161/01.CIR.101.23.e215](https://doi.org/10.1161/01.CIR.101.23.e215)). Fenster von 62 Sekunden aus den ruhigsten 6 Stunden, bei Fantasia aus der ganzen Aufnahme. **Das ist EKG und keine Uhr, und die Störungen darin sind nachträglich eingebaut.** Wie genau die Uhr selbst ist, sagt die Prüfung nicht. Als echt gilt, was als normaler Schlag gekennzeichnet ist, einzelne falsche Kennzeichen sind möglich. Die Rohdaten liegen nicht im Repo. Gerechnet hat ein Nachbau in Python. Er stimmt mit `HeartbeatSeries.measure` in 18 534 Fenstern der 72 Personen überein, mit eingebauten Störungen und Lücken.

Anteil der sauberen Fenster, die mehr als 10 % zu niedrig herauskommen, weil die Regel aus Schritt 3 auch echte Schwankungen aussortiert:

| Wahre RMSSD | 72 Personen | Fantasia |
|---|---|---|
| unter 50 ms | 18 % | 19 % |
| 50 bis 80 ms | 48 % | 45 % |
| 80 bis 120 ms | 55 % | 46 % |
| über 120 ms | 52 % | 54 % |

**Eine mildere Regel wurde geprüft und nicht übernommen.** Die Grenzen standen vorher fest: mindestens ein Drittel weniger zu niedrige Fenster ab 50 ms, dabei höchstens 1 Prozentpunkt mehr stark überhöhte (über dem 1,5-Fachen) und ab 80 ms höchstens 2 Punkte mehr über dem 1,25-Fachen. Die beste Fassung sucht zuerst nach Schlägen, die an falscher Stelle sitzen, und sortiert nur dann streng aus, wenn sie welche findet. Der erste Versuch verfehlte zwei der Grenzen. Der zweite hielt an den 72 Personen alle ein und wurde dann einmal an Fantasia geprüft, das vorher niemand angesehen hatte: Zu niedrig waren nur noch 4, 13, 23 und 26 %, stark überhöhte wurden im Mittel 1,2 Punkte weniger. Sind aber 10 % der Schläge verschoben, lagen ab 80 ms 23 statt 19 % und ab 120 ms 18 statt 12 % über dem 1,25-Fachen. Bei 3 % verschobenen waren es ab 80 ms 4,7 statt 2,5 %. Bei wenigen falschen Schlägen würden hohe Werte also öfter überschätzt, bei vielen (25 % und mehr) dagegen seltener. Die Grenze galt vorher festgelegt für jede Störung einzeln und ist damit verfehlt, deshalb bleibt die strenge Regel. Die Grundlage ist klein: ab 120 ms 131 Fenster von 10 Personen, mehr als die Hälfte von einer, ab 80 ms 487 Fenster von 14.

**Die beiden Regeln gegen sprunghafte Messreihen bewähren sich.** An 700 Fenstern der Abstimmhälfte: Ohne die erste steigen stark überhöhte Fenster bei 25 % verschobenen Schlägen von 6 auf 34 %, ohne die zweite bei 50 % von 18 auf 59 %.

**Eine oder zwei Messreihen sagen wenig über die Nacht.** Nachgestellt mit den ruhigsten 9 Stunden der 72 Personen: Schlaf von 5 bis 9 Stunden, alle vier Stunden eine Messreihe, verglichen mit dem Mittel aller Fenster dieser Nacht. „Weit daneben“ heißt über dem 1,5-Fachen oder unter zwei Dritteln:

| Nächte | Anteil | weit daneben ohne Störung | mit 30 % gestörten Messreihen |
|---|---|---|---|
| eine Messreihe | 34 bis 47 % | 23 bis 25 % | 25 bis 28 % |
| zwei | 52 bis 64 % | 14 bis 15 % | 15 bis 18 % |

Der Grund ist meist keine Störung: Zwei saubere Fenster derselben Nacht liegen in 14 % der Fälle mehr als das Doppelte auseinander. Der Wert ist häufiger zu niedrig als zu hoch, vor allem weil die Regel aus Schritt 3 echte Schwankung aussortiert. Mit den wahren Werten derselben Fenster lägen ohne Störung 14 statt 17 bis 19 % weit daneben. Zum kleineren Teil liegt es daran, dass kurze Zeiten mit sehr hoher HRV selten getroffen werden.

**Deshalb bleibt es beim einfachen Mittel.** An der einen Hälfte der Personen verglichen und an der anderen bestätigt: den eigenen üblichen Wert entscheiden lassen, die Messreihe mit weniger Aussortiertem nehmen, nach Güte gewichten, auf der ln-Skala mitteln und die kleinere nehmen. Keine Fassung senkt den Anteil weit daneben um die vorher verlangten 15 %, die meisten erhöhen ihn. Der übliche Wert als Schiedsrichter verdeckt außerdem echte Veränderungen: Hat sich die HRV verdoppelt, liegen 24 statt 19 % der Nächte weit daneben. Auch der Faktor 2 ab drei guten Messreihen macht hier keinen messbaren Unterschied, weil es drei fast nie gibt.

**„Weniger sicher“** steht an einer Nacht (`NightDoubt`), wenn zwei Messreihen mehr als das 2,5-Fache auseinanderliegen (rund 4 bis 5 % der Nächte, davon 21 bis 45 % weit daneben) oder wenn es nur eine gibt und sie außerhalb des [üblichen Bereichs](#vitalwerte) liegt (rund 14 %, davon 25 bis 40 % weit daneben). Im Durchschnitt aller Nächte sind es 17 bis 22 %. Ab dem Doppelten sagte der Abstand in einer Hälfte ohne Störung nichts aus (17 gegen 19 %), auch ab dem 2,5-Fachen ist der Unterschied dort klein (21 gegen 19 %). Das vorher gesetzte Ziel, mindestens so oft weit daneben wie eine einzelne Messreihe, ist in dieser Hälfte ohne Störung verfehlt (21 gegen 25 %). Die Grenze ist deshalb eine eigene Festlegung. Der Hinweis heißt nicht, dass der Wert falsch ist, und ändert keine Rechnung. Die Zahl der Messungen allein ist kein Grund, sonst stünde er fast jede zweite Nacht da.

**Schnitt der letzten 7 Nächte** (`WeekAverage`): das Mittel der Nächte mit Wert aus sieben Kalendertagen, jede zählt gleich. Er steht neben dem Wert der Nacht und als ruhige Linie im Verlauf. In keine Rechnung geht er ein, auch nicht in die Erholung. Mit demselben Vorgehen und 20 % Schwankung von Nacht zu Nacht (angenommen, ohne Störung, Median der Abweichung und Anteil weit daneben, erste und zweite Hälfte der Personen):

| | Abweichung | weit daneben |
|---|---|---|
| eine Nacht | 16 und 20 % | 17 und 20 % |
| 3 Nächte | 14 und 16 % | 12 und 12 % |
| 4 Nächte | 12 und 14 % | 10 und 9 % |
| 7 Nächte | 10 und 11 % | 6 und 5 % |

Ab 4 Nächten erscheint er: Das ist mehr als die halbe Woche, und er liegt etwa halb so oft weit daneben wie eine Nacht. Das vorher gesetzte Ziel, halbe Abweichung und höchstens 5 % weit daneben, verfehlen auch 7 Nächte knapp. Die 4 ist deshalb eine eigene Festlegung. Alle Messungen statt der Nächte zu mitteln ist fast gleich genau (Unterschied höchstens etwa 3 %), es bleibt bei der einfacheren Fassung. Der Median ist schlechter. Die sieben Nächte stammen je Person aus einer einzigen Aufnahme, echte Wochen können stärker schwanken.

**Warum eine Messreihe reicht, aber schwächer zählt:** Die Uhr misst in manchen Nächten nur ein- bis dreimal, mit zwei als Bedingung fehlte jede Nacht mit einer. Innerhalb einer Nacht schwankt die HRV aber stärker (ln-RMSSD 0,17 bis 0,23) als von Nacht zu Nacht (0,10 bis 0,12, [Herzig 2017](https://pubmed.ncbi.nlm.nih.gov/29367845/) [Q]). Ein Wert aus wenigen Messreihen ist deshalb zum großen Teil Zufall, und die Erholung [dämpft seine Abweichung](#erholung).

**Grenzen:** Die Zahlen in dieser Liste stammen aus nachgestellten Schlagfolgen. Wie die Uhr wirklich stört, ist nicht bekannt.

- **Viele verschobene Schläge sehen aus wie eine hohe HRV,** weil sie den Maßstab selbst anheben. Dagegen helfen die beiden Regeln gegen sprunghafte Messreihen, aber nicht immer. Ist wörtlich jeder vierte falsch, ergeben sich im Mittel über Pulse von 43 bis 71 aus rund 36 % der Messreihen bei wahren 50 ms und 46 % bei 90 ms Werte über dem 1,5-Fachen, bei der Hälfte falscher 12 und 19 %, bei fast allen 6 und 9 %. Hat die Nacht nur diese eine Messreihe, ist es auch ihr Wert. „Weniger sicher“ steht dabei, wenn er außerhalb des üblichen Bereichs liegt.
- **Sehr hohe HRV kann wegfallen.** Von sauberen Messreihen zählen bis 130 ms RMSSD je nach Puls und Atmung 93 bis 100 %. Ab etwa 180 ms verwirft die Regel bei bestimmten Verhältnissen von Puls und Atmung viele oder alle, vor allem bei rund 60 Schlägen und 20 gleichmäßigen Atemzügen pro Minute, sonst kaum welche.
- **Viele Extrasystolen kosten die Messreihe.** Sie werden aussortiert, bei ruhiger HRV ändert sich der Wert kaum, bei schnellem Puls und hoher HRV wird er etwas zu hoch. Bei drei je Messreihe zählen fast alle, bei vier ab etwa 52 Schlägen pro Minute, bei langsamerem Puls meist nicht: Dann fehlen mehr als 15 % der Abstände.
- **Schwankt die HRV von Phase zu Phase stark, fällt auch Echtes weg.** Bei rund 35 % Schwankung verliert die Nacht mit 3 bis 5 Messreihen in 16 bis 26 % der Fälle eine echte. Die Abweichung, die 9 von 10 Nächten einhalten, liegt dann bei 30 bis 40 %, beim Mittel aller bei 27 bis 34 % und beim Median bei 30 bis 38 %. Wie stark echte Nächte schwanken, ist nicht bekannt.
- **Sind so viele Messreihen gestört wie gut, können die guten wegfallen.** Aus 48, 52, 160 und 180 ms wird 170 ms.
- **Bei einer oder zwei Messreihen gibt es keinen Schutz vor Ausreißern,** weil unklar ist, welche die falsche ist. Das kann bei einer Uhr jede normale Nacht sein. Es gibt nur den Hinweis „weniger sicher“ und den Schnitt der 7 Nächte.
- **Ob andere Apps Ausreißer weglassen, ist nicht bekannt.** Auch wo sie die Messungen einer Nacht mitteln, kann ihr Wert in solchen Nächten anders sein.
- **Leicht verschobene Schläge bleiben unerkannt.** Sitzen 15 % der Schläge um 30 bis 60 ms falsch, wird aus wahren 25 ms rund das 1,6-Fache.

Welche Messreihen einer Nacht zählten, steht in der App bei der HRV unter „So wurde gemessen“. Dort stehen zum Vergleich auch die SDNN derselben Schläge (Standardabweichung der gültigen Abstände) und die Werte aus Apple Health, jeweils mit Median und Mittel für die ganze Nacht und den Tiefschlaf. Sie gehen in keine Rechnung ein.

**Auf allen Uhren gilt derselbe Weg.** Auch wenn Apple Health einen eigenen RMSSD führt (ab iOS 27, Apple Watch Series 12 und Ultra 4), rechnet die App mit ihrem aus den Einzelherzschlägen, Apples Wert ist nur Vergleich. Ob die Schlagfolgen dieser Uhren reichen, ist noch nicht am Gerät geprüft ([Issue #83](https://github.com/voidorga/lichtstand-app/issues/83)).

**Puls im Schlaf** ist das Mittel aus 5-Minuten-Werten, deren Mitte im Schlaf liegt, für jede Nacht in derselben Schrittweite. Er braucht Messungen für mindestens ein Drittel der Schlafzeit (eigene Festlegung).

**Eine Größe für alle Tage.** Apple Health zeigt für HRV ein anderes Maß (SDNN) und berechnet den Ruhepuls anders. Die Zahlen sind deshalb verschieden und kommen nie in denselben Vergleich, Verlauf oder Bereich. Welche gelten, entscheidet `NightBasis` einmal für alle Tage, HRV und Puls getrennt:

| Anzeige | Normalfall | Ersatz |
|---|---|---|
| HRV | RMSSD im Schlaf | SDNN, Median der Messungen von Apple Health im Schlaf |
| Ruhepuls | Durchschnittspuls im Schlaf | Ruhepuls aus Apple Health |

Der erste Tag mit Werten entscheidet zuerst. Am 30. Tag wird einmal neu entschieden: Normalfall ab 60 %, sonst Ersatz. Danach geht die App die Tage der Reihe nach durch: Zum Normalfall wechselt sie, wenn er in 30 Tagen an mindestens 60 % der Tage mit Werten vorliegt, zurück erst unter 40 %. Tage ohne beides zählen nicht mit, betrachtet werden höchstens 730 Tage. Wer die Uhr nur ab und zu oder jede zweite Nacht trägt, sieht deshalb dauerhaft die Werte aus Apple Health, und eine Woche ohne Uhr ändert nichts. Fehlt der Zugriff auf Einzelherzschläge, bleibt es bei SDNN. Eine Nacht mit SDNN, aber ohne gute Messreihe, zählt dabei gegen RMSSD: Haben in 30 Tagen weniger als 40 % der Nächte einen RMSSD, gilt für alle Tage SDNN. An einem Tag ohne die geltende Größe steht kein Wert, die andere springt nicht ein. Wechselt die Wahl, rechnen alle Tage neu, auch frühere Erholungswerte. Die Grenzen sind eigene Festlegungen.

### Schlafbedarf

`Bedarf = Schlafziel + Belastung + Anteil am Defizit`, auf 5 Minuten gerundet.

- **Schlafziel:** selbst gewählt (4 bis 12 Std., in der App 5 bis 11). Ohne Wahl gilt die Mitte der [Empfehlung](https://pubmed.ncbi.nlm.nih.gov/29073412/) [Q]: unter 18 Jahren 9 Std., 18 bis 64 Jahre 8 Std., ab 65 Jahren 7,5 Std. Es ändert sich nie von selbst.
- **Vorschlag für das Ziel:** aus den letzten 90 Tagen, ab 14 Nächten. Median der Schlafdauer samt Nickerchen an Tagen, deren Erholung mindestens so hoch war wie der eigene Median. Ohne 14 Erholungswerte zählt das 75. Perzentil aller Nächte. Er liegt nie unter der Empfehlung, sonst würde dauernd kurzer Schlaf zum Ziel, und nie über dem Bereich für das Alter.
- **Belastung am Vortag:** Score 40→0 · 60→8 · 80→18 · 100→30 Min. Der Aufschlag ist [schwach belegt](https://pubmed.ncbi.nlm.nih.gov/23075031/).
- **Anteil am Defizit:** ein Viertel, höchstens 90 Min. Wer dauernd 60 Min. zu wenig schläft, bekommt so 60 Min. mehr Bedarf.

**Schlafdefizit:** Summe aus Schlafziel minus Schlaf (Nacht und Nickerchen) über 7 Tage. Der Vortag zählt ganz, jeder Tag davor ein Siebtel weniger. Je Tag gehen höchstens 5 Std. Fehlschlaf und 1 Std. Überschuss ein. Nicht gemessene Nächte zählen nicht. Ein Nickerchen senkt nur dieses Defizit und damit den Bedarf der nächsten Nacht, den Score der Nacht ändert es nicht. Das **Schlafkonto** auf der Schlafseite ist dieselbe Summe mit umgekehrtem Vorzeichen: unter 0 Defizit, darüber Plus.

### Empfohlene Bettzeit

Übliche Aufstehzeit (Mittel der letzten 28 Tage, Werktage und Wochenende getrennt, sonst 7 Uhr) minus Bedarf und Wachzeit im Bett. Ohne gemessene Effizienz gilt 90 %. Die Effizienz verschiebt nur die Bettzeit, der angezeigte Bedarf ist reine Schlafzeit. Ist für den Morgen ein Wecker gestellt, zählt seine Zeit statt der üblichen, wenn beide höchstens 4 Stunden auseinanderliegen.

**Grenzen:** Wer Schichten arbeitet oder sehr unregelmäßig schläft, bekommt eine ungenaue Aufstehzeit und keine Punkte für Regelmäßigkeit, ihr Gewicht verteilt sich. Ohne Schlafphasen zählen nur die übrigen Teile.

## Wecker

Die Uhr misst im Weckfenster 50-mal je Sekunde die Beschleunigung senkrecht zum Display, lässt nur 3 bis 11 Hz durch und fasst sie zu einer Aktivität je 15 Sekunden zusammen, nach [te Lindert 2013](https://academic.oup.com/sleep/article/36/5/781/2559074), aber mit einem einfacheren Filter, der live läuft. Je Abschnitt zählt seine Aktivität vierfach, dazu je 20 % der vier und je 4 % der vier nächsten Nachbarn auf beiden Seiten ([Formel](https://arxiv.org/pdf/1908.06013)) [Q]. Über der [Schwelle 40](https://ghammad.github.io/pyActigraphy/_autosummary/pyActigraphy.io.BaseRaw.Oakley.html) [Q] gilt der Abschnitt als wach und die Uhr weckt, spätestens eine Minute vor der eingestellten Zeit.

**Grenzen:** Bewegung ist ein Hinweis auf leichteren Schlaf, keine gemessene Schlafphase. Das Verfahren unterscheidet Schlaf und Wachsein, als Wecker ist es nicht geprüft. Eine kräftige Bewegung reicht.

## Erholung

**Eingaben:** Werte der letzten Nacht im Vergleich zum persönlichen üblichen Bereich. Der Score erscheint ab 2 Nächten Vergleich mit HRV und Puls.

**Ohne HRV oder ohne Puls gibt es keinen Score,** die App nennt dann, was fehlt (`RecoveryGap`). So macht es auch Bevel. Die übrigen Teile allein sagen zu wenig.

| Teil | Gewicht | Bewertung |
|---|---|---|
| [HRV im Schlaf](#hrv-und-puls-im-schlaf) (ln) | 30 % | höher ist besser |
| Ruhepuls: der [Puls im Schlaf](#hrv-und-puls-im-schlaf), sonst der aus Apple Health | 30 % | niedriger ist besser |
| Schlafscore ohne Pulsabsenkung | 25 % | direkt |
| Atemfrequenz | 7 % | z nach oben 0→95 · 0,5→90 · 1→75 · 2→40 · 3→10 |
| Handgelenktemperatur, ab 5 Nächten | 5 % | z 0→95 · 1→80 · 2→45 · 3→10, Abweichung nach unten zählt halb |
| Sauerstoffsättigung | 3 % | 88 %→5 · 93 %→45 · 95 %→80 · 97 %→100 |

Kurve für HRV und Puls: z −2,5→2 · −1,5→20 · −0,75→45 · 0→67 · 0,75→84 · 1,5→95 · 2,25→100. Gut ab 70, okay ab 45.

**Fehlen Atmung, Temperatur oder Sauerstoff,** zählen sie mit 95 Punkten, dem Wert einer normalen Nacht. Die Gewichte bleiben gleich, sonst hinge der Score davon ab, was die Uhr messen kann.

**Dämpfung der HRV:** `z × n ÷ (n + 2)`, n ist die Zahl der gültigen Messreihen, bei SDNN die der Messungen im Schlaf. Eine Messung zählt also zu einem Drittel, vier zu zwei Dritteln. Ist die Zahl unbekannt, zählt die Abweichung voll. Nachgestellt mit den Streuungen aus Herzig 2017 (dazu 0,15 und 0,20 zwischen den Nächten) sinkt der mittlere Fehler gegen die wahre Abweichung bei einer Messung von 17 bis 34 auf 17 bis 23 Punkte. Und eine in Wahrheit normale Nacht (Abweichung unter einer halben Streuung) fällt bei einer Messung nicht mehr in 15 bis 33 %, sondern in 0 bis 10 % der Fälle unter 45 Punkte. Ab acht Messungen ändert sich der Fehler kaum. Mit `n + 1` ist der Fehler ähnlich, falsche schlechte Nächte sind dort aber deutlich häufiger (2 bis 19 %).

**Üblicher Bereich:** Mittel und Streuung der 60 Tage davor. Werte, die weiter als 2,5 Streuungen vom Median liegen, werden an diese Grenze gezogen (die Streuung dafür kommt aus dem mittleren Abstand zum Median). Nachgestellt mit 60 Nächten, drei davon stark gestört, steigt die Streuung dann um 12 statt 37 %, ohne Störung bleibt sie gleich genau. Der reine Median mit mittlerem Abstand wäre ohne Störung merklich ungenauer. Dieselbe Rechnung gilt für die [Vitalwerte](#vitalwerte).

**Schlafpuls nur einmal:** Die Pulsabsenkung aus dem Schlafscore bleibt in der Erholung weg, ihr Gewicht verteilt sich auf die übrigen Schlafteile, jeder zählt dort also etwas mehr als im Schlafscore. Angezeigt wird der Schlafscore der Schlafseite.

**Farbe der Teile:** HRV, Puls, Atemfrequenz, Temperatur und Sauerstoff übernehmen die Einordnung der [Vitalwerte](#vitalwerte): auffällig erst außerhalb von Mittel ± 1,5 Streuungen, ab 5 Nächten. Ein Wert kann also den Score drücken und trotzdem im üblichen Bereich liegen. Liegt die HRV dort merklich unter deinem Mittel (5 %, mindestens 1 ms) oder der Ruhepuls mindestens 1 S/min darüber, steht auf der Seite des Werts „im Bereich, aber unter deinem Mittel“ (`VitalReport.leaning`). Der Schlaf wird wie auf seiner eigenen Seite eingeordnet (sehr gut über 85, normal ab 70).

**Begründung:** Belegt ist nur, dass HRV und Puls die wichtigsten Teile sind. Die Gewichte sind eigene Festlegung: Beide zählen gleich viel, weil die Uhr den Puls deutlich genauer misst als die HRV. Welche Gewichte und Kurven Bevel nutzt, ist nicht veröffentlicht, die App rechnet also nicht genau wie Bevel.

**Normalpunkt:** Mit z = 0 ergibt sich bei einem Schlafscore von 70 bis 85 eine Erholung von 72 bis 76. Mit den früheren 58 Punkten lagen solche Nächte bei 67 bis 70, also auf der Grenze zu „gut“, und kleine Schwankungen wechselten ständig die Stufe. Eine normale Nacht gilt jetzt als gut erholt. Schwächere Nächte bleiben erkennbar, weil die Kurve nach unten steiler ist als nach oben. Atmung, Temperatur und Sauerstoff ändern sich selten und dienen vor allem als Warnzeichen.

**Vorwerte der Streuung:** ln-HRV 0,18 · Puls 3 S/min · Atmung 0,6/min · Temperatur 0,25 °C. Die Datenlage gilt nach 30 Nächten als vollständig.

Der Vorwert der HRV ist eine Streuung auf der ln-Skala, also ein Anteil (rund 18 %) und keine feste Zahl in ms. Deshalb gilt er für RMSSD und SDNN, und ab den ersten eigenen Nächten zählt zunehmend die eigene Streuung (eigene Festlegung). Werte unter 4 und über 300 ms gelten für beide als Messfehler (eigene Festlegung, sie sortiert nur Unmögliches aus).

**Mindestunterschied der HRV:** 5 % des eigenen Vergleichswerts, mindestens 1 ms (eigene Festlegung). Bei 60 ms sind das 3 ms, bei 25 ms 1,25 ms. Feste Zahlen in ms passten nicht, weil RMSSD und SDNN verschieden hoch liegen und Menschen sich stark unterscheiden. Er gilt für Einblicke aus dem Journal, den Vergleich der Zyklushälften und den Satz, ob sich ein Zeitraum gegenüber dem davor verändert hat.

**Grenzen:** Alkohol, Krankheit, Zyklus und ein anderer Sitz der Uhr verändern die Werte ebenfalls. Der Score erkennt die Abweichung, nicht den Grund. Mit eingeschaltetem Zykluskalender erklärt die App solche Tage, rechnet sie aber nicht heraus.

## Belastung

**Eingaben:** Puls, Trainings, Kraftsätze, Schritte, aktive Energie.

**Maximalpuls:** eigener Wert, sonst der höhere Wert aus `208 − 0,7 × Alter` ([Tanaka 2001](https://pubmed.ncbi.nlm.nih.gov/11153730/) [Q]) und dem höchsten Puls, der in einem Training mindestens 60 Sekunden am Stück gehalten wurde (mindestens 3 Messungen, Lücken bis 60 Sekunden, bis 225). Ein kurzer Messfehler ändert so nichts. Ohne Alter wird mit 30 Jahren gerechnet.

Apple Health liefert der App den Pulsverlauf nur für 60 Tage. Deshalb merkt sie sich den Höchstwert je Training mit Datum (`PulsePeak`), sonst sänke der Maximalpuls, sobald das härteste Training älter wird. Von älteren Trainings liest sie die acht mit dem höchsten Puls ganz. Unter „Profil“ steht der Wert mit Datum und lässt sich verwerfen, dann gilt der nächste. Wird ein Training in Apple Health gelöscht, bleibt sein Höchstwert, bis er dort verworfen ist. Die Regeln sind eigene Festlegungen.

**Pulsreserve:** `(Puls − Ruhepuls) ÷ (Maximalpuls − Ruhepuls)`. Der Ruhepuls ist hier der aus Apple Health, an Tagen ohne ihn der Puls im Schlaf, im Mittel der letzten 60 Tage, ohne Messung 60 S/min. Der Anteil am Maximalpuls allein überschätzt Ältere: Mit 70 Jahren beginnt Zone 1 bei rund 80 S/min, das kann schon im Sitzen erreicht sein.

**Rohpunkte:**

1. **Ausdauer:** Minuten je Pulszone × Zonennummer 1 bis 5, Grenzen 50/60/70/80/90 % des Maximalpulses. Das Verfahren geht auf Edwards zurück ([Überblick über Verfahren zur Trainingslast](https://arxiv.org/abs/2508.11613)) [Q]. Messlücken werden ab 50 % Abdeckung hochgerechnet. Minuten unter 30 % der Pulsreserve bringen keine Punkte, auch wenn sie in einer Zone liegen.
   Trainings, die mehr als 60 Tage zurückliegen, haben bis auf die acht mit dem höchsten Puls nur den Durchschnittspuls aus Apple Health. Ihre Zonen werden geschätzt, als wäre der Puls mit 10 S/min Streuung um den Durchschnitt normalverteilt, mit dem höchsten gemerkten Maximalpuls aller Trainings. So zählt dasselbe Training vor und nach dieser Grenze etwa gleich viel. Die geschätzten Minuten erscheinen nicht als Zonenzeit.
2. **Training ohne Puls:** Minuten × Anstrengung (0 bis 10) × 0,5. Die Idee, Dauer mal Anstrengung, stammt von [Foster 2001](https://pubmed.ncbi.nlm.nih.gov/11708692/), der Faktor 0,5 bringt sie auf die Skala der Pulszonen.
3. **Kraft:** je Satz 5,5 Punkte × Satzart (bis zum Versagen 1,2, Dropsatz 0,8) × Wiederholungen (1→0,6 · 5→0,9 · 8→1 · 15→1,15) × Last zum eigenen Bestwert (50 %→0,6 · 85 %→1 · 100 %→1,15) × Muskelgröße (0,7 bis 1,2) × Anstrengung ÷ 7 (0,4 bis 1,4, ohne Angabe 1). Halteübungen zählen nach Sekunden (10→0,4 · 30→0,8 · 60→1,1). Aufwärmen und Abkühlen zählen nicht. Ohne eingetragene Sätze: Minuten × Anstrengung × 0,3.
4. **Alltag:** der höhere Wert aus Puls außerhalb der Trainings und Schritten (5 Punkte je 1000), notfalls aktive Energie (0,08 je kcal). Je Minute Puls ab 30 / 40 / 55 / 70 / 85 % der Pulsreserve gibt es 0,5 / 2 / 3 / 4 / 5 Punkte, darunter keine. Ein Training über Mitternacht zählt samt Nachlauf nur am Tag, an dem es begann.

**Score:** `100 × ln(1 + Rohpunkte ÷ 60) ÷ ln(1 + 500 ÷ 60)`, höchstens 100. Die ersten Punkte zählen mehr als die letzten, 500 Rohpunkte sind ein extremer Tag.

**Zielbereich:** Mittel der letzten 14 Tage (unter 3 Tagen: 45) + (Erholung − 64) × 0,4, höchstens ±16. Der Bereich reicht 10 Punkte nach oben und unten, die Mitte bleibt zwischen 15 und 85.

**Nur eine Obergrenze** gibt es bei Erholung unter 45 oder ab zwei auffälligen Vitalwerten (ohne Schlafdauer). Der Bereich beginnt dann bei 0 und endet bei Mittel + (Erholung − 64) × 0,4, mindestens 6 und höchstens 16 Punkte unter dem Mittel, aber nie unter 25 (rund 9000 Schritte), damit ein normaler Alltag hineinpasst. Die App fordert an solchen Tagen nicht zum Training auf.

**Grenzen:** Ein Training ohne Puls und ohne Anstrengung zählt nicht; die App bittet dann um die Anstrengung. Der Zielbereich ist eine Orientierung, kein Trainingsplan.

## Stress

**Eingaben:** Puls und HRV, je 15 Minuten. Die Kennzahlen (aktuell, Schnitt, Höchster, Tiefster, Zeit je Stufe, Trend) und die Energie nehmen nur ruhige Zeit im Wachzustand, das Diagramm zeigt den ganzen Tag. HRV sind hier immer die einzelnen SDNN-Messungen aus Apple Health, verglichen nur mit sich selbst.

1. Der Puls wird mit deinem ruhigen Wachpuls der letzten 60 Tage verglichen (Streuung mindestens 4 S/min).
2. Liegt eine HRV-Messung höchstens 60 Minuten entfernt, zählt sie mit 30 %. Verglichen wird sie (ln) mit allen einzelnen ruhigen Messungen der 60 Tage davor, ab 2 Tagen. Einzelne Messungen schwanken stärker als Tagesmittel; der Vorwert der Streuung ist 0,3.
3. `Stress = 100 ÷ (1 + e^(−1,1 × (z − 0,7)))`. Ein normaler ruhiger Moment ergibt rund 32.

**Kennzahlen:** Ausgelassen werden Schlaf, Trainings und 30 Minuten danach (auch ein Training vom Vorabend, das über Mitternacht reicht), Viertelstunden ab 600 Schritten und Puls ab 40 % der Pulsreserve. Knapp darunter wird der Wert gedämpft, weil Bewegung den Puls ebenfalls hebt. Ruhig unter 40, mittel bis 70, darüber hoch. Die Stressseite teilt feiner auf: sehr niedrig unter 20, niedrig bis 40, mittel bis 55, erhöht bis 70, darüber hoch (Typ `StressZone`). Null ist ein echter Wert. „Aktuell“ gibt es nur, wenn die Messung höchstens 90 Minuten alt ist.

**Diagramm** (Typ `StressCourse`): Die Kurve läuft auch durch die ausgelassenen Zeiten.
- Ruhige Viertelstunden stehen dort mit genau demselben Wert wie in den Kennzahlen.
- Schlaf rechnet mit derselben Formel gegen den ruhigen Wachpuls und liegt deshalb tief, HRV zählt mit.
- In jeder Viertelstunde, in die ein Training oder die 30 Minuten danach hineinreichen (auch vom Vorabend), und ab 600 Schritten je Viertelstunde gilt die Formel ohne HRV, der Puls über dem Ruhewert mit Faktor 0,7. Mehr, als der Anteil der Pulsreserve erklärt, zeigt sie nicht: höchstens 20 bei 0 %, 40 bei 20 %, 60 bei 40 %, 78 bei 60 %, 94 bei 85 % und 100 bei 100 %.
- Puls ab 40 % der Pulsreserve ohne bekannte Bewegung rechnet mit Faktor 0,7 und ohne diese Grenze.
- Ohne Pulsmessung gibt es keinen Wert. Das Diagramm verbindet die Enden gestrichelt, beim Streichen steht „Nicht gemessen“. Eine einzelne fehlende Viertelstunde trennt nicht.
- Dahinter liegen Schlaf, Nickerchen, Trainings und viel Bewegung als farbige Bereiche.

**Ab wann:** nach 2 Nächten mit mindestens 3 Stunden Schlaf und Puls sowie 2 Vergleichstagen.

**Grenzen:** Gemessen wird körperliche Anspannung. Kaffee, Hitze, Freude oder ein Infekt sehen gleich aus. Alle Zahlen sind eigene Festlegungen.

## Energie

Ein Speicher von 0 bis 100, gerechnet in 15-Minuten-Schritten. Alle Raten sind eigene Festlegungen, so gewählt, dass eine gute Nacht fast füllt und ein normaler Tag bis zum Abend deutlich leert.

- **Laden im Schlaf:** `(100 − E) × 0,22 je Std. × Qualität`. Qualität = 0,55 + 0,006 × Mittel aus Schlaf und Erholung (0,55 bis 1,15), Nickerchen 0,9.
- **Laden in Ruhe:** bei Stress unter 25 mit höchstens 0,06 je Std.
- **Verbrauch:** 1,5 Punkte je wacher Stunde + 0,07 je Stresspunkt über 25 und Stunde + 0,10 je Rohpunkt Belastung. Ist der Speicher fast leer, sinkt der Verbrauch (`1 − e^(−E ÷ 12)`).
- **Zusammensetzung:** Stand um Mitternacht + geladen − verbraucht = aktueller Stand. Gezählt wird der Kalendertag. Die Anzeige rundet Start und Stand normal, geladen und verbraucht so, dass die Rechnung aufgeht (höchstens 1,5 Punkte neben dem genauen Wert).
- **Start** bei 50. Nach Tagen ohne Daten nähert sich der Wert wieder 50.
- **Nacht nicht gemessen:** angenommen wird Schlaf von 0 bis 7 Uhr mit Qualität 0,8, der Text nennt den Wert dann geschätzt.
- **Prognose bis Tagesende:** ohne weiteres Training, ab der empfohlenen Bettzeit ladend.

**Grenzen:** ein Modell, keine Messung.

## Vitalwerte

Ruhepuls und HRV ([beide im Schlaf](#hrv-und-puls-im-schlaf)), Atemfrequenz, Sauerstoff, Temperatur und Schlafdauer gegen den üblichen Bereich aus 60 Tagen: Mittel ± 1,5 Streuungen, ab 5 Nächten. Bei unauffälligen Tagen liegen so etwa 87 % der Werte im Bereich (Normalverteilung).

Verläufe anderer Werte, etwa Schritte oder Gewicht, zeigen als üblichen Bereich dieselbe Breite aus den 60 Tagen davor. Medizinische Messwerte wie Blutdruck und Blutzucker bekommen keinen, dort zählen ärztliche Grenzen.

Eine Sauerstoffsättigung unter 92 % gilt immer als auffällig. Das ist eine eigene, vorsichtige Schwelle. Die Uhr misst Sauerstoff nur ungefähr; bei Beschwerden zählt die ärztliche Messung.

**Auffällige Werte auf einer Karte des Assistenten:** Nennt eine Karte einen dieser Werte, zeigt „Dazu nachfragen“ den Hinweis auf die 112. Das ist keine Diagnose, sondern eine eigene, vorsichtige Auswahl.

| Wert | Auffällig |
|---|---|
| Puls | unter 40 oder ab 120 pro Minute |
| Sauerstoff | unter 92 % |
| Atemfrequenz | bis 8 oder ab 25 Atemzüge pro Minute |
| Temperatur | ab 38 °C |

Die Grenzen für Atem und Sauerstoff entsprechen den Stufen mit der höchsten Punktzahl im Frühwarnsystem [NEWS2](https://www.rcp.ac.uk/improving-care/resources/national-early-warning-score-news-2/) für Kliniken [Q]. HRV, Belastung, Stress und Schlaf haben keine Grenze, dort gibt es keinen Wert, der allein für einen Notfall spricht.

## Trainingsstand

**Eingaben:** Rohpunkte aus Trainings (Ausdauer und Kraft), ohne Alltag, ältere aus dem Durchschnittspuls geschätzt (siehe Belastung). Ab 14 Tagen und 3 Trainings.

- **Ermüdung** und **Fitness:** exponentiell gleitende Mittel mit 7 und 42 Tagen Zeitkonstante, am Anfang korrigiert, damit wenige Tage nicht zu niedrig wirken.
- **Verhältnis = Ermüdung ÷ Fitness:**

| Verhältnis | Stand |
|---|---|
| über 1,5 | Zu viel auf einmal |
| 1,1 bis 1,5 | Aufbau |
| 0,8 bis 1,1 | Erhalt |
| 0,5 bis 0,8 und Fitness ab 88 % des Höchstwerts | Bestform |
| unter 0,4 oder über 10 Tage Pause | Form lässt nach |
| sonst | Entlastung |

Die Grenzen 0,8 und 1,5 orientieren sich an [Gabbett 2016](https://pubmed.ncbi.nlm.nih.gov/26758673/) [Q]. Wie gut das Verhältnis Verletzungen vorhersagt, ist umstritten; die App nutzt es zur Beschreibung. Über 1,5 weist sie vorsichtig darauf hin und stellt den Hinweis weit nach vorn, direkt hinter auffällige Vitalwerte.

**Tageshinweis im Fitnessbereich:** nennt, was heute geplant oder erledigt ist, dazu Erholung und Zielbereich. Er rät zum Kürzertreten, wenn die Belastung schon über dem Bereich liegt, nur eine Obergrenze gilt, die Erholung niedrig ist oder das Verhältnis über 1,5 liegt.

**Fokus:** Anteil der Ausdauerminuten in Zone 0 bis 2 (locker), 3 bis 4 (zügig bis hart) und 5 (maximal).

## Auswertungen im Bereich Fitness

Alles hier entsteht aus denselben Rohpunkten, Mitteln und Frischewerten wie Belastung, Trainingsstand und Kraft. Eine zweite Rechnung gibt es nicht, neu ist nur die Aufteilung. Was nicht aus Trainingsstand oder Kraft kommt, ist eine eigene Festlegung.

**Belastung je Art (Muskeln, Cardio):** die Rohpunkte je Training, getrennt nach Kraft und Ausdauer.

- **Wert:** gleitendes Mittel mit 7 Tagen Zeitkonstante, also die Ermüdung des Trainingsstands, nur je Art.
- **Optimaler Bereich:** das 0,8- bis 1,5-Fache des eigenen Mittels mit 42 Tagen Zeitkonstante. Das sind dieselben Grenzen wie beim Trainingsstand, dort steht auch die Quelle und was an ihr umstritten ist. Darunter heißt es „zu wenig“, darüber „zu viel“.
- **Ohne Bereich** und ohne Urteil, solange es weniger als 14 Tage oder in 42 Tagen weniger als 3 Tage mit einem Training dieser Art gibt oder das eigene Mittel unter 3 Punkten liegt. Dort würde schon ein kurzes Training aus „zu wenig“ ein „zu viel“ machen.
- **Beitrag eines Trainings:** sein Anteil am heutigen Wert. Alle Beiträge ergeben zusammen den gerundeten Wert (`WholeShares`), wer auf 0 rundet, steht nicht in der Liste.
- **Satz darunter:** rät bei niedriger Erholung oder mehreren auffälligen Vitalwerten nie zu mehr Training und nennt die Erholung dann nicht gut.

**Muskelerholung:** fasst die Muskeln des Katalogs zu Gruppen zusammen. Eine Gruppe ist so erholt wie ihr am wenigsten erholter Muskel (Frische aus „Kraft“). Ab 70 % gilt sie als bereit. Wann das so weit ist, folgt aus demselben Abklingen. Unterarme stehen nur dabei, wenn sie eigene Sätze hatten.

**Sätze je Muskel:** abgeschlossene Arbeitssätze der letzten 30 Tage. Jeder Satz zählt einmal, beim ersten Hauptmuskel der Übung. Verglichen wird mit der Gruppe, die am meisten bekommt: ab 80 % viel, ab 40 % mittel, darunter wenig. Gruppen ohne Sätze stehen nicht in der Liste, der Satz darüber nennt sie. Zu einer Übung mehr rät er nicht bei niedriger Erholung oder mehreren auffälligen Vitalwerten.

**Zeiträume:** 7 Tage, 30 Tage, 3 Monate und 12 Kalendermonate, heute eingeschlossen. Wochen beginnen am Montag. Der erste Balken zählt erst ab Beginn des Zeitraums, so ergeben alle Balken zusammen die Zahl darüber. Zur Auswahl stehen nur Zeiträume, die das letzte gelungene Lesen ganz abdeckt (`RecordCache.readDays`): 3 Monate ab 92, das Jahr ab 365 Tagen, unabhängig vom Datum. Das Jahr hat höchstens 365 Tage, am Monatsletzten nach einem 29. Februar beginnt sein erster Balken deshalb einen Tag später. 7 und 30 Tage gibt es immer. Hat ein Training den gezeigten Wert nicht, etwa Eigengewicht oder nur eine Aufzeichnung der Uhr, heißt es „Keine Angabe“ und ohne jeden Wert „–“, nie 0.

- **Tempo:** gesamte Zeit durch gesamte Strecke der Sportart, auf die die meiste Zeit mit gemessener Strecke entfällt. Über mehrere Sportarten wird nicht gemittelt.
- **Durchschnittspuls:** nach Dauer gewichtet.
- **Geschätztes Maximum:** 1RM aus „Kraft“ für die am häufigsten trainierte Übung, je Balken der beste Wert.
- **Entwicklung einer Übung:** letzter Wert minus erster Wert im Zeitraum, bei nur einem Training keine Angabe.

## Biologisches Alter

Wird jeden Montag aus den 28 Tagen davor berechnet. Nötig: Geburtsdatum, 18 Jahre, 20 Messtage, 4 Marker. Jede neue Rechnung liegt auf der Seite Biologie einmal verdeckt bereit (`UserProfile.seenAgeWeek`), ohne Ergebnis erscheint nichts. Die Walzen beim Aufdecken rechnet `DigitReel`, sie enden immer auf der angezeigten Zahl.

**Rechenweg:** Studien nennen für jede Gewohnheit ein relatives Sterberisiko (HR). Das Risiko verdoppelt sich etwa alle 8 Lebensjahre ([Gompertz-Gesetz](https://en.wikipedia.org/wiki/Gompertz%E2%80%93Makeham_law_of_mortality)) [Q]. Daraus folgt `Jahre = ln(HR) ÷ (ln 2 ÷ 8)`. HR 1,09 entspricht etwa einem Jahr. Jede Kurve wird durch ihren Wert am neutralen Punkt geteilt, dort ist der Einfluss null.

| Marker | HR-Kurve | Neutral | Deckel |
|---|---|---|---|
| Schlafdauer (Std.) | 4→1,45 · 5→1,29 · 6→1,13 · 7→1 · 7,5→0,97 · 8→0,96 · 8,5→0,97 · 9→1 · 9,5→1,12 · 10→1,30, angelehnt an [Cappuccio 2010](https://pubmed.ncbi.nlm.nih.gov/20469800/) | 7 | 2,5 J. |
| Schlafregelmäßigkeit (SRI) | 41→1,53 · 60→1 · 75→0,90 [Q: [Cribb 2023](https://pubmed.ncbi.nlm.nih.gov/37995126/)] | 60 | 3 J. |
| Schritte am Tag | 3553→1 · 5801→0,60 · 7842→0,55 · 10 901→0,47 [Q: [Paluch 2022](https://pubmed.ncbi.nlm.nih.gov/35247352/)] | 8000, ab 60 Jahren 6000 | 2,5 J. |
| Moderate Bewegung (Min./Woche)¹ | 0→1 · 75→0,80 · 225→0,69 · 375→0,63 · 600→0,61 [Q: [Arem 2015](https://pubmed.ncbi.nlm.nih.gov/25844730/)] | 150 | 2 J. |
| Intensive Bewegung (Min./Woche)¹ | 2,2→1 · 15→0,82 · 54→0,64 [Q: [Ahmadi 2022](https://pubmed.ncbi.nlm.nih.gov/36302460/)] | 15 | 2 J. |
| Krafttraining (Min./Woche) | 0→1 · 30 bis 60→0,85 · 140→0,90, angelehnt an [Momma 2022](https://pubmed.ncbi.nlm.nih.gov/35228201/) | 10 | 1,5 J. |
| VO₂max | 0,87 je 3,5 ml/kg/min über dem Median [Q: [Kodama 2009](https://pubmed.ncbi.nlm.nih.gov/19454641/)] | [Median nach Alter und Geschlecht](https://pmc.ncbi.nlm.nih.gov/articles/PMC4919021/) [Q] | 4 J. |
| Ruhepuls aus Apple Health² | 1,09 je 10 S/min [Q: [Zhang 2016](https://pubmed.ncbi.nlm.nih.gov/26598376/)] | 62 | 2,5 J. |
| Körperfett | 1,11 je 10 Prozentpunkte [Q: [Jayedi 2022](https://pubmed.ncbi.nlm.nih.gov/35717418/)], Bereich 10 bis 20 % (m), 20 bis 28 % (w), 15 bis 24 % (offen) | oberes Ende des Bereichs | 2 J. |
| Magermasse, falls kein Körperfett vorliegt | 1 Jahr je kg/m² unter 17 (m), 15 (w), 16 (offen); eigene Festlegung | an der Grenze | 2 J. |
| Alkohol (g/Woche) | Lebensjahre direkt: 100→0 · 150→0,5 · 275→1,5 · 425→4,5, angelehnt an [Wood 2018](https://pubmed.ncbi.nlm.nih.gov/29676281/); 1 Glas = 12 g | 100 | 4,5 J. |
| Rauchen (Zigaretten/Tag) | 0,5→1,64 · 5→1,87 [Q: [Inoue-Choi 2017](https://pubmed.ncbi.nlm.nih.gov/27918784/)] · 20→2,85, angelehnt an [Jha 2013](https://pubmed.ncbi.nlm.nih.gov/23343063/) | 0 | 6 J. |

¹ Im Training zählen Zone 2 und 3 als moderat, Zone 4 und 5 als intensiv; im Alltag 40 bis 69 % und ab 70 % der Pulsreserve.

² Die Studien beziehen sich auf den Ruhepuls, nicht auf den Durchschnittspuls im Schlaf. Deshalb zählt hier nie der Puls im Schlaf.

Der [Schlafregelmäßigkeitsindex](https://pubmed.ncbi.nlm.nih.gov/28607474/) vergleicht, ob du zur gleichen Uhrzeit an zwei Folgetagen schläfst oder wach bist (100 = immer gleich).

**Eigene Festlegungen gegen Überschätzung:**

- **Neutrale Punkte und Deckel** je Marker wie in der Tabelle.
- **Doppelzählung:** Schritte, Training, VO₂max und Ruhepuls hängen zusammen. In jedem Verbund (Schlaf · Bewegung, Fitness und Körper · Gewohnheiten) zählt der stärkste Marker voll, jeder weitere halb so viel wie der davor, mindestens 20 %.
- **Wenig Körperfett ist kein Vorteil:** Unter dem Bereich schwindet der Bonus und ist 5 Prozentpunkte tiefer ganz weg. In derselben Studie ist der Zusammenhang J-förmig, das geringste Risiko lag bei rund 25 % [Q]. Einen Aufschlag für sehr niedrige Werte gibt es nicht (eigene Festlegung).
- **Lücken:** Jeder Marker zählt mit dem Anteil seiner Messtage (20 Tage = voll). VO₂max und Körperwerte gelten bis zu 90 Tage weiter, dann mit halbem Gewicht. Alkohol und Rauchen brauchen 14 beantwortete Tage.
- **Weiche Gesamtgrenze:** höchstens 15 % des Alters jünger (max. 10 Jahre) und 25 % älter (max. 15 Jahre). Die Jahre der Marker ergeben zusammen genau den gerechneten Unterschied. Angezeigt wird die Differenz der beiden gerundeten Zahlen (`AgeGap`), sie kann davon um bis zu 0,1 Jahre abweichen.

### Angaben zu Rauchen und Alkohol

Die Einrichtung fragt nach beidem, früher und heute. Das Journal geht vor, sobald 14 Tage in vier Wochen beantwortet sind.

- **Früher geraucht:** `HR = 1 + (HR der damaligen Menge − 1) × Rest`. Rest nach Jahren ohne Zigaretten: 0→1 · 2,5→0,80 · 7,5→0,48 · 12,5→0,36 · 17,5→0,20 · 20→0,02. Eigene Umrechnung aus [Kenfield 2008](https://pmc.ncbi.nlm.nih.gov/articles/PMC2879642/) (HR gegenüber Rauchenden: nie 0,36 · unter 5 Jahre 0,87 · 5 bis 10 0,67 · 10 bis 15 0,59 · 15 bis 20 0,49 · ab 20 0,37) [Q]. Untersucht wurden nur Frauen. Gerechnet wird ab der Mitte des genannten Jahres.
- **Früher getrunken:** zählt 0 Jahre. In [Zhao 2023](https://pmc.ncbi.nlm.nih.gov/articles/PMC10066463/) haben frühere Trinker zwar ein höheres Risiko (RR 1,26), aber viele hören auf, weil sie krank sind [Q]. Das lässt sich nicht trennen, also behauptet Lichtstand nichts.
- **Nach außen** geht das Alter ohne diese Angaben (`shareableBioAge`).

### Vertrauen

Wie genau die Schätzung ist, steht als Prozentzahl daneben. Sie ist eine eigene Festlegung, keine Wahrscheinlichkeit.

| Bereich | Anteil | darin |
|---|---|---|
| Schlaf | 14 % | Dauer 8 · Regelmäßigkeit 6 |
| Aktivität | 16 % | Schritte 6 · moderat 4 · intensiv 3 · Kraft 3 |
| Fitness | 14 % | VO₂max 8 · Ruhepuls 6 |
| Gewohnheiten | 7 % | Alkohol 3,5 · Rauchen 3,5 |
| Körper | 11 % | Körperfett oder Magermasse |
| Blutwerte | 28 % | alle neun Werte des Alters aus Blutwerten |
| nie erreichbar | 10 % | es bleibt eine Schätzung |

- **Warum so:** Uhr und iPhone messen vor allem Verhalten. Daraus schließen Studien auf Gruppen, nicht auf eine einzelne Person. Blutwerte und Körperzusammensetzung messen den Zustand des Körpers selbst. Deshalb bleibt die Schätzung nur mit Uhrdaten bei 44 %, also unter der Hälfte. Mit Journal sind es 51 %, mit Körperfett 62 %, mit Blutwerten 90 %.
- **Lücken:** Jeder Marker zählt mit dem Anteil seiner Messtage wie oben. Was fehlt, wird nicht herausgerechnet.
- **Blutwerte** ändern das biologische Alter nicht, sie prüfen es unabhängig. Sie zählen voll bis 365 Tage nach der Abnahme, halb bis 730 Tage, danach nicht mehr. Liegt das Alter aus Blutwerten außerhalb des Üblichen und das biologische Alter mindestens ein halbes Jahr auf der anderen Seite, zählen sie nicht. Unter 20 und ab 85 Jahren gilt die Formel nicht, dann ist bei 62 % Schluss.
- **Stufen:** gut ab 75 %, grob ab 60 %, darunter ungenau. Ohne Körper- und Blutwerte bleibt es also immer bei „ungenau“.
- **Nach außen** (Assistent, eigene KI) geht nur das Vertrauen ohne Blutwerte, sonst ließe sich ablesen, dass es Laborwerte gibt.

**Grenzen:** Die Studien zeigen Zusammenhänge, keine Ursachen, und untersuchten überwiegend Menschen ab etwa 40 Jahren. Unter 30 Jahren folgt die Sterblichkeit dem Gompertz-Gesetz nur schlecht, dort ist der Wert vor allem eine Orientierung an Gewohnheiten.

## FFMI und Grundumsatz

Unter „Eigene Körperwerte“ stehen für jeden Messtag zwei Zahlen getrennt: der eingetragene Wert („laut Gerät“, meist selbst eine Formel) und die eigene Rechnung („berechnet“). Beide dürfen voneinander abweichen. Gerechnet wird nur aus Werten desselben Tags, gespeichert wird davon nichts, und Kalorienziel, biologisches Alter und alle Scores bleiben davon unberührt.

- **Magermasse:** gemessen, sonst Gewicht × (1 − Körperfett).
- **FFMI** = Magermasse ÷ Größe² in kg/m² ([VanItallie 1990](https://pubmed.ncbi.nlm.nih.gov/2239792/)). Manche Geräte zeigen eine „normierte“ Fassung mit Zuschlag für die Größe, die rechnet Lichtstand nicht. Ohne Größe im Profil gibt es keinen Wert, die Seite sagt es.
- **Grundumsatz** = 370 + 21,6 × Magermasse, bekannt als Katch-McArdle ([Cunningham 1991](https://pubmed.ncbi.nlm.nih.gov/1957828/)). Fehlt die Magermasse, gilt ab 18 Jahren Mifflin-St Jeor wie beim Kalorienziel, ohne den Faktor 1,5. Die Seite nennt die Formel.
- **Muskelprotein** rechnet Lichtstand nicht. Ein fester Anteil an der Magermasse wäre geraten.

## Alter aus Blutwerten

Ein zweiter, eigener Wert neben dem biologischen Alter, nach der Formel PhenoAge. Er erscheint nur, wenn alle neun Werte von derselben Blutabnahme genau vorliegen (ohne „<“ oder „>“, Glukose nüchtern) und das Alter am Tag der Abnahme zwischen 20 und 84 Jahren liegt.

**Werte und Einheiten** [Q: [PhenoAge-Originalarbeit 2018, Tabelle 1](https://pmc.ncbi.nlm.nih.gov/articles/PMC5940111/)]: Albumin g/l, Kreatinin µmol/l, Glukose mmol/l, ln(CRP) mit CRP in mg/dl, Lymphozyten %, MCV fl, RDW %, alkalische Phosphatase U/l, Leukozyten 1000/µl, Alter in Jahren.

```
xb = −19,90667 − 0,03359355·Albumin + 0,009506491·Kreatinin + 0,1953192·Glukose + 0,09536762·ln(CRP)
     − 0,01199984·Lymphozyten + 0,02676401·MCV + 0,3306156·RDW + 0,001868778·AP + 0,05542406·Leukozyten + 0,08035356·Alter
M  = 1 − exp(−1,51714 · exp(xb) ÷ 0,007692696)
PhenoAge = 141,50225 + ln(−0,0055305 · ln(1 − M)) ÷ 0,090165
```

Gerechnet wird in der gleichwertigen Form `141,50225 + (ln(0,0055305 · 1,51714 ÷ 0,007692696) + xb) ÷ 0,090165`, weil M bei Extremwerten auf 1 rundet.

**Quelle:** „An epigenetic biomarker of aging for lifespan and healthspan“, Aging 2018, 10(4), 573–591, DOI [10.18632/aging.101414](https://doi.org/10.18632/aging.101414). Die Gleichung zum Nachrechnen: PLoS Medicine 2018, DOI [10.1371/journal.pmed.1002718](https://doi.org/10.1371/journal.pmed.1002718), Korrektur [10.1371/journal.pmed.1002760](https://doi.org/10.1371/journal.pmed.1002760).

**Druckfehler:** [Liu 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC6312200/) druckt die Gleichung falsch; die [Korrektur 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6388911/) stellt den Schritt über M und zwei Koeffizienten richtig. Auch sie nennt als Nenner 0,09165. Das R-Paket [BioAge](https://github.com/dayoonkwon/BioAge/blob/master/R/phenoage_calc.R) rechnet mit 0,090165 und den ungerundeten Koeffizienten; wir folgen ihm (im Druck fehlt sehr wahrscheinlich eine Null). Der Anhang der Originalarbeit war nicht abrufbar. Die Beispieldaten des R-Pakets setzen `ln(1 + CRP)` ein; das passt nicht zu den Koeffizienten: Eine eigene Nachschätzung an seinen NHANES-III-Daten ergibt für `ln(CRP)` 0,096 bis 0,110 (veröffentlicht 0,0954), für `ln(1 + CRP)` 0,27 bis 0,31.

**Übliche Spanne** (10. bis 90. Perzentil von PhenoAge minus Alter). Eigene Auswertung: NHANES-Runden 1999 bis 2021 aus dem R-Paket, 23 418 nüchterne Erwachsene, ungewichtet.

| Alter | 10 % | Mitte | 90 % |
|---|---|---|---|
| 20 bis 39 | −12,5 | −6,4 | +1,6 |
| 40 bis 64 | −12,3 | −5,6 | +4,5 |
| 65 bis 84 | −11,5 | −3,9 | +7,3 |

**Beispiel:** Albumin 45, Kreatinin 80, Glukose 5,0, CRP 1,0 mg/l (also 0,1 mg/dl), Lymphozyten 30, MCV 90, RDW 13,0, AP 60, Leukozyten 6,0, Alter 40: xb = −9,895275, PhenoAge = 32,72.

**Wann keine Zahl erscheint** (eigene Festlegung). Liegt eine Größe außerhalb dieser Spannen, ist meist eine Einheit oder die Größe verwechselt, oder der Zustand liegt so weit weg von den Daten der Formel, dass die Zahl nichts sagt. Die Spannen sind weit genug für krankhafte Werte, die bei Erwachsenen ohne Klinikaufenthalt vorkommen; sie sind keine Referenzbereiche. Die App nennt dann den Wert zum Nachsehen.

| Größe | Spanne | fängt vor allem |
|---|---|---|
| Albumin | 20 bis 60 g/l | g/dl als g/l, Anteil in Prozent |
| Kreatinin | 20 bis 900 µmol/l | mg/dl als µmol/l |
| Glukose | 2,5 bis 30 mmol/l | verwechselte Einheit |
| CRP | 0,01 bis 30 mg/dl | Faktor 10 nach oben |
| Lymphozyten | 3 bis 80 % | absolute Zahl |
| MCV | 60 bis 130 fl | Tippfehler |
| RDW | 10 bis 25 % | RDW-SD in fl (üblich 37 bis 54) |
| alkalische Phosphatase | 10 bis 500 U/l | µkat/l als U/l |
| Leukozyten | 1 bis 30 Tsd./µl | je µl als Tsd./µl |
| Ergebnis | 0 bis 120 Jahre | mehrere Ausreißer zusammen |

Ist die jüngste vollständige Abnahme so auffällig, tritt keine ältere Zahl an ihre Stelle. Beim Eintragen fragt die App zusätzlich bei RDW über 25 (fl statt %) und bei Lymphozyten mit einem Bereich bis höchstens 10 oder unter 5 ohne Bereich.

**Grenzen:** Die Formel stammt aus US-Daten von 1988 bis 1994 und wurde an 20- bis 84-Jährigen nach mindestens 8 Stunden ohne Essen geprüft. Damals ließ sich CRP erst ab 2,1 mg/l messen (zwei Drittel der Werte lagen darunter), bei niedrigeren Werten rechnet die Formel über ihre Daten hinaus. Sie beschreibt das Sterberisiko von Gruppen. Das biologische Alter aus den Alltagswerten bleibt davon unberührt, weil es keine belegte Formel gibt, die beides verbindet.

### Einheiten der Laborwerte

Umgerechnet wird über die molaren Massen (g/mol): Glukose 180,156 · Cholesterin 386,65 · Kreatinin 113,12 · Harnstoff 60,055 · Harnsäure 168,11 · Bilirubin 584,66 · Hämoglobin je Kette 16 114,5 · 25-OH-Vitamin D 400,64 · B12 1355,37 · Folsäure 441,40 · T3 650,97 · T4 776,87 · Testosteron 288,42 · Östradiol 272,38 · Kortisol 362,46. Triglyzeride mit dem üblichen Faktor 88,5. Verglichen mit der [Tabelle von Labcorp](https://www.labcorp.com/resource/si-unit-conversion-table), Abweichung höchstens 0,3 %. HbA1c: `% = 0,09148 × mmol/mol + 2,152` [Q: [NGSP](https://ngsp.org/ifccngsp.asp)]. Insulin gibt es nur in mU/l, Lipoprotein(a) als Masse und als Teilchenzahl getrennt, weil es dafür keinen einheitlichen Faktor gibt. Die Bereiche in der App stammen allein aus dem Befund des Nutzers.

**Verwechselte Einheit.** Jeder Wert wird mit dem letzten eigenen verglichen, ohne einen solchen mit der üblichen Größenordnung (`anchor`, weite Schwelle: Faktor 8). Passt eine andere Einheit viel besser, fragt die App; gesperrt wird nur, was außerhalb der Grenzen gegen Tippfehler liegt. Kleine Faktoren ohne früheren Wert (CRP 2 mg/dl als mg/l) lassen sich so nicht erkennen.

## Zyklus

Freiwillig. Gerechnet wird nur mit Kalendertagen. Alle Zahlen ohne **[Q]** sind eigene Festlegungen.

1. **Periode:** Blutungstage mit höchstens 2 leeren Tagen dazwischen gehören zusammen. Der erste Tag beginnt eine Periode, außer der letzte Beginn liegt weniger als 15 Tage zurück. Zwischenblutung beginnt oder verlängert nie etwas.
2. **Zyklus:** Beginn bis Tag vor dem nächsten Beginn, der letzte läuft noch.
3. **Was zählt:** nicht länger als 60 Tage, nicht in oder vor einer Pause (Schwangerschaft, Stillzeit, hormonelle Verhütung), nicht älter als ein Jahr. Ab 4 übrigen gilt ein Zyklus ab dem 1,7-Fachen des Medians als vergessener Eintrag, wenn danach mindestens 3 bleiben. Gezählt werden die letzten 6.
4. **Mitte:** Median, bei gerader Anzahl die Mitte der beiden mittleren, ,5 aufgerundet.
5. **Spanne:** ab 3 gezählten Zyklen vom kürzesten bis zum längsten, mindestens aber Median ∓ 4 Tage bei 3, ∓ 3 bei 4 oder 5, ∓ 2 bei 6 Zyklen. Eigene Simulation unter der Annahme normalverteilter Zykluslängen einer Person: Bei einer Streuung von 2,5 Tagen trifft die Spanne in 80 bis 88 % der Fälle, bei 3,5 Tagen in 71 bis 75 %.
6. **Keine Schätzung** ohne Periode, in einer Pause, nach einer Pause ohne neuen Beginn, mit weniger als 3 gezählten Zyklen, bei mehr als 9 Tagen Unterschied zwischen kürzestem und längstem, oder wenn der letzte Beginn sehr lange her ist (mehr als 60 Tage und mehr als 14 Tage über die Spanne hinaus).
7. **Zyklustag:** Beginn = Tag 1, höchstens 60.
8. **Hälften:** Tage der Periode heißen Periode. Sonst zählt der Abstand bis zum nächsten Beginn (beim laufenden Zyklus bis zur geschätzten Mitte): ab 18 Tagen erste Hälfte, 11 bis 17 ohne Angabe, 1 bis 10 zweite Hälfte. 17 Tage ist die obere 95-%-Grenze der zweiten Hälfte, 10 ihr Mittel minus eine Streuung [Q: Bull 2019]. Tage mit einem Periodeneintrag außerhalb einer Periode (zu früh nach dem letzten Beginn) bekommen keine Hälfte. Die Einteilung ist eine Schätzung.
9. **Vergleich:** Handgelenktemperatur, Ruhepuls und HRV (dieselben Größen wie bei den Vitalwerten) je abgeschlossenem gezählten Zyklus: Mittel der letzten 10 Tage minus Mittel der Tage ab 18 vor dem nächsten Beginn, mit mindestens 4 Werten je Seite. Gezeigt wird das Mittel ab 2 Zyklen. Unter 0,05 °C, 1 Schlag pro Minute oder dem Mindestunterschied der HRV (siehe „Vorwerte der Streuung“) heißt es „kaum Unterschied“. Passt ein Wert des Tages in der zweiten Hälfte dazu (Temperatur oder Ruhepuls über, HRV unter dem üblichen Bereich), erklärt eine Karte, dass es daran liegen kann.

Quellen: Zykluslänge 29,3 ± 5,2 Tage, zweite Hälfte 12,4 ± 2,4 (95 %: 7 bis 17), Blutung 4,0 ± 1,5 ([Bull 2019](https://pubmed.ncbi.nlm.nih.gov/31482137/)) [Q]. Schwankungen über 7 Tage sind häufig ([Fehring 2006](https://pubmed.ncbi.nlm.nih.gov/16700687/)) [Q], üblich sind 24 bis 38 Tage ([Merck Manual](https://www.merckmanuals.com/professional/multimedia/table/normal-menstrual-parameters)) [Q]. Handgelenktemperatur in der zweiten Hälfte höher ([Shilaih 2018](https://pubmed.ncbi.nlm.nih.gov/29175999/)), Puls höher und HRV niedriger ([Studie mit 11.590 Personen](https://pubmed.ncbi.nlm.nih.gov/39715818/), Autoren arbeiten bei einem Wearable-Hersteller), wobei HRV nur schwach von der Phase abhängt ([Goodale 2019](https://pubmed.ncbi.nlm.nih.gov/30998226/)) [Q].

**Grenzen:** Nicht zur Verhütung. Keine fruchtbaren Tage, kein Eisprung, keine Diagnose. Zyklen schwanken, die Schätzung kann daneben liegen.

## Einblicke aus dem Journal

Vergleicht Tage mit und ohne eine Gewohnheit über 90 Tage, bewertet jeweils an der folgenden Nacht und der Erholung am Folgetag.

- Je Gruppe mindestens 5 Tage. Unbeantwortete Tage zählen nicht als „ohne“. Skalen: 4 bis 5 gegen 1 bis 2.
- Welch-t-Test mit mindestens 95 % Sicherheit und Korrektur für viele Vergleiche (Benjamini-Hochberg, 10 %). Eigene Einträge zu Zyklus oder Blutwerten zählen dabei für sich, damit ihre Anzahl keine anderen Treffer verschiebt.
- „Gefühl am Morgen“ zählt nicht mit: Es ist ein Ergebnis der Nacht und kein Einfluss auf sie.
- Mindestunterschied: 3 Punkte bei Schlaf und Erholung, 1 S/min Puls im Schlaf, 5 Minuten Tiefschlaf. Bei der HRV 5 % des eigenen Mittels an den Tagen ohne die Gewohnheit, mindestens 1 ms.

**Grenzen:** Ein Zusammenhang ist kein Beweis für eine Ursache. Angezeigt werden höchstens 99 % Sicherheit.

## Ernährung

**Kalorienziel,** erste verfügbare Quelle: eigenes Ziel · mittlerer Verbrauch der letzten 14 Tage (ab 3 Tagen) · [Mifflin-St Jeor](https://pubmed.ncbi.nlm.nih.gov/2305711/) [Q] × 1,5 · 2500 (m), 2000 (w) oder 2250 kcal. Die Einrichtung zeigt dasselbe Ziel schon beim ersten Start (`GoalSuggestion`).

- **Ein eigenes Ziel** gilt genau so, wie es eingetragen ist, auch mit einem Gewichtsziel. Einstellen lassen sich 1200 bis 6000 kcal in Schritten von 50, dazu 0,8 bis 3,0 g Protein je kg, 1 bis 6 l Wasser in Schritten von 0,25 und 20 bis 350 kg (`GoalRange`). Ein älteres Ziel außerhalb bleibt, bis die Person es ändert.
- **Ein berechnetes Ziel** richtet sich nach dem Gewichtsziel, wenn beides bekannt ist, Ziel und Gewicht: Liegt das letzte Gewicht mehr als 1 kg über dem Ziel, gehen 300 kcal ab. Liegt es mehr als 1 kg darunter, kommen 250 kcal dazu. Der Abstand ändert den Betrag nicht. Der Ausgangswert ist vorher auf 10 kcal gerundet, das Ergebnis wird auf 1400 bis 5000 kcal begrenzt. So geht der Rechenweg auf, den die Seiten „Kalorien und Protein“ und „Gewicht“ zeigen. Stößt er an eine Grenze, nennen sie sie. Zahlen und Sätze dafür stammen alle aus `EnergyGoal`.

**Verteilung:** Protein nach g je kg aus dem Profil (höchstens 40 % der Kalorien; ohne Gewicht wird es aus der Körpergröße geschätzt, sonst 72 kg), 30 % Fett, Rest Kohlenhydrate. Ballaststoffe 12,5 g je 1000 kcal, mindestens 30 g. Obergrenzen: Zucker 90 g und gesättigte Fette 22 g je 2000 kcal, Salz 6 g.

**Essen-Score:** Jeder Tag hat seinen eigenen. Er beginnt bei 50, jeder Bestandteil hebt oder senkt ihn, das Ergebnis liegt zwischen 0 und 100. Alles Gute zusammen bringt höchstens 50 Punkte, alle Abzüge zusammen kosten höchstens 54. Mengen und Risiken stehen im Code nur in `FoodBasis.all`, die Punkte berechnet `FoodPoints` daraus.

**So entstehen Mengen und Punkte.** Leitlinie heißt: Weltgesundheitsorganisation (WHO), wo sie nichts nennt World Cancer Research Fund (WCRF), dann Deutsche Gesellschaft für Ernährung (DGE).

1. **Maß:** relatives Risiko (RR) für die Gesamtsterblichkeit aus Auswertungen vieler Beobachtungsstudien, die Mengen vergleichen.
2. **Zwei Quellen je Bestandteil:** Schwingshackl 2017 und eine zweite große Auswertung mit Mengen. Gerechnet wird mit dem Mittel ihrer Logarithmen. Enthält Schwingshackl die Gruppe nicht (Öl, Alkohol) oder endet dort bei einem Glas (gesüßte Getränke), gelten zwei andere. Voraussetzung: Vergleich gegen gar nichts davon, lesbare Mengenwerte und keine widersprüchlichen Zahlen in der Arbeit. Deshalb fehlen Hu 2023 beim Vollkorn (Kurve nicht zugänglich), Wang 2021 bei Obst und Gemüse (Vergleich gegen 2 Portionen) und [Wu 2023](https://doi.org/10.3390/nu15153373) beim Fleisch (widersprüchliche Zahlen, Beleg laut Arbeit sehr niedrig). Danach geht vor: Werte für alle Menschen zusammen, dann eine Kurve vor „je 100 g“, dann die meisten Teilnehmenden.
3. **Beginn:** die Menge, die eine Leitlinie als vertretbar nennt, sonst 0. Das betrifft nur rotes Fleisch: Der WCRF nennt höchstens 350 bis 500 g gegart in der Woche, genommen ist der strengere Wert, 50 g am Tag.
4. **Volle Menge:** bei Nützlichem das Tagesziel der Leitlinie (WHO 400 g Obst und Gemüse, je zur Hälfte, DGE 10 g Öl), aber nie mehr als die Menge, ab der die Kurve keinen weiteren Nutzen zeigt. Sonst die letzte Menge, die beide Quellen abdecken. Wochenempfehlungen der DGE (Hülsenfrüchte mindestens einmal, Fisch ein- bis zweimal) sind kein Tagesziel. Bei Vollkorn nennt die DGE rund 100 g am Tag, die Werte beider Arbeiten reichen bis 90 g.
5. **Verlauf:** Anteil = ln RR(Menge) ÷ ln RR(volle Menge), jeweils ab dem Beginn und zwischen den Werten der Quellen gerade. Nur Alkohol zählt durchgehend gerade ab dem ersten Gramm, weil keine Leitlinie eine unbedenkliche Menge nennt und die Kurve am Anfang ungesichert ist.
6. **Gewicht des Belegs:** × 1, wenn eine starke Empfehlung der WHO dahintersteht oder der WCRF den Beleg „convincing“ oder „probable“ nennt. Das misst die Leitlinie, nicht wie gesichert der Zusammenhang mit der Sterblichkeit ist: Die WHO stuft diesen Beleg bei Vollkorn, Obst und Gemüse selbst als niedrig ein, und beim WCRF geht es um Krebs (Fleisch, Alkohol) und Gewicht (gesüßte Getränke). Sonst zählt die Einstufung in den Arbeiten: hoch × 1, mittel × 0,75, niedrig oder keine × 0,5, sehr niedrig × 0.
7. **Punkte** = k × |ln RR| × Gewicht des Belegs. k ist für alle gleich (55,54), so dass alles Gute zusammen 50 ergibt. Ganze Punkte, bei den guten nach dem größten Rest.
8. Jedes Gramm Lebensmittel zählt nur in einer Gruppe.
9. **Grenzwerte der WHO** für Zucker, Salz und gesättigte Fette: Es gibt starke Empfehlungen, aber keine gesicherte Kurve zur Sterblichkeit. Bis zum Grenzwert kostet es nichts, beim Doppelten alle Punkte, dazwischen gerade. Das Gewicht ist der kleinste Höchstwert der anderen (3). Die Grenzen gelten für das ganze Essen, deshalb zählt Wurst zusätzlich mit ihrem Salz und Fett.

| Bestandteil | Punkte | Beginn und volle Menge am Tag | Quellen | Gewicht des Belegs |
|---|---|---|---|---|
| Vollkorn | 0 bis +12 | 90 g | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 30/60/90 g 0,91/0,84/0,79. [Aune 2016](https://doi.org/10.1136/bmj.i2716): 0,90/0,85/0,81 | × 1, [WHO 2023](https://www.who.int/publications/i/item/9789240073593) |
| Gemüse | 0 bis +9 | 200 g, ohne Kartoffeln, Süßkartoffeln, Mais, Saft und Soße | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 80/160/240 g 0,94/0,91/0,89. [Aune 2017](https://doi.org/10.1093/ije/dyw319): 50/100/150/200 g 0,93/0,87/0,83/0,80 | × 1, WHO 2023 |
| Obst | 0 bis +8 | 200 g ganzes Obst. Getrocknetes zählt vierfach, Saft nicht | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 80/160/240 g 0,94/0,91/0,90. [Aune 2017](https://doi.org/10.1093/ije/dyw319): 50/100/150/200 g 0,94/0,89/0,86/0,84 | × 1, WHO 2023 |
| Nüsse | 0 bis +8 | 15 g Nüsse und Samen | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 28 g 0,85, kein weiterer Nutzen ab etwa 15 g. [Aune 2016](https://doi.org/10.1186/s12916-016-0730-3): 5/10/15 g 0,89/0,84/0,82 | × 0,75, mittel |
| Hülsenfrüchte | 0 bis +6 | 100 g | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 100 g 0,90. [Zargarzadeh 2023](https://doi.org/10.1016/j.advnut.2022.10.009): 0,94 je 50 g | × 1, WHO 2023 |
| Fisch | 0 bis +4 | 60 g. Fischstäbchen zählen zu 65 % | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 100 g 0,93. [Zhao 2016](https://doi.org/10.1038/ejcn.2015.72): 60 g 0,88 | × 0,75, mittel |
| Pflanzenöl | 0 bis +3 | 10 g Fett aus Öl oder Oliven, ohne Kokos und Palm | [Xia 2022](https://doi.org/10.3389/fnut.2022.1041203): 5/10 g 0,90/0,85. [Ke 2024](https://doi.org/10.1039/d3fo05246j): 0,92 je 10 g. Beide für Olivenöl | × 0,5, keine Einstufung |
| Rotes Fleisch | 0 bis −7 | ab 50 g, voll bei 170 g | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 85/170 g 1,16/1,35. [Abete 2014](https://doi.org/10.1017/S000711451400124X): 1,04 (0,92 bis 1,17) je 100 g, nicht gesichert | × 1, [WCRF 2018](https://www.wcrf.org/research-policy/evidence-for-our-recommendations/) |
| Verarbeitetes Fleisch | 0 bis −14 | 120 g. Zählt nicht zusätzlich als rotes | [Schwingshackl 2017](https://doi.org/10.3945/ajcn.117.153148): 30/60/90/120 g 1,12/1,20/1,28/1,35. [Wang 2016](https://doi.org/10.1017/S1368980015002062): 50/100/150 g 1,11/1,19/1,27 | × 1, WCRF 2018 |
| Gesüßte Getränke | 0 bis −10 | 1000 ml | [Li 2023](https://doi.org/10.3389/fnut.2023.1019534): 1000 ml 1,23. [Pan 2022](https://doi.org/10.1080/10408398.2021.1937040): 1,04 je 250 ml, ebenso [Qin 2020](https://doi.org/10.1007/s10654-020-00655-y) | × 1, WCRF 2018 |
| Alkohol | 0 bis −14 | 49 g reiner Alkohol, gerade ab dem ersten Gramm | [Zhao 2023](https://doi.org/10.1001/jamanetworkopen.2023.6185): 35/55 g 1,05/1,19. [Wood 2018](https://doi.org/10.1016/S0140-6736%2818%2930134-X): 30/49 g 1,19/1,46, gegen wenig Trinkende | × 1, WCRF 2018 |
| Zucker im Essen | 0 bis −3 | ab 10 % des Tagesbedarfs (÷ 4 g), voll bei 20 % | [WHO 2015](https://www.who.int/publications/i/item/9789241549028). Zugesetzter Zucker ohne Zusammenhang mit der Sterblichkeit: [Huang 2023](https://doi.org/10.1016/j.nut.2023.112032) | Regel 9 |
| Gesättigte Fette | 0 bis −3 | ab 10 % des Tagesbedarfs (÷ 9 g), voll bei 20 % | [WHO 2023](https://www.who.int/publications/i/item/9789240073630). Über gegen unter 10 %: 1,09 (Reynolds 2022, ISBN 978-92-4-006166-8) | Regel 9 |
| Zu viel Salz | 0 bis −3 | ab 5 g, voll bei 10 g | [WHO 2012](https://www.who.int/publications/i/item/9789241504836). Sterblichkeit nicht gesichert: [Milajerdi 2019](https://doi.org/10.1017/S1368980018002112) | Regel 9 |

**Alkohol:** Der Abzug ab dem ersten Gramm folgt aus den Leitlinien und dem Krebsrisiko, nicht aus der Sterblichkeit. Bei Zhao ist das Risiko für alle zusammen erst ab 45 g am Tag gesichert höher, bei Frauen schon ab 25 g. Bei Wood ist es bis etwa 100 g in der Woche am niedrigsten. Krebs ist aber schon bei höchstens 12,5 g am Tag häufiger, etwa in Speiseröhre (1,26) und Brust (1,04): [Bagnardi 2015](https://doi.org/10.1038/bjc.2014.579). Die [DGE 2024](https://doi.org/10.4455/eu.2024.033) hält keine Menge für unbedenklich.

**Rotes Fleisch:** Der Beleg schwankt. Für alle Menschen zusammen ist der Zusammenhang bei Abete und Wang 2016 nicht gesichert, nur in Teilgruppen. Deshalb wiegt es deutlich weniger als verarbeitetes. Mit Wu 2023 wären es −9 bis −12 statt −7.

**Gesüßte Getränke:** Pan stuft den Beleg zur Sterblichkeit als niedrig ein, Li als hoch.

**Eigene Festlegungen, keine Studienergebnisse:** Punkte statt Risiko, der Start bei 50, k, die Faktoren für den Beleg, das Mittel aus zwei Arbeiten, bei Alkohol auch mit verschiedenen Vergleichsgruppen, die 400 g der WHO je zur Hälfte auf Obst und Gemüse, die Mitten der Klassen bei Alkohol, die gerade Verlängerung, wo eine Arbeit nur einen Wert je Menge nennt, Verdopplung und Gewicht in Regel 9, alle Pflanzenöle wie Olivenöl, Samen wie Nüsse, Avocado als Obst, dazu alles unten zur Zuordnung.

**Grenzen der Studien:**

- Beobachtungsstudien zeigen Zusammenhänge, keine Ursachen.
- Sie messen Gewohnheiten über Jahre, keine einzelnen Tage. Eine Prüfung, ob ein Tageswert daraus etwas aussagt, haben wir nicht gefunden.
- Ob Vollkorn, Hülsenfrüchte und Fleisch roh oder gegart gemeint sind, steht bei Schwingshackl nicht dabei.
- Bei Hülsenfrüchten ist dort nur die gekrümmte Rechnung gesichert, bei Fisch in Europa kein Zusammenhang.
- Die Werte für Öl bei Xia, gesüßte Getränke bei Li und Alkohol bei Wood sind aus Abbildungen abgelesen.
- Obst und Gemüse sind einzeln gemessen. Zusammen ist der Nutzen kleiner (Aune 2017: 400 g zusammen 0,76, einzeln malgenommen 0,67).
- Geprüfte Indizes (AHEI-2010, HEI-2020, Planetary Health Diet Index) gewichten Gemüse, Obst und Vollkorn gleich, hier sind es 9, 8 und 12.

**Nicht gezählt:** Omega-3 extra (steckt im Fisch, Kapseln ohne gesicherte Wirkung auf die Sterblichkeit: [Abdelhamid 2020](https://doi.org/10.1002/14651858.CD003177.pub5)), Ballaststoffe (stecken in Vollkorn, Gemüse, Obst und Hülsenfrüchten), Transfette (die Angabe fehlt in den Nährwerten), Milch, helles Getreide und Eier (kein klarer Zusammenhang oder sehr niedriger Beleg, Schwingshackl 2017), Geflügel ([Onni 2025](https://doi.org/10.1016/j.advnut.2025.100393)), Kartoffeln ([Schwingshackl 2019](https://doi.org/10.1007/s00394-018-1774-2)), Saft (unklar, [Pan 2022](https://doi.org/10.1080/10408398.2021.1937040)) und Getränke mit Süßstoff (Kurve erst ab etwa 600 ml über 1, schwächerer Beleg, Li 2023).

**So rechnet ein Tag:**

- **Tagesmenge:** Der Balken zeigt den Anteil an der vollen Menge, die Punkte folgen dem Verlauf oben. Ab der vollen Menge ändert sich nichts mehr. Weil nur die Summe des Tages zählt, ergibt ein geteilter Eintrag dasselbe wie ein ganzer, und die Reihenfolge ist egal.
- **Tagesbedarf:** das Kalorienziel, mindestens 1400 kcal. Ein niedriges oder fehlendes Ziel macht nichts leichter.
- **Schwelle:** Den Score gibt es, sobald ein Drittel des Tagesbedarfs eingetragen ist, also ab rund 470 kcal. Davor stehen nur die Punkte je Eintrag da. Nichts und wenig zu essen bringt keine Punkte, so ein Tag bleibt nahe 50.
- **Punkte je Eintrag:** Die Einträge zählen der Uhrzeit nach. Jeder bekommt die Differenz zwischen dem gerundeten Stand mit ihm und dem davor, 50 plus alle Einträge ergibt genau den gerundeten Score. Ist ein Bestandteil schon voll, bringt der Eintrag dort 0, und das steht dabei. Wird davor etwas eingetragen, geändert oder gelöscht, rechnet die App alle neu.
- **Meldung beim Eintragen:** Sie zeigt den Unterschied zwischen dem Stand vor und nach der Änderung. Kommt der Eintrag zeitlich zuletzt, sind das genau seine Punkte.
- **Vorzeichen bei 0:** Ein Bestandteil zeigt immer seine Richtung, „+0“ bei Obst, „−0“ bei Zucker. Ein Eintrag zeigt sie, wenn er in eine zählt, aber zu wenig für einen ganzen Punkt oder schon voll ist. Die genaue Wirkung geht vor: Ist Obst voll und kostet das Salz im selben Eintrag etwas, steht dort „−0“. Ein Grund steht nur dabei, wenn er zum Vorzeichen passt. Hähnchen oder Reis stehen bei „0“. Zählt ein Eintrag nur in einen freien Bereich (bei rotem Fleisch, Zucker, Salz oder gesättigten Fetten), steht das dabei, sobald er mindestens ein Zehntel davon verbraucht.
- **Stufen:** unter 34 „Niedrig“, 34 bis 66 „Mittel“, ab 67 „Optimal“, gemessen an der gerundeten Zahl.

**Was in einem Lebensmittel steckt,** in dieser Reihenfolge: die Wahl von Hand („Zählt als“ am Eintrag, gilt auch beim nächsten Mal), feste Tabelle für die eingebauten, Zutaten eines Gerichts, Kategorie bei Open Food Facts, sonst der Name (dort als geschätzt gekennzeichnet). In deutschen Zusammensetzungen entscheidet das Ende des Worts: „Granatapfel“ ist Obst, „Apfelkuchen“ nicht. Nennt ein Name mehrere Lebensmittel („Haferflocken mit Banane“), teilen sie sich die Menge gleichmäßig, egal in welcher Reihenfolge („Kartoffelsalat mit Würstchen“, „Skyr mit Beeren“). Kleine Beigaben hinter „mit“ bekommen zusammen nur 10 % der Menge: Kräuter, Zitrone und Limette, Samen und Kerne, Trockenobst, Speck, Honig, Zucker, Sirup und süße Aufstriche („Suppe mit Kräutern“, „Joghurt mit Rosinen“, „Banane mit Honig“). Allein oder vorn zählen sie wie jedes andere Lebensmittel. Die 10 % sind unsere eigene Festlegung. Ausnahmen: Hängen Obst, Gemüse, Nüsse oder Vollkorn mit „mit“ direkt an Süßem, einem Getränk, Knabberei oder Mus, sind sie nur ein Geschmack und zählen nicht („Eis mit Erdbeeren“, „Tee mit Zitrone und Ingwer“), hinter Hafermilch und Ähnlichem aber mit. Mit „und“ zählt jeder Teil („Schokolade und Banane“), nur ein weiterer Geschmack gleich dahinter bleibt einer („Eis mit Erdbeeren und Himbeeren“). Bei „Pizza mit …“ gehört der Belag zum Fertiggericht, nur Wurst und Schinken zählen (siehe unten). Ohne „mit“ und „und“ ist das zweite Wort meist eine Sorte („Erdbeer Joghurt“). Schnitt- und Mischformen zählen wie das, was davor steht („Apfelspalten“, „Beerenmischung“). Wasser neben anderem bekommt keinen Anteil, Eis hinter einem Getränk auch nicht („Whisky mit Eis“). Obst, Gemüse, Vollkorn, Nüsse, Hülsenfrüchte, Beilagen und Neutrales wie Käse oder Ei erkennt die App nur, wenn jedes übrige Wort bekannt oder harmlos ist („Bio“, „frisch“): „Zauberdrink Orange“ ist kein Obst. Ein erkannter Abzug bleibt daneben mit seinem Anteil bestehen („Brot mit Salami Milano“, „Rindersteak mit Kroketten“), ebenso Fisch neben einer unbekannten Beilage („Lachs mit Kroketten“). Lässt sich nichts zuordnen, bewegen nur Salz und gesättigte Fette Punkte, und im Eintrag und am Tag steht „keine Angabe“. Fertiggerichte wie Pizza und belegte Brote wie „Käsebrot“ zählen nur mit Salz, gesättigten Fetten und Zucker.

**Gerichte mit Fleisch:** Nennt der Name es eindeutig, zählt ein vorsichtiger Anteil der Menge als Fleisch, immer als „geschätzt“. Der Rest bleibt „keine Angabe“. Alle Anteile sind unsere eigene Festlegung.

| Gericht | zählt als | Anteil |
|---|---|---|
| Döner, Dürüm, Yufka, Gyros, Kebab, Hamburger, Cheeseburger, Burger | rotes Fleisch | 25 % |
| Bolognese, Lasagne, Chili con Carne, Moussaka | rotes Fleisch | 15 % |
| Gulasch | rotes Fleisch | 40 % |
| Currywurst | verarbeitetes Fleisch | 60 % |
| Hotdog | verarbeitetes Fleisch | 35 % |
| Belegtes Brot oder Brötchen in einem Wort („Wurstbrot“, „Salamibrötchen“) und Sandwich mit Wurst, Schinken oder Salami. „Brot mit Salami“ teilt sich dagegen je zur Hälfte | verarbeitetes Fleisch | 25 % |
| Pizza mit Salami, Schinken, Speck oder Wurst („Pizza Salami“, „Salamipizza“, „Pizza Prosciutto“) | verarbeitetes Fleisch | 10 % |
| Carbonara | verarbeitetes Fleisch | 5 % |

Kein Fleisch zählt, wenn der Name Geflügel, Fisch, Gemüse oder Ersatz nennt („Hähnchen Döner“, „Lasagne mit Lachs“, „Falafel Döner“, „Veggie Burger“) oder nur eine Soße, Suppe oder den Teig meint („Burger Soße“). „Pizza Peperoni“ ist im Deutschen die Schote. Neben einer Beilage gilt der Anteil nur für den Teil des Gerichts („Pommes und Currywurst“).

**Gesüßte Getränke** zählen in Millilitern, ihr Zucker zählt nicht noch einmal beim Essen. Dazu gehören Cola, Limonade, Eistee, Energydrinks, Nektar und Fruchtsaftgetränke, wenn sie mehr als 2,5 g Zucker je 100 ml haben. Fehlt die Angabe, zählen sie als geschätzt, außer im Namen oder in der Kategorie steht „Zero“, „light“ oder „ungesüßt“. Neben Essen („Pizza und Cola“) gehören 10 g Zucker je 100 ml zum Getränk, der Rest zählt beim Essen. Das entspricht Cola und ist eine eigene Festlegung. Mit mehr als 20 g Zucker je 100 g ist es Pulver oder Sirup und zählt als Zucker im Essen, auch das ist eine eigene Festlegung. Saft und Schorle sind keine gesüßten Getränke, Radler zählt nur als Alkohol. „Wasser mit Sirup“ zählt als Zucker im Essen.

**Vollkorn** misst sich an Vollkornbrot mit 215 kcal je 100 g, weil in Gekochtem mehr Wasser ist: Menge × Kalorien ÷ 215, höchstens die eigene Menge. Gekochter Vollkornreis zählt so mit etwas mehr als der Hälfte.

**Alkohol** je 100 g, gerundet nach dem [Bundeslebensmittelschlüssel BLS 4.0](https://doi.org/10.25826/Data20251217-134202-0) (Max Rubner-Institut, CC BY 4.0): Bier 4 g, Radler 2 g, Wein und Sekt 9 g, Spirituosen 32 g.

**Früher gespeicherte Lebensmittel** haben andere Einheiten (Vollkorn in Kilokalorien, Omega-3 statt Fisch). Aus Tabelle oder Name bestimmt die App sie neu, eine Kategorie lässt sich aus den Mengen ablesen, Gerichte rechnet sie um. Omega-3 gilt nur als Fisch, wenn der Name Fisch nennt, sonst steht dort „keine Angabe“. Geht das nicht eindeutig, steht dort „mindestens“ oder „keine Angabe“. Vollkorn in alten Gerichten fällt bei trockenen Flocken bis zu 1,7-fach zu hoch aus und gilt deshalb als geschätzt.

**Zugesetzter Zucker** steht auf kaum einer Packung und ist immer geschätzt:

- Ohne bekannte Gruppe steht dort „keine Angabe“, und der Zucker kostet nichts. Dasselbe gilt für Mus, Kompott, Smoothies, Cider und Cocktails.
- Steht ganzes Obst in einem eigenen Teil nach „mit“ oder „und“, ist der Zucker „keine Angabe“, außer Süßes ist dabei: „Joghurt mit Banane“ und „Pfannkuchen mit Apfel“ kosten dafür nichts. Neben Süßem kostet der Zucker, frei sind 15 g je 100 g vom Anteil des Obstes, das ist eine eigene Festlegung („Schokolade und Banane“, „Banane mit Nutella“). Hängt das Obst nur als Geschmack mit „mit“ an Süßem („Eis mit Erdbeeren“), zählt der ganze Zucker. Steht noch Brot oder anderes daneben („Brot mit Nutella und Banane“), bleibt es bei „keine Angabe“. Enthält nichts davon zugesetzten Zucker („Haferflocken mit Banane“), zählt keiner.
- Zwei Teile nur mit Komma sind eine Sorte: „Joghurt, Erdbeere“ rechnet wie „Joghurt Erdbeere“. Bei drei oder mehr Teilen gilt es als Aufzählung.
- Bei reinem Saft und Saftschorle zählt keiner, als Obst zählen sie aber auch nicht. Nektar, Fruchtsaftgetränk und Limonade sind gesüßte Getränke, Sirup ist Süßes.
- Bei Obst, Gemüse, Hülsenfrüchten, Nüssen, Getreide, Brot, Fleisch, Fisch und Käse zählt keiner.
- Bei Milch, Milchprodukten, Porridge und Fertiggerichten zählt nur, was über 5 g je 100 g liegt. So viel ist etwa Milchzucker. Das gilt auch für alles, was daneben steht („Müsli mit Joghurt“). Steht Süßes daneben, bleiben nur 5 g je 100 g von ihrem Anteil frei („Kaffee mit Milch und Zucker“, „Joghurt mit Honig“).
- „Ungesüßt“, „zuckerfrei“ und „ohne Zuckerzusatz“ im Namen heißen: kein zugesetzter Zucker, auch bei Müsli und Haferdrink.
- Bei Süßem, Honig und Müsli zählt der ganze Zucker, bei Süßem auch neben Unbekanntem („Brot mit Nutella und …“). Müsli mit getrocknetem Obst kommt dabei etwas zu schlecht weg.
- Den von Open Food Facts errechneten Wert nimmt die App nicht für Süßes, dort stand in einer Stichprobe bei Cola auch 0. Sonst gilt er höchstens bis zum Gesamtzucker. Wo die Gruppe den Zucker offenlässt, zählt er nur, wenn er über 0 liegt.

**Fehlende Angaben** (Zucker, Salz, gesättigte Fette) zählen nie als 0: Der Bestandteil bekommt dafür keine Punkte und trägt „mindestens“ oder „keine Angabe“. Eine angegebene 0 ist eine Angabe. Sind die Nährwerte aus Foto oder Text geschätzt, gelten alle Bestandteile als geschätzt.

Die Zuordnung der Lebensmittel, die Anteile an Fleisch in Gerichten, die Regeln zum Zucker und die Schwelle sind eigene Festlegungen. Mindestanteile an Fisch und Fleisch in Paniertem folgen den Leitsätzen des Deutschen Lebensmittelbuchs (Fischstäbchen 65 %, Schnitzel 70 %).

**Koffein:** halbiert sich alle 5 Stunden. Das ist ein gängiger Mittelwert, von Mensch zu Mensch sind große Abweichungen möglich. Ohne Uhrzeiten nimmt die App je die Hälfte 1 und 6 Stunden nach dem Aufstehen an.

**Grenzen:** Die eingebauten Lebensmittel sind gerundete Durchschnittswerte je 100 g ohne Einzelquelle. Genauer ist die Packungsangabe. „Zucker“ in den Nährwerten ist der gesamte Zucker, auch der aus Obst und Milch, weil Packungen ihn nicht trennen. Der Essen-Score beschreibt, was an einem Tag eingetragen wurde, übersieht versteckte Zutaten in Fertigem und sagt nichts über Gesundheit oder Gewicht.

## Kraft

- **Geschätzter Bestwert (1RM):** Epley, `Gewicht × (1 + Wiederholungen ÷ 30)`, bei einer Wiederholung das Gewicht selbst. Für Bestwerte zählen nur Sätze mit 1 bis 12 Wiederholungen, darüber wird die Schätzung ungenau.
- **Rekorde:** je Übung der beste Arbeitssatz nach geschätztem Maximum, Gewicht und Volumen (Gewicht × Wiederholungen), ohne Gewicht nach Wiederholungen oder Zeit. Verglichen wird nur mit früheren Trainings, beim ersten Mal gibt es keinen.
- **Belastung eines Krafttrainings:** die Kraftpunkte aus [Belastung](#belastung) nur für dieses Training, auf derselben Skala von 0 bis 100. Unter 30 leicht, unter 60 mittel, unter 80 hoch, darüber sehr hoch (eigene Festlegung).
- **Aktive Dauer:** Summe der Zeiten von Play bis Haken aller erledigten Sätze, auch beim Aufwärmen, ohne Pausen und ohne die Zeit, in der das Training angehalten war. Fehlt bei einem Satz Beginn oder Ende, etwa von der Uhr, steht „–“ da. Die **Gesamtdauer** reicht vom Beginn bis zum Ende, ebenfalls ohne angehaltene Zeit.
- **Energie:** gemessen, wenn eine Uhr das Training getrennt aufgezeichnet hat, sonst geschätzt aus `MET × Gewicht × Stunden` ohne Unterbrechungen: 3,5 MET bis Anstrengung 4, 6 ab 8, sonst 5. Die aktive Energie lässt 1 MET Ruheumsatz weg, der auch bei einer Messung geschätzt ist. Ohne Körpergewicht gibt es keine Schätzung.
- **Muskelfrische:** `e^(−Ermüdung ÷ 7)`. Jeder harte Satz ermüdet den Hauptmuskel voll und Hilfsmuskeln halb. Die Ermüdung klingt mit einer Zeitkonstante von 38 Std. (große Muskeln) bzw. 28 Std. (kleine) ab. Ausdauer zählt mit: 40 Rohpunkte entsprechen etwa einem Satz. Eigene Festlegungen.
- **Bester Satz:** erst das Gewicht, bei gleichem Gewicht die Wiederholungen oder Sekunden. Der Pokal im Verlauf einer Übung folgt dagegen derselben Rechnung wie „Neuer Rekord“ im Training (siehe „Rekorde“), steht aber nur am wichtigsten Rekordsatz: zuerst Schätzwert, dann Gewicht, dann Volumen.
- **Kurve einer Übung:** ein Wert je Training aus erledigten Arbeitssätzen, höchstes Gewicht, Gewicht × Wiederholungen des besten Satzes, bewegtes Gewicht, Schätzwert, meiste Wiederholungen oder längste Dauer. „Mehr als Anfang November“ vergleicht den höchsten Wert im Zeitraum mit dem ersten. Die Seite beginnt mit der ersten Messgröße, die im Zeitraum Werte hat, wer zuletzt ohne Gewicht trainiert hat, sieht also Wiederholungen.
- **Dauer einer Routine:** je Übung 60 Sek. zum Aufbauen, je Satz 40 Sek. oder seine eingestellte Dauer, dazu die Pausen ohne die letzte, auf 5 Min. gerundet. Eigene Schätzung.
- **Scheiben:** größte zuerst, je Seite. Geht ein Gewicht nicht genau auf, zeigt die App die nächstkleinere mögliche Beladung.

**Grenzen:** Die Frische beschreibt nur erfasstes Training, keinen Muskelkater und keine Verletzung.

## Trainingsplan

- **Zeit einer Woche:** links die erreichte, rechts die geplante. Erreicht ist die gemessene Dauer der Trainings zum Plan, ohne Unterbrechungen. Von Hand Abgehaktes ohne Training zählt mit der geplanten Dauer, eine andere gibt es nicht. Ein vorgezogenes oder nachgeholtes Training zählt zur Woche seiner Einheit. Trainings außerhalb des Plans zählen nicht mit.
- **Belastung eines Trainings:** derselbe Wert wie auf der Seite Belastung, hier nur aus diesem einen Training.
- **Ausgelassen** ist eine Einheit, die jemand auslässt oder deren Tag ohne Training vorbei ist. Ein Training an dem Tag geht immer vor, und an einem vergangenen Tag lässt sie sich nachträglich von Hand abhaken.
- **Geschafft** ist ein Plan, wenn seine letzte Woche begonnen hat oder alles erledigt oder bewusst ausgelassen ist. Sonst heißt er „Beendet“.
- **„trainiert“** in der Zusammenfassung zählt nur Gemessenes und Eingetragenes, ab 10 Stunden in ganzen Stunden.
- **Zuwachs:** das schwerste Gewicht einer Übung im ersten und im letzten Training des Plans, ohne Aufwärmen und Abkühlen. Gezeigt werden die fünf größten im Verhältnis, Rückgänge nicht.
