# Lichtstand

Privates Projekt. Der Code ist öffentlich einsehbar, gedacht ist er aber nur für den Eigentümer. Er ist nicht zum Mitmachen, Nachbauen oder Weiterverwenden freigegeben, siehe [LICENSE](LICENSE).

Lichtstand ist eine App für iPhone und Apple Watch, die aus Apple-Health-Daten Schlaf, Erholung, Belastung, Stress und Energie je Tag berechnet. Die Rechnung läuft auf dem Gerät. Kein Medizinprodukt.

## Dokumentation

- [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md): Aufbau der Module
- [docs/BERECHNUNG.md](docs/BERECHNUNG.md): Formeln
- [docs/TESTFLIGHT.md](docs/TESTFLIGHT.md): Auslieferung über TestFlight
- [AGENTS.md](AGENTS.md): Arbeitsregeln und was die CI erzwingt

## Befehle

| Zweck | Befehl |
|---|---|
| Regeln und Syntax prüfen | `Scripts/pruefe.sh` |
| Rechenkern testen (Mac oder Linux) | `Scripts/kern.sh` |
| App bauen | `xcodebuild build -project Lichtstand.xcodeproj -scheme Lichtstand -destination 'generic/platform=iOS Simulator'` |
| Oberfläche testen, nur im Simulator | in Xcode ⌘U mit dem Schema „Lichtstand“ |
| Archiv für TestFlight bauen und prüfen | `Scripts/testflight.sh archiv` |
| Zu TestFlight hochladen | `gh workflow run testflight.yml --ref main` |
| Projektdatei neu erzeugen (nach Änderungen an `project.yml`) | `xcodegen generate` |

Mac-Jobs laufen nur auf Ansage, siehe `AGENTS.md`.

## Fremde Quellen und Dienste

- Wetter (abschaltbar):  Weather über WeatherKit, [Quellen der Wetterdaten](https://weatherkit.apple.com/legal-attribution.html). Apple bekommt dafür und für den Ortsnamen nur einen auf etwa einen Kilometer gerundeten Standort. Mit dem Wetter kommen Auf- und Untergang der Sonne, danach richtet sich der Himmel der Übersicht.
- Lebensmittelsuche: [Open Food Facts](https://world.openfoodfacts.org/), ODbL. Übertragen wird nur der Suchbegriff oder Barcode.
- Übungsliste: [free-exercise-db](https://github.com/yuhonas/free-exercise-db), Unlicense. Namen und Hinweise sind eigene Texte, Bilder werden nicht übernommen.
- Claude: wird nur mit ausdrücklicher Zustimmung angesprochen, über einen eigenen Server. Was dabei übertragen werden darf, legt der Vertrag in `Vertrag/` fest.

## Lizenz

Alle Rechte vorbehalten. Siehe [LICENSE](LICENSE).
