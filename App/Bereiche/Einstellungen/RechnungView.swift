import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Thema der Berechnung: Kurzfassung für die Liste, Text und Anteile für die eigene Seite.
private struct Topic: Identifiable {
    let id: String, symbol: String, color: Color, short: String, text: String
    var shares: [(name: String, percent: Int)] = []
    var own: String
    var showsFoodSources = false
}

/// Verständliche Erklärung der Berechnungen. Muss zu Packages/LichtstandKit/Sources/LichtstandKit/Rechnung passen.
struct RechnungView: View {
    /// „Vollkorn (17), Nüsse (9) und Obst (4)“.
    private static func foodPoints(isGood: Bool) -> String {
        FoodFactor.allCases.filter { $0.isGood == isGood }.map { "\($0.name) (\(Format.number(abs($0.most))))" }.formatted(.list(type: .and).locale(Locale(identifier: "de_DE")))
    }

    private static let topics: [Topic] = [
        Topic(id: "Schlaf", symbol: "moon.fill", color: Theme.sleep, short: "Dauer, Ruhe, Rhythmus und Phasen",
              text: "Jeder Teil der Nacht bekommt Punkte von 0 bis 100. Die Dauer wird mit deinem Bedarf verglichen, Tiefschlaf und REM-Schlaf mit einem Anteil davon. Fehlt ein Teil, etwa die Schlafphasen, verteilt sich sein Anteil auf die übrigen. Ist auch die Wachzeit nicht gemessen, ist der Wert nur geschätzt.\n\nUnter 70 gilt eine Nacht als schwach, über 85 als sehr gut.\n\nDein Bedarf beginnt bei deinem Schlafziel, ohne eigenes Ziel bei der Empfehlung für dein Alter. Nach viel Belastung kommen bis zu 30 Minuten dazu. Was dir aus den letzten 7 Tagen fehlt, verteilt sich auf vier Nächte, höchstens 90 Minuten je Nacht. Ein Nickerchen senkt dieses Defizit, den Schlafwert ändert es nicht.\n\nDie Regelmäßigkeit vergleicht Einschlafen und Aufwachen mit deinen üblichen Zeiten der 14 Tage davor. Sie zählt ab fünf Nächten und nicht bei wechselnden Schichten oder wenn deine Zeiten stark schwanken. Bist du in der Nacht länger wach, zählen beide Schlafblöcke zusammen, wenn die Pause zwischen 22 und 8 Uhr liegt und höchstens drei Stunden dauert.",
              shares: [("Schlafdauer", 45), ("Schlafeffizienz", 20), ("Regelmäßigkeit", 11), ("Durchschlafen", 7), ("Tiefschlaf", 6), ("REM-Schlaf", 6), ("Pulsabsenkung", 5)],
              own: "Die Anteile, die Punktekurven und die Zuschläge."),
        Topic(id: "Erholung", symbol: "leaf.fill", color: Theme.recovery, short: "Letzte Nacht gegen deine 60 Tage davor",
              text: "Die Werte der letzten Nacht werden mit deinen eigenen der 60 Tage davor verglichen, nicht mit denen anderer Menschen. Eine Nacht, in der Herzfrequenzvariabilität und Puls genau wie üblich sind, bringt für beide 67 Punkte. Beide zählen nur, solange du wirklich schläfst. Die Variabilität entsteht aus den einzelnen Herzschlägen (RMSSD). Gestörte Messungen zählen nicht, und ohne eine gute hat die Nacht keinen Wert. Ohne Variabilität oder ohne Puls gibt es keine Erholung. Stammt die Variabilität aus wenigen Messungen, zählt ihre Abweichung schwächer. Fehlen Atmung, Temperatur oder Sauerstoff, zählen sie wie in einer normalen Nacht. Die Pulsabsenkung aus dem Schlafwert bleibt hier weg, weil der Puls schon zählt. Fehlen die Herzschläge in den meisten Nächten, rechnet Lichtstand für alle Tage mit dem Wert aus Apple Health (SDNN). Mit einer bis vier Nächten zum Vergleich ist der Wert nur geschätzt, ab fünf ist er sicher, und bis zur 30. wird er genauer.",
              shares: [("Variabilität (HRV)", 30), ("Ruhepuls", 30), ("Schlafwert", 25), ("Atemfrequenz", 7), ("Handgelenktemperatur", 5), ("Sauerstoffsättigung", 3)],
              own: "Die Anteile, wie stark eine Abweichung zählt und welche Herzschläge als Messfehler gelten."),
        Topic(id: "Belastung", symbol: "flame.fill", color: Theme.load, short: "Training und Alltag auf einer Skala bis 100 %",
              text: "Beim Training zählt jede Minute mit der Nummer ihrer Pulszone, eine Minute in Zone 4 also vierfach. Dieses Verfahren stammt von Edwards. Puls, der kaum über deinem Ruhepuls liegt, zählt nicht. Bei den meisten Trainings, die mehr als 60 Tage zurückliegen, schätzt Lichtstand die Zonen aus dem Durchschnittspuls. Ohne Puls rechnet Lichtstand mit Dauer mal gefühlter Anstrengung. Kraftsätze zählen nach Gewicht, Wiederholungen und Muskelgröße. Dazu kommt der Alltag aus Schritten oder aus Puls, der mindestens 30 Prozent des Abstands zwischen Ruhe- und Maximalpuls erreicht. Gibt es vom Tag nur Trainings, ist der Wert nur geschätzt.\n\nAus der Summe wird ein Wert von 0 bis 100 %, der oben immer langsamer wächst. Dein Zielbereich liegt um den Schnitt der letzten 14 Tage, verschoben um bis zu 16 Prozentpunkte nach deiner Erholung. Liegt die Erholung unter 45 % oder sind mehrere Vitalwerte auffällig, gibt es kein Ziel, sondern nur eine Obergrenze.",
              own: "Die Punkte je Kraftsatz, die Grenze von 30 Prozent, die Kurve bis 100 und die Breite des Zielbereichs."),
        Topic(id: "Stress", symbol: "waveform.path.ecg", color: Theme.neutral, short: "Puls und Variabilität gegen deine Ruhe",
              text: "Für jede Viertelstunde im Wachzustand vergleicht Lichtstand deinen Puls und, wenn in der Nähe gemessen, deine Herzfrequenzvariabilität mit deinen ruhigen Zeiten der letzten 60 Tage. Trainings samt 30 Minuten danach, Schlaf und viel Bewegung bleiben außen vor. Unter 40 gilt als niedrig, ab 70 als hoch.\n\nGemessen wird körperliche Anspannung. Auch Kaffee, Hitze oder Freude können sie erhöhen.",
              own: "Die Grenzen 40 und 70 und das Verhältnis von Puls zu Variabilität."),
        Topic(id: "Energie", symbol: "bolt.fill", color: Theme.energy, short: "Eine Reserve, die Schlaf füllt",
              text: "Eine Reserve von 0 bis 100, die nie auf einen festen Wert zurückgesetzt wird. Schlaf füllt sie, je voller sie ist, desto langsamer. Wachsein, Stress und Belastung leeren sie. Der Stand um Mitternacht plus geladen minus verbraucht ergibt den aktuellen Wert. Die gestrichelte Vorschau nimmt einen üblichen Resttag ohne weiteres Training an.",
              own: "Das ganze Modell. Es ist eine Anschauung, keine Messung."),
        Topic(id: "Trainingsstand", symbol: "chart.line.uptrend.xyaxis", color: Theme.accent, short: "Fitness, Ermüdung und Form",
              text: "Fitness ist der gewichtete Schnitt deiner Trainingspunkte über 42 Tage, Ermüdung der über 7 Tage. Form ist Fitness minus Ermüdung. Liegt die Ermüdung über dem 1,5-Fachen der Fitness, warnt Lichtstand vor zu schneller Steigerung.",
              own: "Die Grenzen zwischen Aufbau, Halten und Entlastung."),
        Topic(id: "Biologisches Alter", symbol: "hourglass", color: Theme.accent, short: "Gewohnheiten in Lebensjahre umgerechnet",
              text: "Jeden Montag schaut Lichtstand auf die vier Wochen davor. Veröffentlichte Studien sagen, wie stark zum Beispiel Schritte oder der Ruhepuls aus Apple Health mit dem Sterberisiko zusammenhängen. Dieses Risiko wird in Jahre umgerechnet, mit der Faustregel, dass es sich etwa alle acht Lebensjahre verdoppelt.\n\nVerwandte Marker messen teils dasselbe. Deshalb zählt der stärkste voll und jeder weitere nur noch zum Teil. Das Ergebnis liegt höchstens 10 Jahre unter und 15 Jahre über deinem Kalenderalter, bei jüngeren Menschen weniger.\n\nMit Uhr und iPhone allein bleibt das Vertrauen unter der Hälfte. Sie zeigen, wie du lebst. Körperwerte und Blutwerte zeigen, wie es deinem Körper geht, und machen die Schätzung verlässlicher.",
              own: "Die Abschwächung verwandter Marker, die Höchstgrenzen und das Vertrauen in Prozent."),
        Topic(id: "Alter aus Blutwerten", symbol: "testtube.2", color: Theme.accent, short: "Neun Laborwerte nach PhenoAge",
              text: "Die Formel heißt PhenoAge. Forschende haben 2018 an Blutwerten vieler Erwachsener in den USA untersucht, welche Werte mit der Sterblichkeit zusammenhängen, und daraus ein Alter berechnet. Sie beschreibt Gruppen und sagt nichts Sicheres über dich. Ein Infekt, Medikamente oder hartes Training kurz vor der Blutabnahme verändern sie. Dein biologisches Alter aus den Alltagswerten ändert sie nicht, sie erhöht nur das Vertrauen darin. Die beiden Zahlen darfst du nicht miteinander verrechnen.\n\nAlle neun Werte müssen von derselben Blutabnahme stammen, nüchtern und ohne „<“. Liegt eine Größe weit außerhalb des Üblichen, zeigt Lichtstand keine Zahl.\n\nQuelle: „An epigenetic biomarker of aging for lifespan and healthspan“, Aging 2018, 10(4), 573–591, DOI 10.18632/aging.101414. Gleichung nach PLoS Medicine 2018, DOI 10.1371/journal.pmed.1002718, mit Korrektur DOI 10.1371/journal.pmed.1002760. Der gedruckte Nenner 0,09165 ist sehr wahrscheinlich ein Druckfehler; gerechnet wird mit 0,090165.",
              own: "Die übliche Spanne haben wir aus Daten derselben Studienreihe selbst ausgerechnet."),
        Topic(id: "Einblicke aus dem Journal", symbol: "lightbulb.fill", color: Theme.gold, short: "Nächte mit und ohne einen Eintrag",
              text: "Lichtstand vergleicht Nächte nach Tagen mit einem Eintrag mit Nächten nach Tagen ohne ihn, über 90 Tage. Beide Gruppen brauchen mindestens fünf Tage. Gezeigt wird nur, was in einem statistischen Test mindestens 95 Prozent Sicherheit erreicht und auch die Korrektur für viele Vergleiche übersteht.\n\nEin Zusammenhang beweist keine Ursache.",
              own: "Die Mindestzahl an Tagen und die Schwellen."),
        Topic(id: "Kalorienziel", symbol: "fork.knife", color: Theme.nutrition, short: "Dein Verbrauch und dein Gewichtsziel",
              text: "Dein eigenes Ziel geht vor. Sonst gilt dein mittlerer Verbrauch der letzten 14 Tage, ab drei Tagen mit Messung. Fehlt er, rechnet Lichtstand mit der Formel von Mifflin und St Jeor aus Gewicht, Größe, Alter und Geschlecht. Das Ergebnis nimmt es je nach deiner Aktivität mal 1,4 bis 1,9, ohne Angabe mal 1,5. Gehst du mehr Schritte, als zu deiner Angabe passen, kommen sie dazu. Fehlen auch diese Angaben, gilt ein Richtwert zwischen 2000 und 2500 Kilokalorien.\n\nHast du ein Gewichtsziel und kein eigenes Kalorienziel, zieht Lichtstand 300 Kilokalorien ab, solange du mehr als ein Kilo darüber liegst. Liegst du mehr als ein Kilo darunter, kommen 250 dazu. Das berechnete Ziel bleibt zwischen 1400 und 5000.\n\nMit „Jeden Tag anpassen“ steigt das Ziel, sobald du dich mehr bewegt hast als sonst am ganzen Tag. Ab 20 Uhr sinkt es, wenn du deutlich weniger Bewegung hattest und tagsüber Puls gemessen wurde. Es ändert sich höchstens um ein Fünftel.",
              own: "Die Zuordnung der Faktoren, die 300 und 250 Kilokalorien, die Grenzen und die Regeln für „Jeden Tag anpassen“."),
        Topic(id: "Essen-Score", symbol: "fork.knife", color: Theme.good, short: "Punkte für das, was du isst",
              text: "Jeder Tag beginnt bei 50 Punkten und liegt immer zwischen 0 und 100. \(foodPoints(isGood: true)) bringen Punkte. \(foodPoints(isGood: false)) kosten welche. Die Zahl dahinter ist das Meiste, was möglich ist.\n\nBei Lebensmitteln stammen die Mengen aus Studien, die sehr viele Menschen über Jahre begleitet haben. Je stärker eine Menge dort mit der Sterblichkeit zusammenhing, desto mehr Punkte. Voll zählt das, wenn eine Leitlinie der WHO oder des World Cancer Research Fund dahintersteht, sonst weniger, je nachdem wie die Arbeit ihren Beleg einstuft. Eine Ursache belegen solche Studien nicht, und sie messen Gewohnheiten, keine einzelnen Tage. Für Zucker, Salz und gesättigte Fette gelten die Grenzwerte der WHO. Bis dahin kosten sie nichts, beim Doppelten alles. Rotes Fleisch kostet erst ab 50 g am Tag etwas, so viel hält der World Cancer Research Fund für vertretbar. Alkohol zählt ab dem ersten Gramm, weil Fachgesellschaften keine Menge für unbedenklich halten.\n\nJeder Bestandteil zählt nach der Menge über den ganzen Tag und nur bis zu seiner Obergrenze. Ob du etwas auf einmal oder in mehreren Einträgen einträgst, ändert den Score nicht. Am Eintrag steht, was er der Uhrzeit nach verändert hat.\n\nSichtbar wird der Score, sobald ein Drittel vom Kalorienziel eines üblichen Tages eingetragen ist, mindestens aber rund 470 Kilokalorien. Nichts zu essen bringt keine Punkte, und mehr zu essen ist nicht nötig.\n\nWas in einem Lebensmittel steckt, kommt aus einer festen Tabelle, der Kategorie bei Open Food Facts oder dem Namen. Zugesetzten Zucker nennen Packungen nicht, deshalb schätzt Lichtstand ihn aus dem Gesamtzucker. Zucker aus Obst, reinem Saft und Milch zählt nicht, der aus Cola und Limonade zählt beim Getränk.\n\nIst nicht bekannt, was in etwas steckt, steht dort „keine Angabe“. Dann zählen nur sein Salz und seine gesättigten Fette. Am Eintrag kannst du unter „Zählt als“ selbst wählen, was es ist.",
              own: "Die Umrechnung in Punkte, der Start bei 50, die Stufen, die volle Menge beim Doppelten der Grenzwerte, die Zuordnung der Lebensmittel und die Schätzung des Zuckers.",
              showsFoodSources: true),
        Topic(id: "Koffein", symbol: "cup.and.saucer.fill", color: Theme.strength, short: "Wie lange es im Körper bleibt",
              text: "Die Kurve nimmt an, dass sich Koffein im Körper alle fünf Stunden halbiert. Von Mensch zu Mensch kann das stark abweichen. Kennt Lichtstand nur die Tagesmenge, nimmt es je die Hälfte eine und sechs Stunden nach dem Aufwachen an.",
              own: "Die angenommenen Uhrzeiten."),
        Topic(id: "Bestwert im Krafttraining", symbol: "figure.strengthtraining.traditional", color: Theme.strength, short: "Geschätztes Gewicht für eine Wiederholung",
              text: "Der Bestwert ist das Gewicht, das du geschätzt genau einmal schaffst. Die Formel von Epley rechnet Gewicht mal (1 + Wiederholungen durch 30). Es zählen erledigte Sätze mit 1 bis 12 Wiederholungen, ohne Aufwärmsätze. Bei mehr Wiederholungen wird die Schätzung zu ungenau.",
              own: "Die Grenze von 12 Wiederholungen."),
        Topic(id: "Pulszonen und übliche Bereiche", symbol: "heart.fill", color: Theme.alert, short: "Woran deine Werte gemessen werden",
              text: "Deine fünf Pulszonen beginnen bei 50, 60, 70, 80 und 90 Prozent des Maximalpulses. Ohne eigene Angabe gilt die Formel 208 minus 0,7 mal Alter nach Tanaka oder der höhere Puls, den du in einem Training sicher erreicht hast. Dein üblicher Bereich bei Vitalwerten entsteht ab fünf Nächten aus deinen letzten 60 Tagen.\n\nIn den Verläufen zeigt der übliche Bereich, wo auch andere Werte wie Schritte oder Belastung in den 60 Tagen davor meistens lagen.",
              own: "Die Breite der üblichen Bereiche."),
        periodTopic
    ]

    private static let periodTopic = Topic(id: "Zyklus", symbol: "calendar", color: Theme.food, short: "Spanne aus deinen letzten Zyklen",
        text: "Blutungstage mit höchstens zwei leeren Tagen dazwischen gehören zu einer Periode, und ihr erster Tag beginnt einen neuen Zyklus, wenn der letzte Beginn mindestens 15 Tage zurückliegt. Gezählt werden die letzten sechs abgeschlossenen Zyklen, ohne die über 60 Tage, die aus oder vor einer Pause, die älter als ein Jahr und die so viel länger als die übrigen, dass wohl ein Eintrag fehlt. Ab drei gezählten Zyklen reicht die Spanne für die nächste Periode vom kürzesten bis zum längsten und hat rund um die Mitte (Median) mindestens ein paar Tage Breite. Schwanken die Zyklen um mehr als neun Tage, ist die letzte Periode sehr lange her oder steht in Apple Health eine Pause, gibt es keine Schätzung.",
        own: "Die Mindestbreite der Spanne, die Grenzen 15 und 60 Tage und die Einteilung in Hälften.")

    /// Direkt aus dem Zykluskalender erreichbar.
    static func zyklus() -> some View { RechnungThema(topic: periodTopic) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text.ganz("Alles entsteht auf deinem iPhone. Wo die Forschung eine Formel hergibt, benutzt Lichtstand sie. Was wir selbst festgelegt haben, steht bei jedem Thema dabei.")
                    .font(.subheadline).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true).padding(.bottom, Theme.Space.m)
                ForEach(Self.topics) { topic in
                    NavigationLink { RechnungThema(topic: topic) } label: { row(topic) }.buttonStyle(.card)
                }
            }
            .padding(Theme.Space.l)
        }
        .unterLeisteAusblenden().pageBackground()
        .navigationTitle("Wie wird gerechnet?").navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ topic: Topic) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: topic.symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(topic.color)
                .frame(width: 42, height: 42).background(topic.color.opacity(0.16), in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(topic.id).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(topic.short).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.right").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
        }
        .glassCard(padding: 14, radius: 22).accessibilityElement(children: .combine)
    }
}

/// Ein Thema in Ruhe: Anteile als Balken, Erklärung in Absätzen, eigene Festlegungen getrennt.
private struct RechnungThema: View {
    let topic: Topic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                IconRing(topic.symbol, color: topic.color).frame(width: 96, height: 96).frame(maxWidth: .infinity)
                PageTitle(topic.id, subtitle: topic.short, alignment: .center)
                if !topic.shares.isEmpty { shares }
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    ForEach(topic.text.components(separatedBy: "\n\n"), id: \.self) { Text.ganz($0) }
                }
                .font(.body).lineSpacing(5).foregroundStyle(Theme.text.opacity(0.92)).padding(.horizontal, Theme.Space.xs)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Label(ganz: "Eigene Festlegung", systemImage: "pencil").labelStyle(ZeichenUeberText()).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Text.ganz(topic.own).font(.subheadline).foregroundStyle(Theme.textSoft)
                }
                .glassCard()
                if topic.showsFoodSources { foodSources }
            }
            .fixedSize(horizontal: false, vertical: true).padding(Theme.Space.l)
        }
        .unterLeisteAusblenden().pageBackground(topic.color)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Die Arbeiten hinter dem Essen-Score, antippbar.
    private var foodSources: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text.ganz("Quellen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            ForEach(FoodSource.all, id: \.source.id) { entry in
                if let url = URL(string: entry.source.address) {
                    Link(destination: url) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text.ganz(entry.source.name).font(.subheadline.weight(.semibold))
                            Text.ganz(entry.factors.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.textSoft)
                        }
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).tapArea()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }

    private var shares: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text.ganz("So setzt sich der Wert zusammen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
            ForEach(topic.shares, id: \.name) { share in
                VStack(spacing: 6) {
                    ValueLine(share.name, "\(share.percent) %").font(.subheadline.weight(.medium))
                    LevelBar(value: Double(share.percent) / 100, color: topic.color, height: 7)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard()
    }
}

/// Fremde Daten und ihre Bedingungen.
struct QuellenView: View {
    var body: some View {
        Form {
            source("Apple Health", "Schlaf, Puls, Aktivität, Trainings und Körperwerte. Lichtstand liest und schreibt nur, was du in Apple Health erlaubst.", links: [])
            source("Open-Meteo", "Wetterdaten von Open-Meteo.com, Lizenz CC BY 4.0. Übertragen wird nur dein auf etwa einen Kilometer gerundeter Standort. Den Ortsnamen liefert Apple.",
                   links: [("Open-Meteo.com", "https://open-meteo.com/"), ("Lizenz CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/deed.de")])
            source("Open Food Facts", "Lebensmittel und Nährwerte von den Beitragenden zu Open Food Facts. Die Datenbank steht unter der Open Database License (ODbL). Übertragen werden nur Suchbegriff oder Strichcode. Angaben können Fehler enthalten.",
                   links: [("Open Food Facts", "https://world.openfoodfacts.org/"), ("Lizenz ODbL 1.0", "https://opendatacommons.org/licenses/odbl/1-0/")])
            if ServerZugang.shared.isConfigured {
                source("Claude von Anthropic", "Nur mit deiner Zustimmung, über unseren Server. Claude bekommt deine Fragen, eine Übersicht deines heutigen Tages, die zuletzt geöffnete Seite, Alter und Geschlecht und die Werte, die der Assistent dafür nachliest, beim Schätzen von Essen deine Beschreibung oder dein verkleinertes Foto und im Gespräch Fotos, die du anhängst. Unser Server speichert keine Inhalte.", links: [("Datenschutz bei Anthropic", "https://www.anthropic.com/legal/privacy")])
            }
            if ServerZugang.shared.showsAccount {
                source("Mit Apple anmelden", "Nur, wenn du dich anmeldest. Unser Server bekommt von Apple eine Kennung, keinen Namen und keine E-Mail-Adresse. Deinen Vornamen behält dein iPhone.",
                       links: [("Datenschutz bei Apple", "https://www.apple.com/legal/privacy/data/de/sign-in-with-apple/")])
            }
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Datenquellen").navigationBarTitleDisplayMode(.inline)
    }

    private func source(_ title: String, _ text: String, links: [(name: String, address: String)]) -> some View {
        Section(ganz: title) {
            Text.ganz(text).foregroundStyle(Theme.text)
            ForEach(links, id: \.address) { link in
                if let url = URL(string: link.address) { Link(destination: url) { Text.ganz(link.name) } }
            }
        }
        .listRowBackground(Theme.card)
    }
}
