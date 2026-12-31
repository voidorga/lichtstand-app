#!/usr/bin/env bash
# Schnelle Prüfungen ohne Xcode. Läuft unter Linux und macOS.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0
report() { echo "FEHLER: $1"; echo "$2" | sed 's/^/  /'; fail=1; }
src=(App Watch Widgets WatchWidgets WidgetsGemeinsam WidgetsAnsichten KomplikationAnsichten KraftKnoepfe Packages/LichtstandKit/Sources)

hits=$(grep -rnE 'Color\((red|hue|white|hex|\.sRGB)|#colorLiteral|\.foregroundStyle\(\.(red|green|blue|orange|yellow|purple|pink|mint|teal|cyan|indigo)\)' "${src[@]}" --include='*.swift' | grep -v 'LichtstandUI/Theme.swift')
[ -n "$hits" ] && report "Farbe außerhalb von Theme.swift. Lösung: Farbton aus Theme benutzen." "$hits"

hits=$(grep -rnE 'RoundedRectangle\([^)]*\)\.strokeBorder\(Theme\.(line|nightLine), *lineWidth: *1\)' App --include='*.swift')
[ -n "$hits" ] && report "Eigene Kartenlinie, rundherum gleich hell. Lösung: glassCard, rowCard oder glassRim(radius:), dort kommt das Licht von oben." "$hits"

hits=$(grep -rnEi 'TODO|FIXME|coming soon|bald verfügbar|demnächst|lorem ipsum|Button\([^)]*\) *\{ *\}|action: *\{ *\}' "${src[@]}" --include='*.swift')
[ -n "$hits" ] && report "Unfertige Stelle. Lösung: fertig bauen oder aus der Oberfläche nehmen." "$hits"

hits=$(grep -rniE '\bbevel\b|\bwhoop\b|\boura\b' "${src[@]}" --include='*.swift')
[ -n "$hits" ] && report "Fremder Markenname im Code. Lösung: eigene Bezeichnung." "$hits"

# Es gelten nur echte Daten oder keine. Beispieldaten kennen nur Bedientests und Bilder, eingeschaltet werden sie allein in AppModel.start.
hits=$(find "${src[@]}" -name '*.swift' -print0 | xargs -0 perl Scripts/nur-debug.pl 2>&1)
[ -n "$hits" ] && report "Beispieldaten in der ausgelieferten App. Lösung: Ohne Werte den leeren Zustand zeigen. Was nur ein Bedientest braucht, gehört in #if DEBUG." "$hits"

hits=$(grep -rnE '"[^"]*\bCoach\b[^"]*"' App Watch Widgets* --include='*.swift')
[ -n "$hits" ] && report "„Coach“ in der Oberfläche. Lösung: „Assistent“ schreiben, zwei Wörter für dasselbe verwirren." "$hits"

# Die Person kennt nur „Lichtstand Intelligence“ und „Lichtstand MCP“. Claude steht noch da, wo sie zustimmt oder ihre eigene App gemeint ist.
hits=$(find "${src[@]}" \( -name '*.swift' -o -name '*.plist' \) -print0 | xargs -0 perl Scripts/ki-namen.pl 2>&1)
[ -n "$hits" ] && report "„Claude“ oder „eigene KI“ in der Oberfläche, oder ein Satz der Zustimmung fehlt. Lösung: „Lichtstand Intelligence“ oder „der Assistent“ schreiben, für verbundene KIs „Lichtstand MCP“. Geht es um Zustimmung, Datenschutz oder die eigene App der Person, den Satz mit Grund in Scripts/ki-namen.pl eintragen." "$hits"

hits=$(grep -rnE '"[^"]*Anthropic (kann|löscht|speichert|behält)' App Packages/LichtstandKit/Sources --include='*.swift' | grep -v '/SharedWithClaude.swift:')
[ -n "$hits" ] && report "Eigener Satz zur Speicherfrist bei Anthropic. Lösung: SharedWithClaude.deletion oder deletionInFull, zwei Fassungen widersprechen sich." "$hits"

hits=$(grep -rnE '(^|[^A-Za-z])TextField\(' App --include='*.swift' | grep -vE 'TextField\(leise:')
[ -n "$hits" ] && report "Platzhalter zu blass. Lösung: TextField(leise: …) benutzen." "$hits"

# Die Umbruchwache misst nur. Ob gezeichneter Text trennt oder mit „…“ endet, entscheidet allein die Einstellung direkt am Text.
# Deshalb überall `Text.ganz`, außer der Text ist sicher einzeilig: „… mit 49 bis 69 % Belastung…“ stand so in einem Blatt. Uhr und Widgets zeichnen genauso.
hits=$(find App Watch WatchWidgets KomplikationAnsichten Widgets WidgetsAnsichten WidgetsGemeinsam KraftKnoepfe Packages/LichtstandKit/Sources/LichtstandUI -name '*.swift' ! -name Umbruchwache.swift -print0 | xargs -0 perl Scripts/mehrzeilig.pl 2>&1)
[ -n "$hits" ] && report "Text mit Silbentrennung, er kann mit „…“ enden. Lösung: Text.ganz(…), Label(ganz: …, systemImage: …), Button(ganz: …) oder Toggle(ganz: …) benutzen, sonst den Titel als Text.ganz in label: { … }. Ist er sicher einzeilig: .lineLimit(1) direkt anhängen." "$hits"
# Ohne die Meldung bliebe es bei Trennstellen in jeder Schriftgröße, „umgerech-/net“ stand so in normaler Schrift da.
for file in App/LichtstandApp.swift Watch/LichtstandWatchApp.swift; do
  grep -q 'RootView()\.schriftgradMelden()' "$file" || report "Die App meldet ihre Schriftgröße nicht. Lösung: RootView().schriftgradMelden()." "$file"
done
# `Text.ganz` setzt schon einen Namen für VoiceOver und Bedientests. Welcher von zweien gilt, sagt SwiftUI nicht.
hits=$(find App Watch WatchWidgets KomplikationAnsichten Widgets WidgetsAnsichten WidgetsGemeinsam KraftKnoepfe Packages/LichtstandKit/Sources/LichtstandUI -name '*.swift' -print0 | xargs -0 perl Scripts/mehrzeilig.pl --namen 2>&1)
[ -n "$hits" ] && report "Zwei Vorlese-Namen am selben Text. Lösung: Text.ganz(…, spoken: …) statt .accessibilityLabel(…) dahinter." "$hits"
# Der Grund bringt die Umbruchwache mit, ohne ihn meldet sich auf einer Seite niemand.
grep -q '\.umbruchwache()' Packages/LichtstandKit/Sources/LichtstandUI/Flaechen.swift && grep -q '\.umbruchwache()' App/Bereiche/Assistent/AntwortBausteine.swift \
  || report "Seitengrund oder Textblatt ohne Umbruchwache. Lösung: .umbruchwache() in pageBackground und Textblatt anhängen." "Flaechen.swift, AntwortBausteine.swift"
# `Text.ganz` trennt nicht. Ein Wort, das in größter Schrift breiter als die Zeile ist, bricht dort ohne Trennstrich mitten durch.
# „Lichtstand“ passt mit seinen schmalen Buchstaben. Die englischen Wörter stehen in Quellen und Namen, nicht in der Oberfläche.
# Ausgenommen sind Listen, in denen nur gesucht wird, auch die Namen aus Befunden, Anfragen an den Server und Beispiele, die nur beim Entwickeln vorkommen.
hits=$(find App Watch WatchWidgets KomplikationAnsichten Widgets WidgetsAnsichten WidgetsGemeinsam KraftKnoepfe Packages/LichtstandKit/Sources/Lichtstand{Kit,Aktionen,UI} -name '*.swift' | grep -vE '/(Lebensmittelgruppen|Lebensmittelnamen|Einnahme|Fragen|HarmloseWoerter|Uebungssuche|ServerCall|ServerClient|FoodSearch|Abgleich|CoachDienste|Probefoto|Pruefansicht|KalenderEchtprobe|Befundnamen|Probebefund|Trennstellen|Umbruchwache|[A-Za-z]*Beispiel|[A-Za-z]*Kanarie|Nachgestellte[A-Za-z]*)\.swift$' | tr '\n' '\0' | xargs -0 perl -CSD -Mutf8 -ne '
  BEGIN { open(my $f, "<:utf8", "Packages/LichtstandKit/Sources/LichtstandKit/Daten/Trennstellen.swift") or die; while (<$f>) { while (/(\p{L}+(?:\|\p{L}+)+)/g) { my $w = $1; $w =~ s/\|//g; $known{$w} = $known{ucfirst $w} = 1 } } }
  next if m{^\s*//} or /CFBundle|timeIntervalSince/; s/\\(\((?:[^()]++|(?1))*\))/ /g; s/\\n/ /g;
  while (/"((?:[^"\\]|\\.)*)"/g) { my $s = $1; next unless $s =~ / / or $s =~ /^\p{Lu}/; while ($s =~ /(\p{L}{10,})/g) { print "$ARGV: $1\n" unless $known{$1} or $1 =~ /^(?:[Ll]ichtstand|LSAppGroup|healthspan|epigenetic|understand|remembered|Enterprise|Connections?)$/ } }' | sort -u)
[ -n "$hits" ] && report "Langes Wort ohne Trennstelle, in größter Schrift bricht es mitten durch. Lösung: in LineBreaks.longWords (Trennstellen.swift) mit „|“ an der Trennstelle eintragen." "$hits"

# Neben einem Zeichen passen in größter Schrift auf dem kleinen iPhone nur acht Buchstaben in eine Zeile.
hits=$(perl -0777 -ne '
  if ($ARGV =~ m{/Verbinden/|/(?:Hinausliste|ClaudeEinrichtung|RechercheKarte|PlanVorschlag|Aktionszeile)\.swift}) {
    while (/HStack(?:\([^\n{]*\))? \{\s*Image\(systemName/g) { my $n = 1 + (substr($_, 0, $-[0]) =~ tr/\n//); print "$ARGV:$n: Zeichen vor dem Text\n" } }
  while (/HStack(?:\([^\n{]*\))? \{\s*(?:ProgressView|FarbSymbol)\b/g) { my $n = 1 + (substr($_, 0, $-[0]) =~ tr/\n//); print "$ARGV:$n: Zeichen vor dem Text\n" }
  while (/\bLabel(?: \{[^\n]*Text\.ganz\(|\(ganz:)(?:[^\n]*\n){1,4}/g) { my $s = $&; my $n = 1 + (substr($_, 0, $-[0]) =~ tr/\n//); pos($_) = $-[0] + 6;
    my $line = substr($_, rindex($_, "\n", $-[0]) + 1, 200);
    print "$ARGV:$n: Label\n" unless "$line$s" =~ /ZeichenUeberText|isAccessibilitySize|isLarge/ }' $(find App -name '*.swift'))
[ -n "$hits" ] && report "Zeichen neben dem Text, in größter Schrift bleibt dort zu wenig Platz. Lösung: ZeichenReihe { Image(…) } content: { … }, beim Label .labelStyle(ZeichenUeberText())." "$hits"
# Ein Stapel in einer Listenzeile teilte die Höhe falsch auf, der Name eines Lebensmittels endete mit „…“, obwohl Platz war.
hits=$(grep -rnF 'Text.ganz(food.name)' App --include='*.swift')
[ -n "$hits" ] && report "Name eines Lebensmittels von Hand gesetzt, in größter Schrift endet er mit „…“. Lösung: LebensmittelName(name:note:) benutzen." "$hits"
# Neben „…“ fehlte dem Namen in größter Schrift die Breite, „Radieschen“ brach vor dem letzten Buchstaben.
hits=$(grep -rnF 'systemName: "ellipsis"' App/Bereiche/Tagebuch --include='*.swift' | grep -v '^App/Bereiche/Tagebuch/EssenZutaten\.swift:')
[ -n "$hits" ] && report "Menü „…“ von Hand neben einen Eintrag gesetzt. Lösung: AktionsReihe(name:) { … } actions: { … } benutzen." "$hits"
# Der Titel eines Hinweises ist fett und trennt nicht, in größter Schrift passen elf Buchstaben in eine Zeile.
hits=$(perl -CSD -Mutf8 -ne 'while (/(?:\.tell|HinweisFenster\.show)\(.*title: "([^"]*)"/g) { my $s = $1; print "$ARGV:$.: $s\n" if $s =~ /\p{L}{12,}/ } close ARGV if eof' $(find App -name '*.swift'))
[ -n "$hits" ] && report "Wort im Titel eines Hinweises zu lang, es bricht in größter Schrift mitten durch. Lösung: kürzer, etwa „Nicht gelöscht“." "$hits"

# Während der Suche blendet iOS die obere Leiste aus, dann fehlt „Fertig“ und das Blatt lässt sich nicht schließen.
hits=$(grep -rlF '.searchable(' App --include='*.swift' | xargs grep -lE 'placement: \.(confirmation|cancellation)Action' | xargs -r grep -LF '.searchPresentationToolbarBehavior(.avoidHidingContent)')
[ -n "$hits" ] && report "Suchfeld in einem Blatt mit Knopf in der oberen Leiste, beim Suchen verschwindet er. Lösung: .searchPresentationToolbarBehavior(.avoidHidingContent) hinter .searchable." "$hits"

# Apple verlangt bei WeatherKit das Zeichen „ Weather“ und den Verweis auf die Rechtsseite, beides steht in WetterQuelle.
hits=$(grep -rnE '\.temperature\b' App --include='*.swift' | grep -vE '^App/(Kern/WeatherService|Bereiche/Heute/Wetter)\.swift:')
[ -n "$hits" ] && report "Temperatur ohne Weg zur Quelle. Lösung: WetterKapsel oder WetterKopf benutzen, ein Tipp darauf öffnet das WetterBlatt mit WetterQuelle." "$hits"
hits=""
while IFS='|' read -r path part; do grep -qsF -- "$part" "$path" || hits+="$path: $part"$'\n'; done <<'EOF'
App/Kern/WeatherService.swift|static let mark = "\u{F8FF} Weather"
App/Kern/WeatherService.swift|https://weatherkit.apple.com/legal-attribution.html
App/Kern/WeatherService.swift|answer.legalPageURL
App/Bereiche/Heute/Wetter.swift|WetterQuelle()
App/Bereiche/Heute/Wetter.swift|Link(destination: source.legalPage)
App/Bereiche/Heute/Wetter.swift|Text.ganz(WeatherService.mark, spoken: "Apple Weather")
App/Bereiche/Heute/Wetter.swift|.sheet(isPresented: $isOpen) { WetterBlatt() }
App/Bereiche/Einstellungen/AppearanceView.swift|WetterQuelle(
App/Bereiche/Einstellungen/RechnungView.swift|\(WeatherService.mark)
App/Bereiche/Einstellungen/RechnungView.swift|WeatherService.shared.source.legalPage
App/Lichtstand.entitlements|com.apple.developer.weatherkit
EOF
[ -n "$hits" ] && report "Nennung von Apple Weather oder die Berechtigung dafür fehlt. Lösung: WetterQuelle, WeatherService.mark und com.apple.developer.weatherkit wieder einsetzen, das verlangt Apple." "${hits%$'\n'}"
hits=$(grep -rniE 'open[-_ ]?meteo' "${src[@]}" UITests Packages/LichtstandKit/Tests Config project.yml docs)
[ -n "$hits" ] && report "Alter Wetterdienst. Lösung: Das Wetter kommt nur von Apple (WeatherKit), siehe App/Kern/WeatherService.swift." "$hits"

# iOS zeichnet ein niedriges Blatt auf rund 0,957 verkleinert, 44 Punkt sind dort nur noch 42.
hits=$(grep -rn 'presentationDetents(' App --include='*.swift')
[ -n "$hits" ] && report "Blatt mit eigener Höhe ohne größere Tippflächen. Lösung: .blattHoehe([…]) benutzen." "$hits"
hits=$(grep -rnE '[hH]eight: 44(, alignment: [^)]*)?\)\.contentShape\(\.rect\)' App Packages/LichtstandKit/Sources/LichtstandUI --include='*.swift')
[ -n "$hits" ] && report "Feste Tippfläche, in einem niedrigen Blatt ist sie zu klein. Lösung: .tapArea() oder .tapSquare() im Knopf." "$hits"
# `.tap` nimmt nur an, was gezeichnet ist: Ein bloßer Rahmen um den Text macht Platz, reagiert aber nicht.
hits=$(perl -0777 -ne '
  while (/\.frame\([^()]*minHeight: \d+[^()]*\)\s*\}\s*\.buttonStyle\((?:\.tap\b|TapButtonStyle\()/g) { print "$ARGV:", 1 + (substr($_, 0, $-[0]) =~ tr/\n//), ": $&\n" =~ s/\s*\n\s*(?=.)/ /gr }' $(find App Packages/LichtstandKit/Sources/LichtstandUI -name '*.swift'))
[ -n "$hits" ] && report "Knopf mit .tap, bei dem nur der Text reagiert. Lösung: .tapArea() statt .frame(minHeight: …)." "$hits"

# In einem gezeichneten Kasten reagiert von allein nur die Textzeile. Zwei Punkt daneben öffnet sich keine Tastatur.
hits=$(perl -0777 -ne '
  while (/TextField\(leise:[^\n]*(?:\n\s+(?:\.|\/\/)[^\n]*)*/g) { my $s = $&; my $n = 1 + (substr($_, 0, $-[0]) =~ tr/\n//);
    print "$ARGV:$n: ", substr($s, 0, 90) =~ s/\n.*//sr, "\n" if $s =~ /\.(?:background|glassCard|frame\([^)]*minHeight)/ and $s !~ /tipp(?:Kasten|Zeile)|onTapGesture/ }' $(find App -name '*.swift'))
[ -n "$hits" ] && report "Eingabefeld in einem Kasten, dessen Rand nicht reagiert. Lösung: nach Rahmen und Hintergrund .tippKasten(\$fokus) oder .tippKasten() anhängen, in einer Formularzeile .tippZeile()." "$hits"

# Gesperrt zeichnet iOS die mintgrüne Schrift weiß, die Zeile sieht dann bedienbar aus.
hits=$(grep -rnE '\.disabled\(.*\.formularZeile\(\)|\.formularZeile\(\).*\.disabled\(' App --include='*.swift')
more=$(perl -ne 'push @l, $_; if (/^\s+\.disabled\(/) { my $s = join "", @l[($#l > 5 ? $#l - 5 : 0) .. $#l]; print "$ARGV:$.: $_" if $s =~ /^\s*Button\b/m and $s !~ /FarbLabel|foregroundStyle|buttonStyle|ToolbarItem/ } if (eof) { @l = (); close ARGV }' $(grep -rlE 'lichtForm\(|formularZeile\(' App --include='*.swift'))
[ -n "$more" ] && hits="${hits:+$hits
}$more"
[ -n "$hits" ] && report "Gesperrte Formularzeile sieht bedienbar aus. Lösung: .formularZeile(isLocked: …) benutzen." "$hits"

# „11:35“ und „Uhr“ standen in großer Schrift in zwei Zeilen. Antworttexte klebt `AntwortText` selbst zusammen.
hits=$(grep -rnE 'Format\.time\([^"]*\)( |\\u\{A0\})Uhr' App --include='*.swift' | grep -vE '^App/Bereiche/Assistent/(RegelCoach|FreieAntwort|CoachKontext)\.swift:')
[ -n "$hits" ] && report "Uhrzeit ohne festes Leerzeichen. Lösung: Format.clock(…) benutzen." "$hits"
# Eine Animation ohne Ende hält jeden Bedientest 60 Sekunden je Schritt auf und kostet Akku.
hits=$(grep -rn 'repeatForever' App Packages/LichtstandKit/Sources Widgets WidgetsAnsichten Watch WatchWidgets --include='*.swift')
[ -n "$hits" ] && report "Animation ohne Ende. Lösung: ProgressView oder eine Animation, die endet." "$hits"
# `FileWrapper(url:)` bringt den Namen aus dem Speicher mit: Im Export hieß das Profilbild deshalb anders als angekündigt.
hits=$(grep -rnE 'FileWrapper\(url:' App --include='*.swift' | grep -vE '^App/Bereiche/Einstellungen/DatenExport\.swift:[0-9]+:        let file = try FileWrapper\(url: url\)$')
[ -n "$hits" ] && report "Datei im Export unter fremdem Namen. Lösung: JSONDokument.file(_:as:) benutzen, das setzt den Namen." "$hits"

# „Ohne Glas“ und „Transparenz reduzieren“ gelten für die ganze App. Wer daneben selbst Glas zeichnet oder iOS selbst fragt, bleibt beim Umschalten stehen. Die Uhr hat eigene Bausteine.
hits=$(grep -rnE '\.glassEffect\(|\.buttonStyle\(\.glass|GlassProminentButtonStyle|GlassButtonStyle|accessibilityReduceTransparency' App Packages/LichtstandKit/Sources --include='*.swift' \
  | grep -vE '^Packages/LichtstandKit/Sources/LichtstandUI/Flaechen\.swift:[0-9]+: +(content\.glassEffect\(glass\.isOn \? effect : \.identity, in: shape\)|if glass\.isOn \{ content\.buttonStyle\(\.glass\) \} else )|^Packages/LichtstandKit/Sources/LichtstandUI/Glaslicht\.swift:[0-9]+: +@Environment|^App/Kern/Seitenmuster\.swift:[0-9]+: +@Environment')
[ -n "$hits" ] && report "Glas am Schalter unter Appearance vorbei. Lösung: glassSurface(in:solid:) statt glassEffect, glassButton() statt buttonStyle(.glass), „@ActiveGlass private var glass“ und glass.isOn statt accessibilityReduceTransparency." "$hits"

# Das Motiv hinter den Tagesseiten liegt unter einer rollenden Seite. Als `Canvas` zeichnete SwiftUI es beim Rollen manchmal bei jedem Schritt neu.
hits=$(grep -nE 'Canvas *(\(|\{)|GraphicsContext' App/Kern/Seitenmuster.swift App/Kern/Musterpinsel.swift)
[ -n "$hits" ] && report "Motiv als Canvas, das ruckelt beim Rollen. Lösung: in PatternBlock.image() mit PatternBrush malen." "$hits"

# Ein lebendiges Diagramm baut SwiftUI beim Rollen manchmal bei jedem Bild neu auf, auf den Tagesseiten und bei Fitness stehen mehrere untereinander.
hits=$(grep -rnE '(\.|[^A-Za-z.])scrub\(' App/Bereiche/Heute App/Bereiche/Training --include='*.swift' | grep -vE 'asPicture: true|///')
[ -n "$hits" ] && report "Lebendiges Diagramm auf einer Tagesseite oder bei Fitness, das ruckelt beim Rollen. Lösung in einer Zeile: .scrub(…, asPicture: true) und die Beschreibung dahinter, mit chartSummary oder accessibilityElement(children: .ignore). Die Seite braucht reportsRolling, TrainingSeite und AuswertungSeite haben es." "$hits"

# Nach einem schließenden Anführungszeichen bricht iOS vor einer Klammer nicht um. Beides zusammen gilt als ein Wort und wird mitten darin getrennt.
hits=$(grep -rnF '“ (' App/Bereiche/Verbinden App/Bereiche/Assistent/{Hinausliste,ClaudeEinrichtung}.swift --include='*.swift')
[ -n "$hits" ] && report "Klammer direkt hinter „…“, das bricht falsch um. Lösung: „…“ oder „…“ schreiben oder ein Wort dazwischensetzen." "$hits"

# Ohne Grund und Abstand liegt ein fester Knopf mitten auf dem Text dahinter. `safeAreaBar` von iOS hat selbst einen. Die Fußzeile der Weckerstellen und die Pausenleiste bringen ihren eigenen Grund mit.
hits=$(grep -rnE 'safeAreaInset\(edge: *\.bottom' App --include='*.swift' | grep -vE '^App/Bereiche/(Assistent/AntwortBausteine|Wecker/WeckerStellenSheet|Training/KraftView)\.swift:')
[ -n "$hits" ] && report "Leiste am unteren Rand ohne Grund. Lösung: .untenFest { … } benutzen, für den Hauptknopf eines Formulars .hauptknopf(…), für ein Blatt mit Text Textblatt." "$hits"

# Übergebene Handlungen dürfen fehlen. Mit eigenem Rand bliebe von der leeren Leiste ein dunkler Block mitten auf der Karte.
hits=$(perl -0777 -ne 'while (/\.untenFest(?:\([^\n]*\))? \{\s*(?:[A-Z]\w*\([^\n]*content: \w+\)|[A-Z]\w*(?:\([^\n]*\))? \{\s*\w+\(\)|\w+\(\))/g) { my $n = 1 + (substr($_, 0, $-[0]) =~ tr/\n//); print "$ARGV:$n\n" }' $(find App -name '*.swift'))
[ -n "$hits" ] && report "Leiste am unteren Rand mit übergebenen Handlungen, ohne Handlung bleibt ein dunkler Block stehen. Lösung: .untenFest(actions(), margins: …) { … } benutzen, dort steht dann gar nichts." "$hits"

# Blätter und Formulare haben überall denselben Kopf, Hauptknopf und dieselben Überschriften. Je Datei steht hier, wie viele alte Stellen es noch gibt. Umgestellt
# werden sie in Issue #64. Die Zahl muss genau stimmen, sonst wäre nach dem Umstellen wieder Platz für eine alte Stelle.
alter_stil='
Koerper/KoerperwertEintrag.swift 2 #64
Labor/LaborEintragView.swift 8 #64
Tagebuch/ErnaehrungBlaetter.swift 4 #64
Tagebuch/ErnaehrungKarten.swift 3 #64
Tagebuch/EssenBarcode.swift 1 #64
Tagebuch/EssenEintragenView.swift 3 #64
Tagebuch/EssenGericht.swift 2 #64
Tagebuch/EssenMenge.swift 4 #64
Tagebuch/EssenSchaetzung.swift 5 #64
Training/KraftView.swift 2 #64
Training/PlanViews.swift 2 #64
Training/PlanWoche.swift 2 #64
'
if hits=$(find App -name '*.swift' | sort | xargs perl Scripts/blattstil.pl); then
  compared=$(awk -F: '
    NR == FNR { split($0, part, " "); if (part[2]) allowed["App/Bereiche/" part[1]] = part[2]; next }
    { found[$1]++; lines[$1] = lines[$1] "mehr " $0 "\n" }
    END { for (file in found) if (found[file] > allowed[file] + 0) printf "%s", lines[file]
          for (file in allowed) if (found[file] + 0 < allowed[file]) print "weniger " file ": " found[file] + 0 " statt " allowed[file] }' <(echo "$alter_stil") <(echo "$hits" | grep .) | sort -V)
  hits=$(sed -n 's/^mehr //p' <<< "$compared")
  [ -n "$hits" ] && report "Blatt oder Formular im eigenen Stil. Lösung: kleines Blatt CompactSheet, ganze Seite von unten RisingPage (beide bringen das X mit), sonst Button(…, systemImage: \"xmark\"), Hauptknopf mit .hauptknopf(…), Überschrift mit Section(ganz: …) oder header: { FormTitel(…) }." "$hits"
  hits=$(sed -n 's/^weniger //p' <<< "$compared")
  [ -n "$hits" ] && report "Weniger alte Stellen als erlaubt. Lösung: Zahl in der Liste alter_stil in Scripts/pruefe.sh senken, bei 0 die Zeile streichen." "$hits"
else
  report "Scripts/blattstil.pl läuft nicht durch, Blätter und Formulare sind ungeprüft. Lösung: Skript reparieren." "$hits"
fi

# Auf der Uhr liefe Text sonst unter die Uhrzeit. Eine Liste mit eigenem Titel blendet watchOS selbst aus.
hits=$(grep -rnE '\bScrollView\b' Watch --include='*.swift' | grep -vE '^Watch/Seiten/WatchBausteine\.swift:')
[ -n "$hits" ] && report "Rollende Seite auf der Uhr, ihr Text läuft unter die Uhrzeit. Lösung: UhrRollseite { … } benutzen." "$hits"
# Den Titel setzt watchOS unter die Uhrzeit oder groß über den Inhalt. Und im Prüfbild kommt isLuminanceReduced in einem NavigationStack nicht an.
hits=$(grep -rnE '\.navigationTitle\(' Watch/Training --include='*.swift')
[ -n "$hits" ] && report "Titel von watchOS auf einer Trainingsseite, er läge auf dem Inhalt. Lösung: UhrSeite(head: …) oder UhrKopf benutzen." "$hits"
hits=$(grep -rnE 'isLuminanceReduced' Watch --include='*.swift' | grep -vE '^Watch/Seiten/WatchBausteine\.swift:[0-9]+:(///|    @Environment\(\\\.isLuminanceReduced\) private var isReduced$)')
[ -n "$hits" ] && report "Handgelenk unten an IsDimmed vorbei gelesen, das Prüfbild zeigte Always-On dann nicht. Lösung: @IsDimmed private var isDimmed." "$hits"
hits=$(Scripts/bilder-test.sh)
[ $? != 0 ] && report "Die Prüfung der Uhr-Bilder prüft falsch. Lösung: uhrkopf.py, textwache.py, absturz.py oder Beispiele in Scripts/bilder-test.sh anpassen." "$hits"

# Fest in der Mitte verdeckte der Durchschnitt die Kurve.
hits=$(grep -rnE 'Text(\.ganz)?\("Ø' App --include='*.swift' | grep -v '^App/Bereiche/Heute/Durchschnittsmarke\.swift:')
[ -n "$hits" ] && report "Durchschnitt als eigene Beschriftung im Diagramm, sie verdeckt die Kurve. Lösung: MeanMeasure.place und .meanCapsule(…) benutzen." "$hits"

# `SchalterStil` zeichnet die Beschriftung selbst, `labelsHidden` wirkt dort nicht.
hits=$(grep -rnE 'Toggle\(.*\.labelsHidden\(\)' App --include='*.swift' | grep -vF '.toggleStyle(.switch)')
[ -n "$hits" ] && report "Schalter ohne sichtbare Beschriftung im Stil der App: In größter Schrift steht sie trotzdem da. Lösung: .toggleStyle(.switch) hinter .labelsHidden()." "$hits"

# Jede rollende Seite in App braucht die Maske, sonst scheint ihr Text unter Uhrzeit und Kopfleiste durch. Gesucht wird sie hinter der schließenden Klammer
# und immer vor dem Seitengrund: Danach schnitte sie auch ihn ab, und hinter der Kopfleiste würde es schwarz. Ausnahmen, je mit Grund:
ohne_maske=(
  App/Bereiche/Assistent/AssistentView.swift      # blendet an einer Stelle für alle drei Seiten aus, das prüft die nächste Zeile
  App/Bereiche/Assistent/GespraecheBeispiel.swift # Prüfansicht, nur beim Entwickeln
  App/Bereiche/Training/FotoAufnahme.swift        # „Kein Zugriff auf die Kamera“ rollt unter dem eigenen Kopf mit dem X und reicht nie bis zur Uhrzeit
  App/Bereiche/Zyklus/ZyklusFaelle.swift          # Prüfansicht, nur beim Entwickeln
  App/Kern/Ladeseite.swift                        # Platzhalter, rollt nicht (scrollDisabled)
  App/Kern/EintragMenue.swift                     # Menü hinter dem Plus, liegt unten in eigenem Glas und reicht nie bis zur Uhrzeit
  App/Bereiche/Training/KraftBlaetter.swift       # Reihenfolge: rollt nicht selbst (scrollDisabled), das macht das Blatt mit seiner Maske
  App/Kern/UebersichtProbe.swift                  # Prüfansicht, nur beim Entwickeln
  App/Kern/BausteineProbe.swift                   # Prüfansicht, nur beim Entwickeln
)
[ "$(grep -c 'content\.unterLeisteAusblenden()' App/Bereiche/Assistent/AssistentView.swift)" = 1 ] || report "Dem Gespräch fehlt die Maske unter der Kopfleiste. Lösung: content.unterLeisteAusblenden()." App/Bereiche/Assistent/AssistentView.swift
# Maske und Aufruf gehören zusammen: Ab iOS 27 läge sonst der Übergang von iOS als Fläche mit Kante über dem Grund.
grep -A3 'func unterLeisteAusblenden(' App/Bereiche/Assistent/AntwortBausteine.swift | grep -q '^ *scrollEdgeEffectHidden(true, for: \.top)\.mask {' || report "In unterLeisteAusblenden() fehlt das Abschalten des Übergangs von iOS, ab iOS 27 liegt oben eine Fläche mit Kante. Lösung: scrollEdgeEffectHidden(true, for: .top).mask { … }." App/Bereiche/Assistent/AntwortBausteine.swift
grep -q '^ *\.scrollEdgeEffectStyle(\.soft, for: \.bottom)' App/Kern/RootView.swift || report "Der Tab-Leiste fehlt der weiche Übergang unten, ab iOS 27 läuft der Inhalt dahinter fast ungedämpft durch. Lösung: .scrollEdgeEffectStyle(.soft, for: .bottom) an der TabView." App/Kern/RootView.swift
for path in "${ohne_maske[@]}"; do [ -f "$path" ] || report "Ausnahme für eine Seite, die es nicht mehr gibt. Lösung: aus ohne_maske in Scripts/pruefe.sh streichen." "$path"; done
hits=$(find App -name '*.swift' | sort | grep -vxF "$(printf '%s\n' "${ohne_maske[@]}")" | xargs awk '
    function indent(line) { match(line, /^ */); return RLENGTH }
    function done() { if (start && !masked) print file ":" start ": " head; start = 0 }
    function look(line,  mask, ground, bar) {  # was hinter der Seite steht: zuerst die Maske, dann der Grund
      sub(/\/\/.*/, "", line)
      while (gsub(/\{[^{}]*\}/, " ", line)) {}  # was in Klammern steht, gehört einer anderen Ansicht, etwa in .overlay { … }
      mask = match(line, /unterLeisteAusblenden\(/) ? RSTART : 0
      ground = match(line, /\.(pageBackground|starrySheetBackground|lichtForm|trainingScreen|planGrund|scrollingBackdrop|kopfFlaeche|background)[ ({]|PageLookBackground\(/) ? RSTART : 0
      bar = match(line, /safeAreaBar\(edge: \.top/) ? RSTART : 0
      if (mask && !masked) {
        masked = 1
        if (grounded || (ground && ground < mask)) print file ":" FNR ": Maske hinter dem Seitengrund"
        if (barred || (bar && bar < mask)) print file ":" FNR ": Maske hinter der eigenen Leiste, safeAreaBar(edge: .top) gehört danach"
      }
      if (ground) grounded = 1
      if (bar) barred = 1
    }
    FNR == 1 { done(); file = FILENAME }
    start && ended && indent($0) >= 8 && indent($0) < depth && /^ *}/ { depth = indent($0) }  # die Maske darf auch an der Ansicht darum hängen
    start && ended && !(indent($0) > depth || (indent($0) == depth && substr($0, depth + 1) ~ /^(\.|}|\/\/|#)/)) && !/^#/ { done() }
    start && !ended && indent($0) == depth && substr($0, depth + 1, 1) == "}" { ended = 1 }
    start && ended && FNR == start + 1 && indent($0) > depth && /^ *\./ { chain = indent($0) }  # hinter einer einzeiligen Seite stehen die Zusätze eingerückt
    start && ended && (indent($0) == depth || indent($0) == chain) { look($0) }
    !start && /^ *(return +)?(ScrollView|Form|List)( *\{|\()/ && !/ScrollView\(\.horizontal/ {
      start = FNR; head = $0; sub(/^ */, "", head); depth = indent($0); masked = grounded = barred = chain = 0; ended = /} *$|}\./
      if (ended && match($0, /}\.[^{}]*$|}\.unterLeiste.*$/)) look(substr($0, RSTART))
    }
    END { done() }')
[ -n "$hits" ] && report "Rollende Seite ohne Maske vor dem Seitengrund: Ihr Text scheint unter Uhrzeit und Kopfleiste durch, oder dort wird es schwarz. Lösung: .unterLeisteAusblenden() hinter die schließende Klammer, vor lichtForm(…), pageBackground(…) und jeden anderen Grund. Eine Leiste mit safeAreaBar(edge: .top) kommt danach, dann mit isBelowPills: true." "$hits"

# Die Prüfung darüber erkennt eine Seite nur am Anfang ihrer Zeile.
hits=$(find App -name '*.swift' -print0 | xargs -0 perl -ne 's/"(?:[^"\\]|\\.)*"//g; s{//.*}{}; print "$ARGV:$.\n" if /\S.*?\b(?:ScrollView|Form|List)\b(?!\(\.horizontal)\s*[({]/ && !/^\s*(?:return\s+)?(?:ScrollView|Form|List)\b/; close ARGV if eof')
[ -n "$hits" ] && report "Rollende Seite mitten in der Zeile, dort sieht niemand, ob die Maske fehlt. Lösung: ScrollView, Form oder List in eine eigene Zeile setzen." "$hits"

# iOS zeigt `confirmationDialog` als schmale Sprechblase ohne „Abbrechen“. Das passt nur zu einem kurzen, festen Satz.
hits=$(find App -name '*.swift' -print0 | xargs -0 perl -CSD -Mutf8 -0777 -ne '
  while (/confirmationDialog(\((?:[^()]++|(?1))*\))\s*(\{(?:[^{}]++|(?2))*\})\s*message:\s*(\{(?:[^{}]++|(?3))*\})/g) {
    my ($line, $text) = (1 + (substr($_, 0, $-[0]) =~ tr/\n//), $3); my @words = $text =~ /"([^"]*)"/g;
    print "$ARGV:$line\n" if !@words || $text =~ /\\\(/ || grep { length > 80 } @words }')
[ -n "$hits" ] && report "Lange oder zusammengesetzte Rückfrage als schmale Sprechblase. Lösung: .rueckfrage mit einem Knopf „Abbrechen“ (role: .cancel) und höchstens drei kurzen Sätzen benutzen." "$hits"

# Eine Rückfrage braucht einen Weg zurück, meist „Abbrechen“, einmal „Später nochmal“. Ein reiner Hinweis hat genau einen Knopf „OK“.
hits=$(find App -name '*.swift' -print0 | xargs -0 perl -CSD -Mutf8 -0777 -ne '
  while (/\.rueckfrage(?=\()/g) {
    my ($at, $line) = (pos, 1 + (substr($_, 0, $-[0]) =~ tr/\n//));
    pos = $at;
    my $actions = /\G(\((?:[^()]++|(?1))*\))\s*(\{(?:[^{}]++|(?2))*\})/gc ? $2 : ""; pos = $at;
    my $buttons = () = $actions =~ /\bButton\b/g;
    print "$ARGV:$line\n" unless $actions =~ /Button\("(?!OK")[^"]+", role: \.cancel\)/ || $buttons == 1 && $actions =~ /Button\("OK"/ }')
[ -n "$hits" ] && report "Rückfrage ohne Weg zurück. Lösung: Button(\"Abbrechen\", role: .cancel) { … } ergänzen, ein reiner Hinweis bekommt genau einen Knopf „OK“." "$hits"

hits=$(find App -name '*.swift' ! -path App/Kern/Rueckfrage.swift -print0 | xargs -0 perl -CSD -Mutf8 -0777 -ne '
  while (/\.alert(?=\()/g) { my ($at, $line) = (pos, 1 + (substr($_, 0, $-[0]) =~ tr/\n//));
    my $inner = /\G(\((?:[^()]++|(?1))*\))/gc ? $1 : ""; pos = $at;
    print "$ARGV:$line\n" if $inner !~ /^\(now:/ }')
[ -n "$hits" ] && report "Rückfrage mit der Farbe ihrer Umgebung, „Abbrechen“ wäre mal grün, mal weiß. Lösung: .rueckfrage(…) mit denselben Angaben benutzen." "$hits"

# Das fällt sonst erst beim Bau auf dem Mac auf: `swiftc -parse` lässt es durch. Klammerinhalt zählt nicht, darin stehen auch sonst Kommas.
hits=$(grep -rnE '@(ObservationIgnored|State|Binding|Bindable|FocusState|GestureState|ScaledMetric|Environment|AppStorage|SceneStorage|AccessibilityFocusState)\b.*\bvar ' "${src[@]}" --include='*.swift' \
  | sed -E -e 's#//.*##' -e ':a' -e 's/\([^()]*\)|\[[^][]*\]|<[^<>]*>|"[^"]*"//g' -e 'ta' | grep -E '\bvar [^{;]*,')
[ -n "$hits" ] && report "Zwei Werte hinter einem @State, @ObservationIgnored oder ähnlichem, das übersetzt Swift nicht. Lösung: je Wert eine eigene Zeile." "$hits"

# In einer @Observable-Klasse hängt das Makro selbst ein Attribut an jeden gespeicherten Wert, dort gilt dasselbe ohne sichtbares Attribut.
hits=$(find "${src[@]}" -name '*.swift' -print0 | xargs -0 perl -CSD -Mutf8 -0777 -ne '
  next unless /\@Observable\b/;
  s{"(?:[^"\\\n]|\\.)*"|//[^\n]*}{""}g;
  while (/\@Observable\b[^{]*(\{(?:[^{}]++|(?1))*\})/g) { my ($body, $line) = ($1, 1 + (substr($_, 0, $-[1]) =~ tr/\n//));
    $body = substr($body, 1, -1);
    1 while $body =~ s/(\{[^{}]*\}|\([^()]*\)|\[[^][]*\]|<[^<>\n]*>)/"\n" x ($1 =~ tr#\n##)/e;
    while ($body =~ /^(?!.*\bstatic\b).*\bvar [^\n;]*,/mg) { print "$ARGV:", $line + (substr($body, 0, $-[0]) =~ tr/\n//), "\n" } }')
[ -n "$hits" ] && report "Zwei Werte hinter einem var in einer @Observable-Klasse, das übersetzt Swift nicht. Lösung: je Wert eine eigene Zeile." "$hits"

# Jede gespeicherte Messgröße aus DayRecord braucht eine Stelle, die sie zeigt oder rechnet. Gesucht wird der Zugriff auf einen
# Wert (record.steps, \.steps); gleichnamige enum-Fälle, Trainings (workout., w.) und das Bereinigen mit inRange zählen nicht.
kit=Packages/LichtstandKit/Sources/LichtstandKit
hits=""
for name in $(sed -n '/struct DayRecord/,/init(/p' "$kit/Modelle/Koerperdaten.swift" | grep -v '{ ' | sed -nE 's/^ *public var ([A-Za-z0-9]+):.*/\1/p'); do
  [ "$name" = day ] && continue
  grep -rhE "\.$name([^A-Za-z0-9_]|\$)" App/Bereiche "$kit/Rechnung" --include='*.swift' | grep -vF "$name = inRange(" \
    | grep -oE "(\\\\|[A-Za-z0-9_\$)]+[]?!]*)\.$name([^A-Za-z0-9_]|\$)" | grep -qvE '^(workout|w|[A-Z][A-Za-z]*)[?!]?\.' || hits+="$name"$'\n'
done
[ -n "$hits" ] && report "Messgröße in DayRecord, die niemand benutzt. Lösung: in App/Bereiche zeigen (z. B. TrendMetric) oder in $kit/Rechnung verrechnen, sonst aus DayRecord und HealthRead entfernen." "${hits%$'\n'}"

# App Store Connect lehnt Apps ab, die diese Schnittstellen benutzen und den Grund nicht in PrivacyInfo.xcprivacy nennen.
# Jedes Target braucht den Eintrag selbst, gemeinsamer Code zählt für alle Targets, die ihn enthalten.
hits=""
begruendet() {      # Aufruf: begruendet <Kategorie> <Suchmuster>
  local target dirs
  for target in App Watch Widgets WatchWidgets; do
    dirs=("$target" Packages/LichtstandKit/Sources)
    case $target in App) dirs+=(KraftKnoepfe) ;; Widgets) dirs+=(WidgetsGemeinsam WidgetsAnsichten KraftKnoepfe) ;; WatchWidgets) dirs+=(WidgetsGemeinsam KomplikationAnsichten) ;; esac
    # `asset.creationDate` gehört zur Fotos-App (PHAssetCreationRequest), nicht zu einer Datei.
    [ -n "$(grep -rhE "$2" "${dirs[@]}" --include='*.swift' | grep -vE '^ *asset\.creationDate = date$')" ] || continue
    grep -qs "NSPrivacyAccessedAPICategory$1<" "$target/PrivacyInfo.xcprivacy" || hits+="$target: $1"$'\n'
  done
}
begruendet UserDefaults 'UserDefaults|@AppStorage|@SceneStorage'
begruendet SystemBootTime 'systemUptime|mach_absolute_time'
begruendet FileTimestamp '\.creationDate|\.modificationDate|[cC]ontentModificationDate|fileModificationDate|attributesOfItem'
begruendet DiskSpace 'volumeAvailableCapacity|volumeTotalCapacity|systemFreeSize|systemSize'
begruendet ActiveKeyboards 'activeInputModes'
[ -n "$hits" ] && report "Schnittstelle ohne Begründung für Apple. Lösung: Kategorie und Grund in <Target>/PrivacyInfo.xcprivacy eintragen (Vorlage: App/PrivacyInfo.xcprivacy)." "${hits%$'\n'}"

# Von Hand ergänzt fehlten einem Ordner im Projekt die letzten Zeilen samt Klammer. Xcode öffnet es dann gar nicht, unter Linux fiele das nicht auf.
project=Lichtstand.xcodeproj/project.pbxproj
hits=$(perl -0777 -ne 's/"(?:[^"\\]|\\.)*"//g; s{/\*.*?\*/}{}gs; my @open; my $line = 1; my %pair = ("}" => "{", ")" => "(");
  while (/([{}()\n])/g) { my $c = $1; if ($c eq "\n") { $line++ } elsif (!$pair{$c}) { push @open, [$c, $line] } elsif (!@open or (pop @open)->[0] ne $pair{$c}) { print "Zeile $line: $c passt nicht\n"; exit } }
  print "Zeile $_->[1]: $_->[0] bleibt offen\n" for @open' "$project"
  perl -0777 -ne 'while (/(\w{24}) \/\* ([^*]+) \*\/ = \{\s*isa = PBXFileSystemSynchronizedRootGroup;(.*?)\n\t\t\};/gs) { my ($name, $body) = ($2, $3); print "$name: Ordner ohne path\n" unless $body =~ /\bpath = "?\Q$name\E"?;/ }' "$project")
[ -n "$hits" ] && report "Xcode-Projekt beschädigt. Lösung: den Eintrag in $project vollständig schreiben, Vorlage ist ein Ordner daneben." "$hits"

# Zwei gleichnamige Dateien in einem Modul brechen den Bau mit „multiple producers“, das zeigt sonst erst Xcode.
hits=""
for modul in "App KraftKnoepfe" Watch "Widgets WidgetsGemeinsam WidgetsAnsichten KraftKnoepfe" "WatchWidgets WidgetsGemeinsam KomplikationAnsichten" Packages/LichtstandKit/Sources/*; do
  for name in $(find $modul -name '*.swift' | sed 's|.*/||' | sort | uniq -d); do hits+="$name in $modul"$'\n'; done
done
[ -n "$hits" ] && report "Zwei Dateien mit gleichem Namen im selben Modul. Lösung: eine umbenennen." "${hits%$'\n'}"

# Geschützte Daten: Ihre Namen sind überall verboten, außer in einer festen Liste von Dateien. Eine weitere Datenart ist ein
# weiterer Aufruf. Durchsucht werden alle Swift-Dateien außer Tests, auch in neuen Ordnern. Eine Datei aus der Liste oder ein
# Ordner aus `src`, den es nicht mehr gibt, ist ein Fehler, damit nichts still veraltet.
for path in "${src[@]}" UITests; do [ -d "$path" ] || report "Ordner fehlt. Lösung: src in Scripts/pruefe.sh anpassen." "$path"; done
# In den Einstiegsdateien zählen nur diese Ausdrücke nicht, alles andere darin wird geprüft.
entries='^App/Bereiche/(Einstellungen/(EinstellungenView|DatenSichernView|RechnungView)|Heute/(ErholungView|HeuteView|Vitaldiagramm)|Koerper/KoerperView|Tagebuch/(TagebuchVerwalten|TagebuchView)|Assistent/FreieAntwort)\.swift:'
fixed='Zyklus(Einstieg|Zeile|Hinweis|Blatt|EinstellungenView)\(|ZyklusText\.exportNote|settings\.cycle\.(isOn|onToday)|userData\.own\.cycle\.isEmpty|entersLab|LaborEintragView\(|LaborAbschnitt\(|Formel heißt PhenoAge|Neun Laborwerte nach PhenoAge'
# Die beiden Symbolnamen und die Übungs-ID des Fahrrad-Crunch werden vor der Suche entfernt, der Rest der Zeile zählt.
code=$(find . -name '*.swift' -not -path '*/.*' -not -path '*/Tests/*' -not -path './UITests/*' -not -path './build/*' -print0 \
  | xargs -0 grep -HnE '' | sed -E -e 's#^\./##' -e 's/figure\.(outdoor|indoor)\.cycle//g' -e 's/"bicycle-crunch"//g' -e "\\#$entries# s#$fixed##g")

# Aufruf: guarded <Name> <Muster> <Lösung> <erlaubte Datei oder Ordner/> …
guarded() {
  local name=$1 pattern=$2 fix=$3 path found="" missing=""; shift 3
  for path in "$@"; do [ -e "$path" ] || missing+="$path"$'\n'; done
  [ -n "$missing" ] && report "$name: Datei aus der Erlaubnisliste fehlt. Lösung: Liste in Scripts/pruefe.sh anpassen." "${missing%$'\n'}"
  found=$(grep -E "$pattern" <<<"$code" | awk -F: -v allowed="$*" 'BEGIN { n = split(allowed, list, " ") }
        { for (i = 1; i <= n; i++) if ($1 == list[i] || (list[i] ~ /\/$/ && index($1, list[i]) == 1)) next; print }')
  [ -n "$found" ] && report "$name außerhalb des geschützten Bereichs. Lösung: $fix" "$found"
}

kit=Packages/LichtstandKit/Sources/LichtstandKit
guarded "Laborwerte" \
  '[Ll]ab[A-Z]|[a-z]Lab([^a-z]|$)|Labor[A-Z]|[Pp]henoAge|laborwerte' \
  "Laborwerte und das Alter aus Blutwerten bleiben in App/Bereiche/Labor und gehen nie an Coach, Uhr, Widgets, Mitteilungen oder Austausch." \
  App/Bereiche/Labor/ "$kit"/Daten/{Laborwerte,Laborliste}.swift "$kit"/Rechnung/{Laborverlauf,PhenoAge,Befundnamen,Befundaufbau,Befundzeilen,Befundleser,Befundeintrag}.swift "$kit"/Modelle/Koerperwerte.swift \
  "$kit"/Daten/{Ablage,DemoDaten,EigeneDaten}.swift App/Kern/Pruefansicht.swift

# „Mein Ziel“ aus dem Profil. An Claude geht es nur als OutgoingGoal, und das entsteht nur mit einer Zustimmung, die es nennt.
aktionen=Packages/LichtstandKit/Sources/LichtstandAktionen
guarded "Ziel aus dem Profil" \
  '[Pp]ersonalGoal|OutgoingGoal|GoalReach|MeinZiel' \
  "Den Satz kennen nur das Profil und der eigene Assistent. Eine verbundene KI, Aktionen, Export für die KI, Abgleich, Karten, Widgets, Uhr und Mitteilungen bekommen ihn nie." \
  App/Bereiche/Einstellungen/{MeinZiel,ProfilKopf,ProfilView,ProfilZielwerte}.swift App/Bereiche/Assistent/{CoachKontext,Kanarie}.swift \
  "$kit"/Modelle/{PersoenlichesZiel,Koerperdaten}.swift "$kit"/Daten/{DemoDaten,Dateiablage}.swift \
  "$aktionen"/Aktionen/{OutgoingGoal,Fuellung,ChatOpening,CoachValues}.swift "$aktionen"/Gespraech/ChatLog.swift

# Die Namen der eigenen Getränke sind freier Text. Hinaus geht von einem Eintrag nur die Menge.
guarded "Namen der Standardgetränke" \
  '[Ss]tandardDrink|TagebuchSchnellwahl|Getraenk(eEntwurf|Ziel|eAbschnitt|Blatt)([^A-Za-z]|$)' \
  "Eigene Getränke kennen nur ihre Seiten, das Eintragsblatt und das Menü hinter dem Plus. Assistent, verbundene KI, Aktionen, Export für die KI, Uhr, Widgets und Mitteilungen bekommen nie ihren Namen." \
  App/Bereiche/Einstellungen/{GetraenkBlatt,GetraenkeAbschnitt,KoffeinSeite,WasserSeite}.swift App/Bereiche/Tagebuch/TagebuchTrinken.swift App/Kern/EintragMenue.swift \
  App/Bereiche/Assistent/NamenKanarie.swift "$kit"/Daten/{Standardgetraenke,EigeneDaten,Ablage}.swift

# Selbst eingetragene Körperwerte. Gewicht, Körperfett und Magermasse kennt der Assistent nur aus `DayRecord` und nur mit Zustimmung, die übrigen nie.
guarded "Eigene Körperwerte" \
  'Body(Result|Entry|Book|Draft|Kind|Store|Host|Text|Estimate)([^A-Za-z]|$)|(phone|own)Body([^A-Za-z]|$)|bodyResults|Koerperwert' \
  "Die Liste bleibt in App/Bereiche/Koerper. Nach außen gehen nur die Tageswerte, die Fuellung.swift freigibt." \
  App/Bereiche/Koerper/ "$kit"/Modelle/Koerperwerte.swift "$kit"/Rechnung/{Koerperspeicher,Koerperformeln,Befundnamen,Befundaufbau,Befundleser,Befundeintrag}.swift "$kit"/Daten/{Ablage,DemoDaten,EigeneDaten,Messwerte}.swift \
  Packages/LichtstandKit/Sources/LichtstandHealth/HealthBody.swift App/Kern/{AppModel,Pruefansicht}.swift App/Bereiche/Labor/{LaborKanarie,BefundModell,BefundPruefung}.swift

# Abgelegte Dokumente enthalten alles, was ein Arzt oder ein Labor schreibt.
guarded "Gesundheitsdokumente" \
  'HealthDocument|DocumentStore|DocumentMonth|Dokumentmappe|\.documents([^A-Za-z]|$)|path: "befunde"' \
  "Dokumente bleiben in App/Bereiche/Labor und gehen an kein Sprachmodell, keinen Server, keine Uhr und kein Widget." \
  App/Bereiche/Labor/ "$kit"/Daten/{Befunde,EigeneDaten,Ablage}.swift App/Kern/{AppModel,LocalStore,Pruefansicht}.swift App/Bereiche/Einstellungen/DatenSichernView.swift
# In diesen Dateien entsteht auch, was an den Assistenten geht. Dort sind nur ganze, feste Zeilen erlaubt.
erlaubt='let unlisted = isLoaded \? Dokumentmappe\.store\.unlisted\(in: userData\.own\.documents\) : \[\]$|if Pruefansicht\.losesDocumentEntry \{ try\? Dokumentmappe\.store\.add\(Data\("%PDF"\.utf8\), as: UUID\(\)\) \}$|try Dokumentmappe\.store\.erase\(\)$'
erlaubt+='|case \.dokument: if let document = model\.data\.documents\.first \{ DokumentView\(id: document\.id\) \}$|if !model\.userData\.own\.documents\.isEmpty \{ Toggle\(isOn: \$includesDocuments\) \{ FarbLabel\("Mit deinen Dokumenten", "doc\.text\.fill", Theme\.water\) \} \}$'
erlaubt+='|let chosen = includesDocuments \? model\.userData\.own\.documents : \[\], names = chosen\.exportNames$|let all = Dictionary\(uniqueKeysWithValues: chosen\.map \{ [^;]*Dokumentmappe\.store\.url\(\$0\.id\)\) \}\)$'
hits=$(grep -HnE 'HealthDocument|DocumentStore|DocumentMonth|Dokumentmappe|\.documents([^A-Za-z]|$)' App/Kern/{AppModel,LocalStore,Pruefansicht}.swift App/Bereiche/Einstellungen/DatenSichernView.swift | grep -vE "^[^:]*:[0-9]+: *($erlaubt)")
[ -n "$hits" ] && report "Gesundheitsdokumente in einer Datei, aus der auch der Assistent liest. Lösung: weglassen oder die Zeile in Scripts/pruefe.sh bewusst erlauben." "$hits"
# Kein Weg hinaus in jeder Datei unter Labor/, die Dokumente kennt.
papers=$(grep -rlE 'HealthDocument|Dokumentmappe|\.documents([^A-Za-z]|$)' App/Bereiche/Labor "$kit"/Daten/Befunde.swift | grep -v 'Kanarie\.swift$'; ls App/Bereiche/Labor/Dokument*.swift)
hits=$(sort -u <<<"$papers" | tr '\n' '\0' | xargs -0 grep -HnE 'URLSession|URLRequest|ServerCall|Outgoing|CoachQuestion|UIPasteboard|FoundationModels|NSLog|os_log|OSLog|Logger|print\(|CSSearchable|UNMutable|UNNotification|NSUserActivity|userActivity|SharedContainer|UserDefaults')
[ -n "$hits" ] && report "Weg aus dem iPhone in den Dateien der Dokumente. Lösung: Hinaus geht ein Dokument nur mit „Teilen“ oder dem Export, beides von Hand." "$hits"

# Was die Texterkennung in einem Dokument liest, kennen nur diese Dateien, und keine davon sichert, sendet oder protokolliert.
reader=("$kit"/Rechnung/{Befundnamen,Befundaufbau,Befundzeilen,Befundleser,Befundeintrag}.swift App/Bereiche/Labor/Befund{Erkennung,Modell,Pruefung}.swift)
guarded "Erkannter Text aus Dokumenten" \
  '(^|[^A-Za-z])Report(Piece|Page|Row|Reading|Finding|Unknown|Entry|Reader|Dates?|Names|Target|Comma|Doubt|Suggestion|ID|Question|Answer|Reason|Conflict|Layout|Grid)([^A-Za-z]|$)|Befund(Erkennung|Modell|Zuordnung|Pruefung)|Recognize(Documents|Text)Request|RecognizedTextObservation' \
  "Gelesen wird ein Dokument nur in Befund*.swift, eingetragen erst auf der Prüfseite." "${reader[@]}"
hits=$(grep -HnE 'URLSession|URLRequest|ServerCall|Outgoing|CoachQuestion|UIPasteboard|ShareLink|NSLog|os_log|OSLog|Logger|print\(|dump\(|CSSearchable|UNMutable|UNNotification|serActivity|SharedContainer|UserDefaults|AppStorage|SceneStorage|Codable|JSONEncoder|FileManager|FileStore|\.write\(' "${reader[@]}" | grep -vE '^[^:]*:[0-9]+: *//')
[ -n "$hits" ] && report "Erkannter Text aus einem Dokument würde gesichert, gesendet oder protokolliert. Lösung: weglassen, er lebt nur, solange die Prüfseite offen ist." "$hits"
# Apples Modell sieht nur den fertigen Text einer Frage (eine unklare Zeile mit ihren Nachbarn), nie Seite, Datum oder schon gefundene Werte. Zurück kommt nur `ReportAnswer`: Kennung und Platz.
hits=$(grep -HnE 'Report(Piece|Page|Row|Reading|Finding|Unknown|Entry|Reader|Dates?|Names|Suggestion|Grid|Layout)([^A-Za-z]|$)|\.(source|page|row|findings|unknown|suggestions|pieces|tables|context|candidates)([^A-Za-z]|$)' App/Bereiche/Labor/BefundModell.swift
  grep -HnE '\.text([^A-Za-z]|$)' App/Bereiche/Labor/BefundModell.swift | grep -vE 'session\.respond\(to: question\.text, generating: BefundZuordnung\.self'
  grep -HnE 'respond\(' App/Bereiche/Labor/BefundModell.swift | grep -vE 'respond\(to: question\.text, generating: BefundZuordnung\.self'
  awk '/struct BefundZuordnung/,/^}/' App/Bereiche/Labor/BefundModell.swift | grep -E '^ *var ' | grep -vE 'var (kennung: String|platz: Int)$')
[ -n "$hits" ] && report "Apples Modell sähe oder nennte mehr als erlaubt. Lösung: nur question.text fragen, zurück nur Kennung und Platz der Zahl." "$hits"

# Apples Modell läuft nur auf dem iPhone. Ein anderes Modell oder Apples Server wäre ein Weg hinaus.
guarded "Apples Sprachmodell" 'import FoundationModels' "GeraeteCoach benutzen, Dokumente kennt nur BefundModell." \
  App/Bereiche/Assistent/{CoachDienste,EssenDienste}.swift App/Bereiche/Labor/BefundModell.swift
hits=$(grep -E 'PrivateCloudCompute|LanguageModelSession\([^)]*model:|LanguageModelSession\($' <<<"$code")
[ -n "$hits" ] && report "Sprachmodell, das nicht sicher auf dem iPhone läuft. Lösung: LanguageModelSession(instructions: …), das nimmt immer SystemLanguageModel.default." "$hits"

# Eigene Fotos, die bleiben (Fotomappe). Auch dass es eins gibt, erfährt niemand.
fotos='Trainingsfoto|Teil(bild|ausgang|datei|en(Blatt|Seite|Inhalt))|KraftFotokarte|AbschlussKamera|addShared|shareFacts|Share(Facts|Content|Choice|Exercise|Text)([^A-Za-z]|$)|TrainingKamera|fotoSession|fotoTitle|(^|[^A-Za-z])Foto(Aufnahme|Eingang|Knopf|Fehlerzeile|Meldung|Stand|Kapsel|Bild|Platz|Gross|sicherung|streifen)|Photo(Usage|Moment)([^A-Za-z]|$)|photoMoment|Kamera(Geraet|Bild|Zoom)|Fotomappe|FotoFehler|Fotoleser|FotoBeispiel|Photo(Store|Kind|Crop)([^A-Za-z]|$)|StoredPhoto|CleanPhoto|ProfilFoto|Profilbild[A-Z]|ProfilKreis|Profil(Karte|Kopf|Knopf)\(|"fotos["/]|\.portrait([^A-Za-z]|$)'
# Fotos aus dem Training: Kamera, Fotoseite, Streifen und Einstellungen. In den Dateien aus `mitfoto` steht auch anderes, dort gelten feste Zeilen.
# Teilen: `Teilinhalt` nennt, was auf dem Bild steht, `Teilausgang` ist der einzige Weg hinaus.
trainingsfotos=("$kit"/Ablauf/{Fotomoment,Teilinhalt}.swift App/Kern/Trainingsfotos.swift App/Bereiche/Training/{FotoAufnahme,FotoGross,Fotosicherung,Fotostreifen,Kamera,KameraGeraet,KraftFotokarte,Teilausgang,Teilbild,TeilenSeite,TrainingKamera,TrainingsfotosEinstellungen,TrainingsfotosSeite,TrainingsfotosBeispiel,TrainingsfotosKanarie}.swift)
mitfoto=(App/Kern/AppModel.swift App/Bereiche/Assistent/{Kanarie,Probefoto}.swift App/Bereiche/Training/{KraftEinstellungen,KraftErgebnis,KraftSteuerung,KraftView,TrainingDetailView}.swift)
guarded "Eigene Fotos" "$fotos" \
  "Sie bleiben in Fotomappe.swift und den Ansichten, die sie zeigen, und gehen an kein Sprachmodell, keinen Server, keine Uhr, kein Widget und in keine Mitteilung." \
  "$kit"/Daten/Fotospeicher.swift "$kit"/Rechnung/Fotoausschnitt.swift App/Kern/{Fotomappe,Kopfleiste,LocalStore,Pruefansicht}.swift "${trainingsfotos[@]}" "${mitfoto[@]}" \
  App/Bereiche/Einstellungen/{ProfilFoto,ProfilKopf,ProfilbildBlatt,ProfilbildZuschnitt,FotoBeispiel,BildKanarie,DatenSichernView,EinstellungenView,ProfilView}.swift App/Bereiche/Heute/HeuteView.swift
# Wie bei den Dokumenten: In diesen Dateien sind nur ganze, feste Zeilen erlaubt.
erlaubt='try Fotomappe\.store\.erase\(\)$|Fotomappe\.shared\.forget\(\)$|case \.fotomappe: FotomappeProbe\(\)$|ProfilFoto\(size: 33\) \{$|let picture = Fotomappe\.shared\.portrait == nil \? "" : "Profilbild, "$'
erlaubt+='|ProfilKnopf\(\)$|ProfilKopf\(profile: draft, goal: \$goal\)$|Section \{ NavigationLink \{ ProfilView\(\)\.arrivalHaptic\(\) \} label: \{ ProfilKarte\(profile: model\.data\.profile\) \} \}$'
erlaubt+='|do \{ pictures = try Fotomappe\.exportFiles\(\) \} catch \{[^{}]*\}$'
erlaubt+='|case \.training(sfotos|MitFotos|Teilen): TrainingsfotosBeispiel\(showsDetail: (true|false)(, isShare: true)?\)$|case trainingsfotos, trainingMitFotos, trainingTeilen$|/// Fotos an einem beendeten Training, siehe `TrainingsfotosBeispiel`\.$|try\? FotoBeispiel\.trainings\.erase\(\)$'
erlaubt+='|Trainingsfotos\.shared\.removeAll\(of: id, (self|model)\)$|let areGone = Trainingsfotos\.shared\.removeAll\(of: id, self, tells: tells\)$|let keepsPhotos = (Trainingsfotos\.shared\.mayHave\(of: id, self\)|model\.map \{ Trainingsfotos\.shared\.mayHave\(of: id, \$0\) \} \?\? false)$|@State private var photos = Trainingsfotos\.shared$|@State private var (saved|kept)Photo: StoredPhoto\?$|if let session \{ (Fotostreifen\(session: session\)|TrainingsfotosSeite\(training: session\.id\)) \}$'
erlaubt+='|static let all: \[Kanarienprobe\] = [][ .a-z,]*$|defer \{ Pruefansicht\.fixedClock = nil; Kanarienprobe\.bild\.clear\(model\); Kanarienprobe\.trainingsfoto\.clear\(model\) \}$'
erlaubt+='|\.sheet\(isPresented: \$showsPhotos\) \{ TrainingsfotosEinstellungen\(\) \}$|Button \{ showsPhotos = true \} label: \{ FitnessZeile\("Trainingsfotos", [^{}]*\) \{ FitnessPfeil\(\) \} \}$|case \.photos: TrainingsfotosSeite\(training: control\.id\)$'
erlaubt+='|\.fullScreenCover\(isPresented: \$showsCamera, onDismiss: cameraClosed\) \{ TrainingKamera\(training: control\.id, kept: \{ keptPhoto = \$0 \}\) \}$'
erlaubt+='|if photos\.photos\(of: control\.id\)\.count < Trainingsfotos\.most \{ showsCamera = true \} else \{ sheet = \.photos \}$|FotoMeldung\(text: "Foto gesichert"\) \{ FotoBild\(photo: savedPhoto, side: 200\)[^{}]*\}$'
erlaubt+='|Teilausgang\.clean\(\)$'
erlaubt+='|KraftFotokarte\(session: session\)\.modifier\(KraftAuftritt\(isShown: isShown, place: 2\)\)$|\.sheet\(isPresented: \$showsShare\) \{ if let session \{ TeilenSeite\(session: session\) \} \}$'
erlaubt+='|\} message: \{ Text\(TrainingRemoval\.training\.question\(for: session, photos: Trainingsfotos\.shared\.photos\(of: session\.id\)\.count, shared: Trainingsfotos\.shared\.shared\(of: session\.id\)\.count\)\) \}$'
erlaubt+='|return removal\.question\(for: session, photos: Trainingsfotos\.shared\.photos\(of: session\.id\)\.count, shared: Trainingsfotos\.shared\.shared\(of: session\.id\)\.count\)$'
hits=$(grep -HnE "$fotos" "${mitfoto[@]}" App/Kern/{Kopfleiste,LocalStore,Pruefansicht}.swift App/Bereiche/Einstellungen/{DatenSichernView,EinstellungenView,ProfilView}.swift App/Bereiche/Heute/HeuteView.swift | grep -vE "^[^:]*:[0-9]+: *($erlaubt)")
[ -n "$hits" ] && report "Eigene Fotos in einer Datei, die mehr als Bilder zeigt. Lösung: weglassen oder die Zeile in Scripts/pruefe.sh bewusst erlauben." "$hits"
hits=$(grep -HnE 'URLSession|URLRequest|ServerCall|Outgoing|CoachQuestion|UIPasteboard|ShareLink|UIActivity|FoundationModels|NSLog|os_log|OSLog|Logger|print\(|CSSearchable|UNMutable|UNNotification|NSUserActivity|userActivity|SharedContainer|UserDefaults|AppStorage|PhoneLink|WCSession|SnapshotPublisher|WidgetCenter|Abgleich|SyncEngine|ServerZugang|ServerSession|(^|[^A-Za-z])ImageRenderer|PHPhotoLibrary|UIImageWriteToSavedPhotosAlbum' \
  "$kit"/Daten/Fotospeicher.swift "$kit"/Rechnung/Fotoausschnitt.swift App/Kern/Fotomappe.swift App/Bereiche/Einstellungen/{ProfilFoto,ProfilKopf,ProfilbildBlatt,ProfilbildZuschnitt,FotoBeispiel,BildKanarie}.swift "${trainingsfotos[@]}" \
  | grep -vE '^App/Bereiche/Training/Fotosicherung\.swift:[0-9]+: *(return switch await PHPhotoLibrary\.requestAuthorization\(for: \.addOnly\) \{ case \.authorized, \.limited: true; default: false \}|try await PHPhotoLibrary\.shared\(\)\.performChanges \{)$' \
  | grep -vE '^App/Bereiche/Training/Teilausgang\.swift:[0-9]+: *(let renderer = ImageRenderer\(content: view\)|UIPasteboard\.general\.setData\(picture\.data, forPasteboardType: \(picture\.isPNG \? UTType\.png : UTType\.jpeg\)\.identifier\)|let sheet = UIActivityViewController\(activityItems: \[file\.url\], applicationActivities: nil\), done = self\.done)$')
[ -n "$hits" ] && report "Weg aus dem iPhone in den Dateien der eigenen Fotos. Lösung: Hinaus geht ein Foto nur von Hand, mit dem Export, mit „Teilen“ in Teilausgang.swift, das nur das fertige Bild kennt, oder mit „Sichern“ in Fotosicherung.swift, die nur das Recht zum Hinzufügen kennt." "$hits"
# Der Speicher nimmt nur gereinigte Fotos und liegt nur an einer Stelle. Woanders entsteht aus einem Bild nur in festen Dateien eine Bilddatei.
hits=$(grep -rnE 'PhotoStore\(' App Packages/LichtstandKit/Sources --include='*.swift' | grep -vE '^App/(Kern/Fotomappe|Bereiche/Einstellungen/FotoBeispiel)\.swift:')
[ -n "$hits" ] && report "Zweiter Fotospeicher. Lösung: Fotomappe.store benutzen und in PhotoKind eine Art ergänzen." "$hits"
hits=$(grep -rnE '(jpeg|png|heic|heif)(Data|Representation)\(|CGImageDestination|UIImageWriteToSavedPhotosAlbum|PHPhotoLibrary' App Packages/LichtstandKit/Sources --include='*.swift' \
  | grep -vE '^App/(Kern/(Fotomappe|Trainingsfotos)|Bereiche/(Training/(Fotosicherung|Teilausgang)|Einstellungen/(ProfilbildBlatt|FotoBeispiel)|Tagebuch/EssenFoto|Assistent/Probefoto|Koerper/AltersVerlauf|Labor/(Dokumentmappe|Probebefund)))\.swift:')
[ -n "$hits" ] && report "Neue Stelle, die aus einem Bild eine Datei macht. Lösung: Ein Foto, das bleiben soll, geht nur mit Fotoleser und Fotomappe.store. Bleibt es nicht, die Datei hier bewusst erlauben." "$hits"

guarded "Antworten zu Rauchen und Alkohol" \
  '[Ll]ifestyle|KnownHabits|AntwortEntwurf' \
  "Sie zählen nur auf der Seite Biologie. Nach außen geht EngineOutput.shareableBioAge, das ohne sie gerechnet ist." \
  App/Bereiche/Koerper/ "$kit"/Modelle/{Lebensstil,Koerperdaten}.swift "$kit"/Rechnung/{BioAlter,Engine}.swift "$kit"/Daten/DemoDaten.swift App/Kern/Pruefansicht.swift
# Das Alter mit diesen Antworten zeigen nur die eigenen Seiten und die Antworten, die das iPhone selbst schreibt.
hits=$(grep -rnE '\.bioAge([^A-Za-z]|$)' App Watch Widgets WatchWidgets WidgetsGemeinsam Packages/LichtstandKit/Sources --include='*.swift' | grep -vE '^(App/Bereiche/Koerper/|App/Bereiche/Assistent/FreieAntwort\.swift|App/Kern/Pruefansicht\.swift|Packages/LichtstandKit/Sources/LichtstandKit/Rechnung/(Engine|Fragen)\.swift)')
[ -n "$hits" ] && report "Biologisches Alter samt Antworten zu Rauchen und Alkohol. Lösung: shareableBioAge benutzen." "$hits"

health=Packages/LichtstandKit/Sources/LichtstandHealth
# `restingHeartRate` heißt auch ein Vitalwert, verboten ist deshalb nur der Zugriff an einem Wert oder als Schlüsselpfad.
# CoachKontext liest `ReadContext.Day`, das `Fuellung` schon aus den Vitalwerten füllt.
guarded "Rohwert für HRV oder Ruhepuls" \
  '\.overnight(HRV|RMSSD|HeartRate)([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_.])([a-z$][A-Za-z0-9_]*[?!]*\.)+restingHeartRate|[])?!]\.restingHeartRate|\\[A-Za-z.]*\.restingHeartRate' \
  "In DayRecord stehen RMSSD und SDNN, Puls im Schlaf und Ruhepuls aus Apple Health nebeneinander. Den Wert aus dem VitalReport nehmen (.hrv, .restingHeartRate), in der Rechnung NightBasis.variability(of:) oder pulse(of:)." \
  "$kit"/Modelle/Koerperdaten.swift "$kit"/Rechnung/{Nachtwerte,Schlaf,Tageskontext,BioAlter,Engine}.swift "$kit"/Daten/{DemoDaten,PersonalHint}.swift \
  "$health"/HealthRead.swift App/Bereiche/Assistent/CoachKontext.swift
# Nur Kennzahlen, keine einzelnen Schläge. Sie entstehen beim Lesen, liegen in nachtwerte.json und erscheinen auf einer Seite, sonst nirgends.
guarded "Kennzahlen der HRV-Messreihen" \
  'Series(Measure|Stamp)|HeartbeatSeries|heartbeatSeries|Measured?Night|measuredNights|Night(Cache|Memory)|nachtwerte\.json' \
  "Sie bleiben auf dem Gerät und stehen nur unter „So wurde gemessen“. Für alles andere den Wert aus dem VitalReport nehmen (.hrv)." \
  "$kit"/Rechnung/Nachtwerte.swift "$kit"/Daten/{Nachtspeicher,Nachtgedaechtnis,Messnacht}.swift \
  "$health"/{HealthNights,HealthGateway,HealthRead}.swift App/Bereiche/Heute/HRVMessung.swift
guarded "RMSSD aus Apple Health" \
  '[Aa]pple(RMSSD|Samples|Source)|[Hh]eartRateVariabilityRMSSD' \
  "Er steht nur zum Vergleich unter „So wurde gemessen“ und geht in keine Rechnung ein. Den Wert aus dem VitalReport nehmen (.hrv)." \
  "$kit"/Daten/{Messnacht,Nachtgedaechtnis}.swift "$health"/{HealthNights,HealthGateway}.swift App/Bereiche/Heute/HRVMessung.swift
guarded "Anzahl der HRV-Messungen" \
  'overnight(Series|IsSpread)|\.(measurements|isSpread)([^A-Za-z0-9_]|$)' \
  "Sie steht nur bei der HRV und unter „So wurde gemessen“, darf die HRV in der Erholung gewichten und geht nie an Assistent, Aktionen, Export für die KI oder Server." \
  "$kit"/Modelle/Koerperdaten.swift "$kit"/Rechnung/{Vitalwerte,Erholung}.swift "$kit"/Daten/{Nachtspeicher,Messnacht}.swift "$health"/HealthRead.swift \
  App/Bereiche/Heute/Vitaldiagramm.swift Packages/LichtstandKit/Sources/LichtstandAktionen/Aktionen/Fuellung.swift
guarded "Regelmäßigkeit des Schlafs" \
  '(\.|var |let |static let )(regularity|allParts|regularityID)([^A-Za-z0-9_]|$)' \
  "Sie erzählt von den üblichen Schlafzeiten und steht nur auf der Schlafseite, nie bei Assistent, Aktionen, Export oder Server. Sonst SleepReport.parts nehmen." \
  "$kit"/Berichte/Berichte.swift "$kit"/Rechnung/{Schlaf,BioAlter}.swift App/Bereiche/Heute/SchlafView.swift
guarded "Zyklusdaten" \
  '[Cc]ycle([A-Z0-9_]|[^A-Za-z0-9_]|$)|[a-z]Cycle|[Zz]yklus[A-Z]|[Mm]enstrual|[Cc]ontraceptive|[Pp]regnancy|[Ll]actation|[Oo]vulation|[Cc]ervical[A-Z]|[Ss]exualActivity' \
  "Zyklusdaten bleiben im Zykluskalender und gehen nie an Coach, Widgets, Uhr, Mitteilungen oder Austausch." \
  App/Bereiche/Zyklus/ App/Kern/ZyklusStand.swift "$health"/HealthCycle.swift \
  "$kit"/Modelle/ZyklusDaten.swift "$kit"/Rechnung/{Zyklus,ZyklusSchreiben,ZyklusFragen}.swift "$kit"/Daten/DemoZyklus.swift \
  App/Kern/{AppModel,Pruefansicht}.swift "$health"/HealthChanges.swift "$kit"/Daten/{Ablage,EigeneDaten,PrivateWords}.swift

# Der Wecker und seine Zeit gehen an kein Sprachmodell. Der Umweg über die Schlafenszeit ist mit `followsAlarm` gesperrt und in `-pruefansicht kanarie` getestet.
alarm='[Ww]akeAlarm|Wake[A-Z]|PhoneAlarm|(Phone|Watch)Wake|Wecker(Lage|Datei|Probe)|Wecker\.shared|\.wecker([^A-Za-z]|$)'
hits=$(grep -rnE "$alarm" App/Bereiche/Assistent)
[ -n "$hits" ] && report "Wecker im Assistenten. Lösung: weglassen, er bleibt auf der Weckerseite und als Symbol auf der Schlafseite." "$hits"
# Der Umweg über den Plan für die Nacht und die Energie danach. Erlaubt sind nur die Antworten, die das iPhone selbst schreibt, und CoachKontext.swift, das nur Freigegebenes kennt.
hits=$(grep -rnE '(^|[^A-Za-z])(tonight|TonightPlan|forecast)([^A-Za-z]|$)' App/Bereiche/Assistent --include='*.swift' | grep -vE '/(RegelCoach|FreieAntwort|CoachKontext)\.swift:')
[ -n "$hits" ] && report "Plan für die Nacht im Assistenten, er folgt dem Wecker. Lösung: weglassen, Sprachmodelle lesen nur ReadContext und CoachValues." "$hits"

# Der Plan kennt nur die Weckzeit, nicht ob der Wecker klingelt. Das weiß allein `WakeDisplay`.
hits=$(grep -rnE 'followsAlarm|(Wecker|[Kk]lingel|[Ww]eckt).*\.wakeTime|\.wakeTime.*(Wecker|[Kk]lingel|[Ww]eckt)' App Watch Widgets WatchWidgets WidgetsGemeinsam WidgetsAnsichten KomplikationAnsichten Packages/LichtstandKit/Sources/LichtstandUI --include='*.swift' \
  | grep -vE '^App/Bereiche/(Assistent/|Wecker/WeckerKanarie\.swift)')
[ -n "$hits" ] && report "Aussage über den Wecker aus dem Schlafplan. Lösung: WakeDisplay.tonight zeigen, das kennt Erlaubnis und Ablauf." "$hits"

# „Um 07:00“ ist nach „Ich bin wach“ und vor freien Tagen falsch, der Tag muss dabeistehen. Die bloßen Ziffern sind deshalb überall verboten,
# außer in diesen ganzen Zeilen: große Anzeige in App und Uhr, Titel der Schlafkarte und die Karte „Heute Nacht“, deren Überschrift den Tag nennt.
erlaubt='^(App/Bereiche/Wecker/WeckerView|Watch/Seiten/WeckerPage)\.swift:[0-9]+: *Text\(WakeText\.bareTime\((display\.)?alarm\)\)\.[^"]*$|/Weckanzeige\.swift:[0-9]+: *guard [^"]* else \{ return WakeText\.bareTime\(alarm\) \}$|/Weckanzeige\.swift:[0-9]+: *let time = WakeText\.bareTime\(plan, calendar: calendar\), planned = "Geplant für \\\(time\)\."$'
hits=$(grep -rnE 'bareTime' "${src[@]}" --include='*.swift' | grep -vE "$erlaubt|/Rechnung/Wecker\.swift:|^[^:]*:[0-9]+: *///")
# Kein Umweg über eine andere Uhrzeit: in den Dateien des Weckers gar nicht, sonst nicht zusammen mit „klingelt“ oder „weckt“.
# Ausnahmen: WakeText selbst (Wecker.swift) und die jetzige Uhrzeit, während die Uhr klingelt.
umweg='(Text|Format)\.time\(|String\(format:|\.formatted\(|DateFormatter|style: *\.time\b|\.dateTime\b|\\\([^)]*\.(hour|minute)\b'
hits+=$'\n'$(find "${src[@]}" -name '*Weck*.swift' -print0 | xargs -0 grep -HnE "$umweg" | grep -vE '/WeckerKlingelt\.swift:[0-9]+: *Text\(Format\.time\(now\)\)|/Rechnung/Wecker\.swift:')
hits+=$'\n'$(grep -rnE "([Kk]lingel|[Ww]eckt).*($umweg)|($umweg).*([Kk]lingel|[Ww]eckt )" "${src[@]}" --include='*.swift' | grep -vE '^[^:]*:[0-9]+: *///')
hits=$(sort -u <<<"$hits" | sed '/^$/d')
[ -n "$hits" ] && report "Uhrzeit des Weckers ohne Tag. Lösung: WakeText.inline, moment oder lasting benutzen." "$hits"

# „Heute“ und „morgen“ veralten um Mitternacht. Der Ablauf und der App-Kern erzeugen Texte, die stehen bleiben: dort nur der Wochentag.
# Ansichten rechnen mit der Zeit aus `TimelineView`. Nur `alert` darf mit `Date()` rechnen, sein Text nennt nie „heute“ oder „morgen“ (Test).
hits=$(find App/Kern Watch/Kern "$kit"/Ablauf -name '*Weck*.swift' -print0 | xargs -0 grep -HnE 'WakeText\.(inline|moment|evening|ready|day)\(')
hits+=$'\n'$(find App/Bereiche Watch/Seiten -name '*Weck*.swift' -print0 | xargs -0 grep -HnE '\bnow( = |: *|\()(Date\(\)|(Date)?\.now\b)' | grep -vE '\.alert\(now: (lage\.now\()?Date\(\)\)')
hits=$(sed '/^$/d' <<<"$hits")
[ -n "$hits" ] && report "Text über den Wecker, der nach Mitternacht falsch wird. Lösung: WakeText.lasting oder TimelineView(.everyMinute) benutzen." "$hits"

# Die Sammeltypen und ihre Dateien enthalten jede Datenart, auch ohne dass ihr Name fällt.
guarded "Sammlung aller eigenen Daten" \
  'UserCollections|CollectionFile|userData|zyklus\.json|(^|[^A-Za-z0-9_])(model|m|appModel)\.data([^A-Za-z0-9_.?!]|$)' \
  "Nur die einzelnen Felder benutzen, die wirklich gebraucht werden (model.data.profile)." \
  "$kit"/Daten/{EigeneDaten,Ablage,Dateiablage}.swift Packages/LichtstandKit/Sources/LichtstandAktionen/Aktionen/Fuellung.swift App/Kern/{AppModel,LocalStore,ZyklusStand}.swift \
  App/Bereiche/Zyklus/ZyklusView.swift App/Bereiche/Einstellungen/{EinstellungenView,DatenSichernView}.swift App/Kern/Kalender/KalenderEchtprobe.swift

# Der Export enthält die offenen Einträge, deshalb gilt für ihn dasselbe.
guarded "Datenexport" 'UserExport' "Den Export erzeugen nur die Einstellungen." \
  "$kit"/Daten/Ablage.swift App/Bereiche/Einstellungen/{DatenSichernView,DatenExport}.swift

# Rückblick, Notizen zu Übungen, angefangene Notizen, Satzzeiten und Unterbrechungen eines Krafttrainings. Notizen heißen überall `note`, die fängt nur die Kanarienprobe.
# Apple Health bekommt nur, wann das Training angehalten war, sonst stimmten dort Dauer und Kalorien nicht.
guarded "Privates aus dem Krafttraining" \
  'reflection|exerciseNotes|uebungsnotizen|(^|[^A-Za-z])(startedAt|finishedAt|interruptions)([^A-Za-z]|$)|TrainingInterruption|LiveTraining|\.live([^A-Za-z]|$)|[nN]ote(Drafts|Texts)' \
  "Es bleibt auf dem iPhone in App/Bereiche/Training. Nach außen geht nur das Training aus Fuellung.swift, das ohne diese Angaben neu aufgebaut wird." \
  App/Bereiche/Training/ App/Bereiche/Assistent/Kanarie.swift "$kit"/Ablauf/{Satzablauf,Geraeteabgleich,Notizentwurf,Fotomoment}.swift "$kit"/Modelle/{Training,Trainingsnachricht,FremderText}.swift "$kit"/Daten/{Ablage,EigeneDaten,Markierwerte}.swift \
  Packages/LichtstandKit/Sources/LichtstandHealth/HealthWrite.swift
# Die Live-Aktivität ist die eine Ausnahme: Sie bekommt die Uhren, die gerade laufen (Satz, Pause, Training), damit iOS sie weiterzählt, sonst nichts davon.
# Welche das sind, legt nur `KraftStand` fest (Test `kanarieImStand`), und kein anderes Widget, keine Uhr und kein Assistent darf ihn benutzen.
guarded "Laufendes Training auf dem Sperrbildschirm" \
  '(^|[^A-Za-z])(KraftStand|KraftAktivitaetAttribute|KraftIntent|KraftBild|activityState\(at:)([^A-Za-z]|$)' \
  "Nur die Live-Aktivität zeigt ihn. Alles andere nimmt das Training aus Fuellung.swift oder den Snapshot." \
  "$kit"/Modelle/KraftAktivitaet.swift App/Bereiche/Training/{KraftSteuerung,KraftAnzeige,KraftFern}.swift KraftKnoepfe/ WidgetsAnsichten/KraftAktivitaetAnsicht.swift Widgets/KraftAktivitaetWidget.swift
# Zwei Wege für die Knöpfe wären zwei Zustände: Was ein Tipp bewirkt, weiß nur `KraftSteuerung.press`.
hits=$(grep -rnE 'KraftIntent\.handler|KraftKnopf\(code:|\.press\(button\)' App Widgets WidgetsAnsichten --include='*.swift' | grep -v '^App/Bereiche/Training/KraftFern\.swift:')
[ -n "$hits" ] && report "Knopf der Live-Aktivität an der Steuerung vorbei. Lösung: Tipps nimmt nur KraftFern an und gibt sie an KraftSteuerung.press." "$hits"
# Den Namen einer Kategorie vergibt die Person selbst. Er ordnet nur ihre Liste, nach außen geht er nirgends (`Routine.shareable` baut ohne ihn neu auf).
guarded "Kategorie einer Routine" \
  'routineCategory' \
  "Sie ordnet nur die Liste auf dem iPhone. Benutze sie in App/Bereiche/Training über RoutineShelf, sonst nirgends." \
  App/Bereiche/Training/ "$kit"/Modelle/{Training,Austausch}.swift "$kit"/Daten/{Markierwerte,Routinenliste}.swift \
  Packages/LichtstandKit/Sources/LichtstandAktionen/Aktionen/ActionEngine.swift Packages/LichtstandKit/Sources/LichtstandAktionen/Abgleich/Inbox.swift
# Gesichert wird ein Krafttraining genau einmal, auch bei Doppeltipp: Darauf achtet nur `KraftSteuerung.finish`.
hits=$(grep -rnE '\.finishSession\(' App --include='*.swift' | grep -v '/KraftSteuerung.swift:')
[ -n "$hits" ] && report "Krafttraining an der Steuerung vorbei gesichert. Lösung: KraftSteuerung.finish(end:effort:)." "$hits"
# Eine Routine nach dem Training ändert nur das Blatt, das vorher vergleicht, ob sie noch dieselbe ist. Der Abschluss macht daraus nur eine neue.
hits=$(grep -rnE 'RoutineChange\.list\(|: *RoutineChange([^A-Za-z]|$)' App --include='*.swift' | grep -vE '/Kraft(RoutineAnpassen|Ergebnis)\.swift:')
[ -n "$hits" ] && report "Routine nach dem Training an anderer Stelle angepasst. Lösung: KraftRoutineAnpassen öffnen, dort geht keine gleichzeitige Änderung verloren." "$hits"
# „Neuer Rekord“ auf der Seite und im Abschluss kommen aus einer Rechnung.
hits=$(grep -rnE 'StrengthMath\.records?\(' App --include='*.swift' | grep -v '/KraftSteuerung.swift:')
[ -n "$hits" ] && report "Eigene Rechnung für Rekorde. Lösung: KraftSteuerung.recordSets(of:) oder KraftFertig.records." "$hits"
# Zwei Löschwege liefen auseinander: Der auf der Trainingsseite ließ den Eintrag in Apple Health und den Haken im Plan stehen.
# Offene Trainings (`end == nil`) verwirft die Steuerung, Ersetzen hängt dahinter wieder an.
hits=$(grep -rnE '\\\.sessions[,)].*\.(remove(All|First|Last|Subrange)?\(|removeAll *\{|filter)|deleteStrengthSession\(|hasStrengthSession\(' App --include='*.swift' | grep -vE '^App/Kern/AppModel\.swift:|end == nil|\.append\(')
[ -n "$hits" ] && report "Krafttraining am gemeinsamen Weg vorbei gelöscht. Lösung: model.deleteSession(id), dann verschwinden auch der Eintrag in Apple Health und der Haken im Plan." "$hits"
# Zwei Wege zum selben Zustand liefen auseinander: Haken ohne Zeit, Pause neben einem laufenden Satz, Reste neben der Trainingsdatei.
# `done` lässt sich außerhalb des Pakets gar nicht setzen (`internal(set)`), das merkt aber erst der Bau auf dem Mac. Auch die Uhr hatte früher ihren eigenen Ablauf.
hits=$(grep -rnE '\.done[[:space:]]*(\.toggle\(|=[^=])|StrengthSet\([^)]*done:|\]\.markDone|StrengthFlow' App Watch --include='*.swift' | grep -vE 'self\.done =|case \.done ='
  grep -HnE '^ *public var ([^/]*[ ,])?done *: *Bool' "$kit"/Modelle/Training.swift)
[ -n "$hits" ] && report "Satz am Ablauf vorbei abgehakt. Lösung: StrengthSession.startSet und finishSet benutzen, dort stehen Zeiten, Pause und nächster Schritt." "$hits"
# Immer erst Play, dann Haken. In einer öffentlichen Erweiterung wäre `check` ohne `internal` auch in der App zu sehen.
if [ -e "$kit"/Ablauf/Satzablauf.swift ] && ! grep -qE '^ *internal mutating func check\(' "$kit"/Ablauf/Satzablauf.swift; then
  report "Abhaken ohne Play. Lösung: StrengthSession.check bleibt internal, die App nimmt startSet, finishSet und reopen." "$kit/Ablauf/Satzablauf.swift: internal mutating func check("
fi
# Die Uhr von iOS zählt weiter, während das Training angehalten ist.
hits=$(grep -rnE 'style: *\.(timer|relative)|timerInterval:' App/Bereiche/Training --include='*.swift')
[ -n "$hits" ] && report "Uhr im Training, die Unterbrechungen mitzählt. Lösung: KraftTakt mit activeSeconds(from:to:) benutzen." "$hits"
# Ein angehaltenes Krafttraining dauerte im Abschluss 40 Minuten, in der Liste und auf seiner Seite 60.
# Ausgenommen ist die Antwort der App im Gespräch (`FreieAntwort`): Unterbrechungen gehen an kein Sprachmodell.
hits=$(grep -rnE 'Format\.duration\([A-Za-z.]*[wW]orkout\.minutes' App --include='*.swift')
[ -n "$hits" ] && report "Dauer eines Trainings samt Unterbrechungen. Lösung: model.activeMinutes(of: workout) anzeigen." "$hits"
# Der Hauptknopf ist im Bereich Fitness grau statt weiß, überall sonst weiß.
hits=$(grep -rnE '\.buttonStyle\(\.fitness|FitnessButtonStyle' App Widgets WidgetsAnsichten Watch WatchWidgets --include='*.swift' | grep -v '^App/Bereiche/Training/'
  grep -rnE '\.buttonStyle\(\.main|MainButtonStyle|\.hauptknopf\(' App/Bereiche/Training --include='*.swift')
[ -n "$hits" ] && report "Hauptknopf in der falschen Farbe. Lösung: in App/Bereiche/Training .buttonStyle(.fitness) oder TrainingHauptknopf, überall sonst .buttonStyle(.main)." "$hits"

# Ruhewochen zählen in der Oberfläche nicht mit. Aus der Stelle gezählt hieße dieselbe Planwoche auf zwei Seiten verschieden.
hits=$(grep -rnE 'Woche(\\u\{A0\}| )\\\([^"]*\+ 1\)' App --include='*.swift')
[ -n "$hits" ] && report "Planwoche nach ihrer Stelle gezählt. Lösung: PlanText.week(_:of:)." "$hits"
# Das laufende Training gibt es einmal, an der Wurzel. Eine zweite Steuerung sicherte daneben, eine zweite Seite läge über dem Blatt.
hits=$(grep -rnE '(^|[^A-Za-z.])(KraftSteuerung|KraftView)\(' App --include='*.swift' | grep -vE '^App/Kern/(RootView\.swift:[0-9]+: *case \.kraft\(let control\): KraftView\(control: control\)$|Seitenfolge\.swift:)|^App/Bereiche/Training/TrainingAblauf\.swift:[0-9]+: *let new = KraftSteuerung\(')
[ -n "$hits" ] && report "Zweites laufendes Training oder zweite Trainingsseite. Lösung: TrainingAblauf.shared.start(…) und open() benutzen, das Blatt zeigt RootView." "$hits"
# Verschwinden Daten oder kommen andere, brächte das nächste Sichern das Training dort zurück.
hits=$(awk '/^    [^ ].*func / { name = $0; left = 0 } /^ *TrainingAblauf\.shared\.leave\(\)/ { left = 1 } /dataGeneration \+= 1/ && !left { print FILENAME ":" FNR ": " name }' App/Kern/AppModel.swift)
[ -n "$hits" ] && report "Andere Daten, während ein Training offen ist. Lösung: vor dataGeneration += 1 TrainingAblauf.shared.leave() aufrufen." "$hits"
hits=$(grep -nE '\.sessions.*append|list\.append|\$0\.append\((current|session|done)' App/Bereiche/Training/KraftSteuerung.swift)
[ -n "$hits" ] && report "Die Steuerung legt ein Training neu an, ein gelöschtes käme so zurück. Lösung: updateOpen(…) ersetzt nur, was noch offen dasteht." "$hits"
hits=$(grep -rnE 'UserDefaults|@SceneStorage|@AppStorage' App/Bereiche/Training --include='*.swift' | grep -vE '@AppStorage\("training\.(stange|scheiben)"\)')
[ -n "$hits" ] && report "Zustand eines Trainings neben seiner Datei. Lösung: in StrengthSession oder LiveTraining ablegen, dann übersteht er den Neustart und verschwindet beim Löschen." "$hits"
# Verglichen, verneint oder als Liste: `!= .warmup`, `.warmup !=`, `!(… == .warmup)`, `![.warmup].contains(…)`, `[.work, .drop].contains(…)`.
kinds='(SetKind)?\.(warmup|cooldown)([^A-Za-z]|$)'
hits=$(grep -rnE "!=[[:space:]]*$kinds|(SetKind)?\.(warmup|cooldown)[[:space:]]*!=|![[:space:]]*\([^()]*==[[:space:]]*$kinds|![[:space:]]*\[[^]]*$kinds|\[[^]]*\.(work|drop|failure)([^A-Za-z][^]]*)?\][[:space:]]*\.contains" "${src[@]}" --include='*.swift')
[ -n "$hits" ] && report "Eigene Regel, welcher Satz als Arbeit zählt. Lösung: SetKind.countsAsWork, sonst zählt Abkühlen an dieser Stelle mit." "$hits"

# Was nach außen geht (Aktionen, Export für die eigene KI, Vertrag mit dem Server), kennt nur den eigenen Datentyp aus dem Modul
# LichtstandAktionen. Gefüllt wird er allein in Fuellung.swift. Die Regel greift, sobald es eine der Stellen gibt.
actions=Packages/LichtstandKit/Sources/LichtstandAktionen
outside=()
for path in "$actions" App/Kern/{ActionHost.swift,Server} App/Bereiche/Verbinden App/Bereiche/Assistent/{CoachKontext,Esskorb,FotoAnhang}.swift App/Bereiche/Tagebuch/EssenSchaetzung.swift "$kit"/Daten/Conversation.swift Vertrag; do [ -e "$path" ] && outside+=("$path"); done
hits=$(grep -rnE 'bloodGlucose|systolic|diastolic|bloodPressure' "${outside[@]}")
[ -n "$hits" ] && report "Blutzucker oder Blutdruck an einer Stelle, die nach außen geht. Lösung: weglassen, diese Werte verlassen die App nie." "$hits"
# Dort ist auch jeder Name mit Wecker oder Weckzeit verboten, und der Plan für die Nacht samt Energie danach: Beides folgt dem Wecker.
# Erlaubt ist der Plan nur in Fuellung.swift, das die Uhrzeiten entfernt, in ActionContext.swift, wo sie deshalb fehlen dürfen, und in CoachKontext.swift.
hits=$(grep -rnE "$alarm" "${outside[@]}"; grep -rniE 'alarm|wecker|weckzeit' "${outside[@]}" --include='*.swift' | grep -vE '/(Fuellung|CoachKontext)\.swift:'
  grep -rnE '(^|[^A-Za-z])(tonight|TonightPlan|forecast)([^A-Za-z]|$)' "${outside[@]}" --include='*.swift' | grep -vE '/(Fuellung|ActionContext|CoachKontext)\.swift:')
hits=$(sed '/^$/d' <<<"$hits" | sort -u)
[ -n "$hits" ] && report "Wecker an einer Stelle, die nach außen geht. Lösung: weglassen, die Weckzeit bleibt auf iPhone und Uhr." "$hits"
hits=$(grep -rniE 'weck(er|zeit|ruf|t\b)|\balarm|alarm_|_alarm|klingel|schlummer|snooze|tonight|(heute|kommende|nächste) nacht|wake_?up|forecast' Vertrag)
[ -n "$hits" ] && report "Wecker im Vertrag. Lösung: aus Katalog oder Beispiel entfernen und Scripts/vertrag.sh neu ausführen." "$hits"
hits=$(grep -rnE '(^|[^A-Za-z])(DayRecord|UserProfile|EngineOutput|UserCollections|UserData|UserExport)([^A-Za-z]|$)' "$actions" --include='*.swift' | grep -v '^[^:]*/Fuellung\.swift:')
[ -n "$hits" ] && report "Sammeltyp in den Aktionen. Lösung: das einzelne Feld in ActionContext.swift ergänzen und nur in Fuellung.swift füllen." "$hits"
hits=$(grep -rniE 'zyklus|menstru|periode\b|eisprung|schwanger|verhütung|\b(cycle|ovulation|pregnan)|laborwert|phenoage|blutdruck|blutzucker|glucose|ferritin|cholesterin' Vertrag)
[ -n "$hits" ] && report "Geschützte Daten im Vertrag. Lösung: aus Katalog oder Beispiel entfernen und Scripts/vertrag.sh neu ausführen." "$hits"

# Als „selbst geschrieben“ gilt nur, was aus dem Eingabefeld kommt. Alles andere bereitet die App vor.
hits=$(grep -rnE '"[^"]*\bCoach\b[^"]*"' "${src[@]}" --include='*.swift')
[ -n "$hits" ] && report "„Coach“ in einem Text. Lösung: In der Oberfläche heißt er überall „Assistent“." "$hits"

hits=$(grep -rnE 'CoachQuestion\((typed|fixed|stored):' App --include='*.swift' | grep -vE '^App/Bereiche/Assistent/(AssistentView|CoachGespraech|Kanarie)\.swift:')
[ -n "$hits" ] && report "Vorbereiteter Text als eigene Frage. Lösung: CoachQuestion(about:dated:tags:) benutzen, dann bleiben nicht freigegebene Einträge auf dem iPhone." "$hits"

# Die Aufgabe eines Check-ins geht nur im Lauf hinaus, Karten holt nur der Vorrat: Dort stehen Zustimmung, Beispieldaten und die Grenze je Tag.
hits=$(grep -rnE 'CoachQuestion\(checkIn:' App --include='*.swift' | grep -vE '^App/Bereiche/Assistent/(CheckInLauf|CoachGespraech|Kanarie)\.swift:'
  grep -rnE 'CardServer|CardBrief' App --include='*.swift' | grep -vE '^App/(Kern/Server/Kartenvorrat|Bereiche/Assistent/Kanarie)\.swift:')
[ -n "$hits" ] && report "Check-in oder Karten an der Prüfung vorbei. Lösung: Gespraeche.open(_:_:) oder Kartenvorrat.refresh benutzen." "$hits"
# Mitteilungen stehen auf dem Sperrbildschirm. Name und Text eines Check-ins kommen fertig geprüft aus CheckInNotice.
hits=$(grep -nE 'content\.|shareable|\.task([^A-Za-z(]|$)|checkIn\.title' App/Kern/CheckInMitteilungen.swift | grep -vE ':  *content\.title = notice\.title; content\.body = CheckInNotice\.body; content\.sound = \.default$')
[ -n "$hits" ] && report "Eigener Text in der Mitteilung eines Check-ins. Lösung: nur notice.title und CheckInNotice.body zeigen." "$hits"

# Der Mitteilungsdienst von iOS hält jeden Aufruf auf, bis er antwortet. Auf dem Hauptthread stünde die App so lange still, auch beim Start.
# Deshalb ist schon der Name verboten, außer beim Anmelden des Empfängers und in dessen beiden Methoden, die ihn nur übergeben bekommen.
hits=$(grep -rnE 'UNUserNotificationCenter([^A-Za-z]|$)' "${src[@]}" --include='*.swift' | grep -vE '^App/Kern/Mitteilungsdienst\.swift:|^App/LichtstandApp\.swift:[0-9]+: *UNUserNotificationCenter\.current\(\)\.delegate = ForegroundNotices\.shared$|^App/Kern/ForegroundNotices\.swift:[0-9]+: *func userNotificationCenter\(_ center: UNUserNotificationCenter, '
  grep -HnE '(^|[^A-Za-z])center([^A-Za-z:]|$)' App/Kern/ForegroundNotices.swift)
[ -n "$hits" ] && report "Direkter Aufruf des Mitteilungsdienstes, er kann die App anhalten. Lösung: Mitteilungsdienst benutzen." "$hits"

# Claude antwortet nur über unseren Server, dessen Adresse aus der Bau-Einstellung kommt. Ins Netz für Claude geht nur ServerClient.swift.
hits=$(grep -rnE 'api\.anthropic\.com|x-api-key|anthropic-version|sk-ant-' "${src[@]}" Vertrag Config --include='*' | grep -v 'https://www.anthropic.com/legal')
[ -n "$hits" ] && report "Direkter Weg zu Anthropic. Lösung: ServerCall benutzen, die App kennt keinen Schlüssel." "$hits"
hits=$(grep -rnE '[a-z0-9]{8,}\.supabase\.(co|in)|sb_(publishable|secret)_|eyJhbGciOi' . --include='*.swift' --include='*.xcconfig' --include='*.plist' --include='*.yml' --include='*.md' --include='*.json' --exclude='Local.xcconfig' --exclude-dir=build --exclude-dir=.build)
[ -n "$hits" ] && report "Adresse oder Schlüssel des Servers im Repo. Lösung: nach Config/Local.xcconfig (SERVER_HOST, SERVER_KEY)." "$hits"
hits=$(grep -rnE 'ServerTransport|URLSession|URLRequest' App/Kern/Server App/Bereiche/Verbinden App/Bereiche/Assistent App/Bereiche/Tagebuch/EssenSchaetzung.swift "$actions" --include='*.swift' | grep -vE '^(App/Kern/Server/(ServerClient|NachgestellterServer)|Packages/LichtstandKit/Sources/LichtstandAktionen/Gespraech/ServerSession)\.swift:')
[ -n "$hits" ] && report "Netzzugriff am Server vorbei. Lösung: über ServerZugang.shared.session, dort wird die Zustimmung geprüft." "$hits"

# Suche im Netz: Gefundenes ist fremder Text. Es steht nur auf seiner Karte und kommt in keine Anfrage, deshalb kennen Gespräch und Verlauf die Typen gar nicht.
guarded "Text aus dem Netz" '(^|[^A-Za-z])Web(Findings|Source|Address|Text)([^A-Za-z]|$)' "Gefundenes bleibt in ResearchCard und erscheint nur in RechercheKarte." \
  "$kit"/Daten/{WebFindings,ResearchCard}.swift "$actions"/Gespraech/ResearchServer.swift App/Bereiche/Assistent/Recherche{Karte,Beispiel}.swift
guarded "Karte zur Suche im Netz" '(^|[^A-Za-z])ResearchCard([^A-Za-z]|$)' "Aus der Karte geht nur die Frage hinaus, über CoachGespraech.search." \
  "$kit"/Daten/{ResearchCard,Conversation}.swift "$actions"/Gespraech/ResearchServer.swift App/Bereiche/Assistent/{Recherche,RechercheKarte,RechercheBeispiel,CoachGespraech,Gespraeche}.swift
guarded "Anfrage an die Suche im Netz" 'ResearchServer\.search|ServerCall\.research|open\(\.research' "CoachGespraech.search benutzen, dort steht auf der Karte, was hinausgeht." \
  "$actions"/Gespraech/ResearchServer.swift App/Bereiche/Assistent/{Recherche,Kanarie}.swift
guarded "Auswertungen im Bereich Fitness" 'TrainingAnalysis|LoadBalance|Muscle(Status|Group)|Endurance(Entry|Summary)|Strength(Entry|Period)|ExerciseTrend|\.analysis([^A-Za-z]|$)' "Belastung je Art, Muskeln, Ausdauer und Krafttraining stehen nur in App/Bereiche/Training. Wer etwas davon an Assistent, eigene KI, Server oder Export geben will, braucht dafür zuerst eine Entscheidung." \
  App/Bereiche/Training/ App/Kern/Pruefansicht.swift "$kit"/Berichte/Auswertung.swift "$kit"/Daten/Koerperformen.swift "$kit"/Rechnung/{Engine,Belastungsbereich,Muskelgruppen,Zeitraumwerte}.swift
guarded "Begonnener Trainingsplan" 'planDraft|PlanDraft([^A-Za-z]|$)' "Der Entwurf steht nur in „Plan erstellen“. An Claude geht er über PlanOrder, dort sind Notizen weg und Geschütztes bleibt hier." \
  "$kit"/Planbau/PlanEntwurf.swift "$kit"/Daten/{Ablage,EigeneDaten}.swift "$actions"/Gespraech/Planauftrag.swift \
  App/Bereiche/Training/{TrainingBasis,PlanBauen,PlanFragen,PlanEntstehung,PlanVorschau,PlanSelbst,PlanBeispiel}.swift
guarded "Auftrag für einen Plan mit KI" '(^|[^A-Za-z])PlanOrder\(|PlanServer\.make|open\(\.plan|listen\(\.plan' "Nur PlanEntstehung sendet ihn, nach der Zustimmung und nach der Prüfung des Wunsches." \
  "$actions"/Gespraech/{Planauftrag,PlanServer}.swift App/Bereiche/Training/PlanEntstehung.swift App/Bereiche/Assistent/Kanarie.swift
guarded "Zeilen einer ausgeführten Planänderung" 'shownLines|ranUnasked' "Sie nennen auch geschützte Namen und stehen nur im Verlauf auf diesem iPhone: ActionRunner schreibt sie, Aktionszeile zeigt sie." \
  "$kit"/Daten/ChangeLog.swift "$actions"/Aktionen/ActionRunner.swift App/Bereiche/Assistent/Aktionszeile.swift
guarded "Hinweis in der Stimme der Persönlichkeit" '\.wording([^A-Za-z]|$)|BriefingVoice' "Die Fassung ist nur zum Anzeigen auf der Übersicht. Alles andere nimmt title und text des Briefing." \
  App/Bereiche/Heute/Hinweise.swift Packages/LichtstandKit/Sources/LichtstandKit/Rechnung/Hinweisstimmen.swift
hits=$(grep -rnE 'HinweisStapel\(.*persona:|HinweisStapel\([^)]*$' App --include='*.swift' | grep -v '^App/Bereiche/Heute/HeuteView\.swift:')
[ -n "$hits" ] && report "Hinweise in der Persönlichkeit außerhalb der Übersicht. Lösung: HinweisStapel ohne persona: benutzen (in einer Zeile), dort steht der neutrale Text." "$hits"
hits=$(grep -rn 'voiceSample' App --include='*.swift' | grep -v '^App/Bereiche/Assistent/PersoenlichkeitView\.swift:')
[ -n "$hits" ] && report "Beispiel mit erfundenen Werten. Lösung: Briefing.voiceSample steht nur bei der Auswahl der Persönlichkeit." "$hits"
hits=$(grep -rnE '\.search\((id|message)' App --include='*.swift' | grep -v '^App/Bereiche/Assistent/RechercheKarte\.swift:[0-9]*: *Button {')
[ -n "$hits" ] && report "Suche im Netz ohne Antippen. Lösung: Nur der Knopf „Suchen“ in RechercheKarte startet sie." "$hits"
hits=$(grep -nE 'Link\(|markdown|AttributedString|LocalizedStringKey|AsyncImage|URL\(string' App/Bereiche/Assistent/RechercheKarte.swift)
[ -n "$hits" ] && report "Fremder Text mit Link, Bild oder Auszeichnung. Lösung: Text.ganz mit fertigem String, geöffnet wird nur WebAddress.url." "$hits"

# Eine neue Datenart in der festen Liste ließe nach dem Update alle Seiten so aussehen, als wäre Apple Health nie verbunden worden.
gate=Packages/LichtstandKit/Sources/LichtstandHealth/HealthGateway.swift
[ "$(sed -n -e '/static let meal: /,/^    ]$/p' -e '/static var share: Set/,/^    }$/p' -e '/static var first: Set/,/^    }$/p' "$gate" | git hash-object --stdin)" = fc018bb7f793a1ec272b62878ec5753cc6f2b340 ] \
  || report "Die Datenarten der ersten Fassung sind geändert (HealthTypes.first, share oder meal). Lösung: neue Datenarten zum Lesen in HealthTypes.added eintragen. Eine neue zum Schreiben braucht erst denselben Weg in HealthGateway.access(), dann hier die neue Prüfsumme." "$gate"

# Eine Fassung des Vertrags, die ein Server kennt oder die auf main liegt, ändert sich nie mehr. Ohne main (Kopie, erster Klon) entfällt der Vergleich damit.
for item in aktionen.json:contract:ActionCatalog.swift bereiche.json:schema:AreaExport.swift; do
  IFS=: read -r file key place <<<"$item"
  number() { grep -m1 -E "^  \"$key\" : [0-9]+" | tr -dc 0-9; }
  # Diese Fassungen kennt ein Server. Sie gelten auch ohne main und solange dort noch eine andere Nummer liegt.
  case $file:$(number <"Vertrag/$file") in
    aktionen.json:1) known=e228b4e523587779347204b55517d29a101ae3f8 ;; aktionen.json:8) known=34080492dbeb3c0f5fe859354346eb03dabf0f7c ;;
    bereiche.json:1) known=48a3c32e428209badf9e25af3f96820682324adc ;; bereiche.json:2) known=a81f59bf295cde6cb3c25db527ab8aff7b4cf0de ;; *) known= ;;
  esac
  if [ -n "$known" ]; then
    [ "$(git hash-object "Vertrag/$file")" != "$known" ] \
      && report "Vertrag geändert, Nummer nicht. Lösung: \"$key\" in $place erhöhen, dann Scripts/vertrag.sh und die Prüfsumme der neuen Nummer hier eintragen." "Vertrag/$file"
    continue
  fi
  old=$(git -c safe.directory='*' show "origin/main:Vertrag/$file" 2>/dev/null) || continue
  [ "$(number <<<"$old")" = "$(number <"Vertrag/$file")" ] && [ "$old" != "$(<"Vertrag/$file")" ] \
    && report "Vertrag geändert, Nummer nicht. Lösung: \"$key\" in $place erhöhen, dann Scripts/vertrag.sh." "Vertrag/$file"
done

# Swift findet Typnamen nur über die Importe derselben Datei, LichtstandKit reicht Foundation nicht weiter. Das zeigt sonst erst der Bau in Xcode.
# Kommentare und Zeichenketten zählen nicht. Bringt ein weiteres Framework von Apple Foundation mit, kommt es in `bringt`.
hits=$(find . -name '*.swift' -not -path '*/.*' -not -path './build/*' -print0 | xargs -0 awk '
  BEGIN {
    bringt = " Foundation SwiftUI UIKit WatchKit WidgetKit XCTest HealthKit UserNotifications ActivityKit AlarmKit AppIntents AVFoundation WatchConnectivity CoreLocation CoreMotion Vision VisionKit PhotosUI FoundationModels EventKit "
    typen = "Date|DateInterval|DateComponents|DateFormatter|Calendar|TimeZone|TimeInterval|Locale|URL|URLComponents|URLRequest|URLSession|Data|UUID|FileManager|JSONEncoder|JSONDecoder|JSONSerialization|UserDefaults|Bundle|ProcessInfo|NotificationCenter|Decimal|CharacterSet|IndexSet|NumberFormatter|LocalizedError|NSError|NSRegularExpression|NSLock"
  }
  function melde() { if (typ != "" && !ok) print datei ":" zeile ": " typ }
  FNR == 1 { melde(); datei = FILENAME; sub(/^\.\//, "", datei); typ = ""; ok = 0; text = 0; block = 0 }
  {
    s = $0
    # Mehrzeilige Zeichenketten: Nur was davor oder dahinter steht, ist Code.
    n = split(s, stueck, "\"\"\""); s = ""
    for (i = 1; i <= n; i++) { if (i > 1) text = !text; if (!text) s = s " " stueck[i] }
    gsub(/"([^"\\]|\\.)*"/, " ", s)
    if (block) { if (!match(s, /\*\//)) next; s = substr(s, RSTART + 2); block = 0 }
    gsub(/\/\*([^*]|\*+[^*\/])*\*+\//, " ", s)
    sub(/\/\/.*/, "", s)
    if (match(s, /\/\*/)) { s = substr(s, 1, RSTART - 1); block = 1 }
    if (s ~ /^ *(@[A-Za-z_]+(\([a-z]+\))? +)*((public|package|internal|private|fileprivate) +)?import /) {
      sub(/.*import +((struct|class|enum|protocol|func|typealias|var|let) +)?/, "", s); sub(/[^A-Za-z_].*/, "", s)
      if (index(bringt, " " s " ")) ok = 1
    } else if (typ == "" && match(" " s " ", "[^A-Za-z0-9_.](" typen ")[^A-Za-z0-9_]")) { typ = substr(" " s " ", RSTART + 1, RLENGTH - 2); zeile = FNR }
  }
  END { melde() }')
[ -n "$hits" ] && report "Typ aus Foundation ohne Import. Lösung: „import Foundation“ in die genannte Datei schreiben." "$hits"

# `minX`, `maxY`, `CGPoint.zero` und Ähnliches bringt auf dem Mac erst CoreGraphics mit, unter Linux schon Foundation. Der Rechenkern baut hier also und dort nicht.
hits=$(grep -rnE '\bCGRect\b|\.(min|mid|max)[XY]\b|\bCG(Point|Size|Vector)(\.zero\b|\(\))' Packages/LichtstandKit/Sources/{LichtstandKit,LichtstandAktionen} --include='*.swift' || true)
[ -n "$hits" ] && report "Aus CoreGraphics im Rechenkern, das baut nur unter Linux. Lösung: Kanten und Punkte als Double rechnen, Nullwerte als CGPoint(x: 0, y: 0) oder CGSize(width: 0, height: 0) schreiben." "$hits"

# `#expect(round.roll("a"))` übersetzt nicht, wenn `roll` sein Ziel ändert und der Aufruf allein dasteht. Mit `&&` oder `==` dahinter geht es.
# Die Namen kommen aus dem Code, gemeldet wird nur ein `var` aus derselben Datei.
aendernd=$(grep -rhoE 'mutating func [A-Za-z]+' Packages App --include='*.swift' | awk '{ print $3 }' | sort -u | paste -sd'|' -)
hits=$(find Packages/*/Tests -name '*.swift' -print0 | AENDERND="$aendernd" xargs -0 perl -ne '
  push @{ $f{$ARGV} }, [$., $_, $1] while /#(?:expect|require)\((?:try )?([a-z]\w*)(?:\.\w+)*\.(?:$ENV{AENDERND})(\((?:[^()]++|(?2))*\))\s*[,)]/g;
  $var{$ARGV}{$1} = 1 while /\bvar ([a-z]\w*)\b/g;
  close ARGV if eof;
  END { for my $d (sort keys %f) { for (@{ $f{$d} }) { my ($n, $z, $name) = @$_; print "$d:$n: $z" if $var{$d}{$name} } } }')
[ -n "$hits" ] && report "Der Aufruf in #expect ändert sein Ziel, das übersetzt nicht. Lösung: vorher in eine Konstante legen oder eine Funktion im Test darum bauen." "$hits"

# Dasselbe für jeden öffentlichen Typ aus dem Paket, etwa `Theme`, `Haptic` oder `ClaudeConsent`. In App, Uhr und Widgets fiele es sonst erst beim Bauen auf dem Mac auf.
hits=$(perl Scripts/importe.pl App Watch Widgets WatchWidgets WidgetsAnsichten KomplikationAnsichten WidgetsGemeinsam KraftKnoepfe UITests Packages/LichtstandKit/Sources/* 2>&1)
[ -n "$hits" ] && report "Typ aus dem Paket ohne Import. Lösung: „import …“ mit dem genannten Modul in die Datei schreiben." "$hits"
hits=$(Scripts/importe-test.sh)
[ $? != 0 ] && report "Scripts/importe.pl prüft falsch. Lösung: Skript oder Beispiele in Scripts/importe-test.sh anpassen." "$hits"

# Zwei Zweige legen denselben Namen an, Git nimmt beide ohne Konflikt: Das fiele erst beim Bauen auf dem Mac auf.
# In der CI gehört der Ordner einem anderen Benutzer: Ohne `safe.directory` nennt Git dort keine Datei, und die Prüfung liefe leer durch.
sources() { git -c safe.directory='*' ls-files -z '*.swift'; }
[ "$(sources | tr -cd '\0' | wc -c)" -gt 100 ] || report "Git nennt keine Swift-Dateien, doppelte Namen fielen nicht auf. Lösung: Rechte am Ordner oder safe.directory prüfen." "git ls-files"
hits=$(sources | xargs -0 -n 150 -P 4 perl Scripts/doppelt.pl 2>&1)
[ -n "$hits" ] && report "Derselbe Name zweimal im selben Block, das übersetzt nicht. Lösung: eine der beiden Zeilen entfernen oder umbenennen." "$hits"
hits=$(Scripts/doppelt-test.sh)
[ $? != 0 ] && report "Scripts/doppelt.pl prüft falsch. Lösung: Skript oder Beispiele in Scripts/doppelt-test.sh anpassen." "$hits"

# Gelöschtes geht nur dann mit keinem alten Gespräch mehr hinaus, wenn die Gespräche von jeder neuen Zeile im Gedächtnis erfahren.
# Das prüft kein Test im Kern, deshalb muss der Aufruf an der einen Stelle stehen, durch die jede Änderung läuft, und kein Weg daran vorbei führen.
body() { awk -v name="$1" 'index($0, "func " name) { on = 1 } on { print } on && /^    }/ { exit }' App/Kern/AppModel.swift | grep -vE '^ *//'; }
grep -q 'Gespraeche\.shared\.know(' <<<"$(body 'update<')" && grep -q 'catchUp(.*memories: data\.memories\.lines' <<<"$(body recoverActions)" \
  || report "Gespräche erfahren nichts von neuen Zeilen im Gedächtnis. Lösung: Gespraeche.shared.know in AppModel.update und catchUp(with:memories:) in recoverActions aufrufen." App/Kern/AppModel.swift
hits=$(grep -rnE '(userData\.change|changeUserData).*[.](memories|editable)' App --include='*.swift')
[ -n "$hits" ] && report "Gedächtnis an AppModel.update vorbei geändert. Lösung: model.update benutzen, sonst erfahren die Gespräche nichts davon." "$hits"

# Liest eine Änderung das Modell, während `userData` selbst offen ist, stürzt die App ab (doppelter Zugriff). Der Bau merkt das nicht.
hits=$(grep -nE '\(&userData\)|userData\.change\(path' App/Kern/AppModel.swift | grep -v 'Pruefansicht\.keepOnlyWatch(&userData); Pruefansicht\.coverAge(&userData)$')
for name in 'update<' 'changeUserData('; do
  text=$(body "$name")
  grep -q 'var new = userData' <<<"$text" && grep -qE '^ +changing \{ change\(&(value|new)\) \}$' <<<"$text" || hits+=$'\n'"$name"
done
[ -n "$hits" ] && report "Änderung direkt an userData, sie stürzt ab, sobald sie das Modell liest, oder ohne Schutz vor einer zweiten darin. Lösung: in update und changeUserData eine Kopie in „changing { … }“ ändern und danach zurückschreiben (var new = userData)." "$hits"

# Der Kalender des iPhones: Nur eine Datei öffnet ihn. Sonst ließe sich an Zustimmung, Beispieldaten und der gespeicherten Kennung vorbei lesen oder löschen.
# `KalenderEchtprobe` gibt es nur im Debug-Bau für den Simulator: Sie prüft diese Datei am echten Kalender.
dienst=App/Kern/Kalender/KalenderDienst.swift probe=App/Kern/Kalender/KalenderEchtprobe.swift
[ -e "$dienst" ] || report "Datei fehlt. Lösung: dienst in Scripts/pruefe.sh anpassen." "$dienst"
[ "$(head -1 "$probe")" = "#if DEBUG" ] && [ "$(tail -1 "$probe")" = "#endif" ] || report "Die Probe am echten Kalender gehört ganz in „#if DEBUG“." "$probe"
hits=$(grep -rnE 'import EventKit|(^|[^A-Za-z])EK[A-Z][A-Za-z]+|EventKitDienst\(' . --include='*.swift' --exclude-dir=build --exclude-dir=.build | sed 's#^\./##' | grep -vE "^$dienst:|^$probe:|^App/Kern/Kalender/KalenderZugang\.swift:[0-9]+: *let dienst = EventKitDienst\(\)$")
[ -n "$hits" ] && report "EventKit außerhalb von $dienst. Lösung: KalenderZugang.shared benutzen, dort werden Zustimmung, Auswahl und Beispieldaten geprüft." "$hits"
# Ort, Teilnehmer, Notizen und Adresse liest die App nie. Notiz und Link gibt es nur an den eigenen Einträgen, in genau zwei Zeilen.
hits=$(grep -nE '\.(location|structuredLocation|attendees|organizer|hasNotes|hasAttendees|notes|url|virtualConference|birthdayContactIdentifier)([^A-Za-z]|$)' "$dienst" \
  | grep -vE '^[0-9]+: *(private static func unit\(_ event: EKEvent\) -> UUID\? \{ PlanEntry\.unit\(link: event\.url\?\.absoluteString, note: event\.notes\) \}|event\.url = URL\(string: entry\.link\); event\.notes = entry\.note)$')
[ -n "$hits" ] && report "Mehr als Beginn, Ende und Titel aus dem Kalender. Lösung: weglassen, die Zustimmung nennt nur das." "$hits"
# Der eigene Kalender wird nur an seiner Kennung erkannt. Der Name dient allein dem Hinweis vor dem Anlegen.
hits=$(grep -rnE '(title|name) *(==|!=)|(==|!=) *(KalenderZugang\.name|Self\.name|"Lichtstand")' App/Kern/Kalender App/Bereiche/Einstellungen/KalenderView.swift "$actions"/Kalender --include='*.swift' --exclude=KalenderEchtprobe.swift \
  | grep -vE '\$0\.title == "iCloud"|var hasNamesake: Bool|isPlain && day == entry\.day && title == entry\.title')
[ -n "$hits" ] && report "Kalender am Namen erkannt. Lösung: PlanCalendar.ownCalendar benutzen, sonst trifft das Löschen einen fremden Kalender." "$hits"
# Was der Kalender „Lichtstand“ bekommt, landet vielleicht in iCloud: nur Pläne, und nie die Beispieldaten.
grep -qE 'let plans = model\.calendarPlans$' App/Kern/Kalender/KalenderZugang.swift && grep -qE 'var calendarPlans: .*isLoaded && !isErasing \? userData\.ownPlans\(planReading\)' App/Kern/AppModel.swift && grep -q 'KalenderZugang\.shared\.dataChanged()' <<<"$(body 'save()')" \
  || report "Der Kalender folgt nicht mehr nur den eigenen Plänen. Lösung: AppModel.calendarPlans benutzen und KalenderZugang.shared.dataChanged() in AppModel.save() aufrufen." App/Kern/AppModel.swift
# Endet die App mitten im Löschen, fände der nächste Start keinen Plan und nähme die Trainings aus dem Kalender.
[ "$(grep -oE 'KalenderZugang\.shared\.forget|store\.erase' <<<"$(body 'eraseAll()')" | head -1)" = KalenderZugang.shared.forget ] \
  || report "Der Kalender erfährt zu spät vom Löschen. Lösung: KalenderZugang.shared.forget() in eraseAll vor store.erase aufrufen." App/Kern/AppModel.swift
# Den Satz im Rechte-Dialog von iOS sieht auch, wer eine App ohne Server hat.
grep -q "Claude" App/Info.plist && report "Claude im Rechte-Dialog. Lösung: neutral schreiben und den Dienst außerhalb des iPhones trotzdem nennen." App/Info.plist
# Essen ist überall ruhig: Pink steht nur noch für Zyklus, Apple Health und das Makro Protein.
hits=$(grep -nE 'Theme\.food|ramp: \.food|Ramp\.food' App/Bereiche/Tagebuch/*.swift App/Bereiche/Assistent/Esskorb.swift)
[ -n "$hits" ] && report "Pink beim Essen. Lösung: Theme.nutrition für Werte, sonst .main, .lichtForm() und Theme.text ohne eigene Farbe." "$hits"
# Ein Bedientest darf nicht davon abhängen, wann der Lauf beginnt: Um Mitternacht wechselte mittendrin der Tag.
hits=$(grep -rnE 'launchEnvironment|environment: *\[[":]|\.formatted\(|Calendar\.current' UITests --include='*.swift' | grep -v '^UITests/Hilfen\.swift:')
[ -n "$hits" ] && report "Bedientest nach der Uhr des Rechners. Lösung: Bediener ohne environment starten (dann ist es später Vormittag) oder Bediener.noon, evening, beforeMidnight nehmen, ein Datum schreibt Bediener.written." "$hits"
# Feste Zeiten im Nachgestellten sind eine Wette darauf, wie schnell der Mac bedient. Kurze Takte bis 100 ms sind keine.
hits=$({ grep -nE 'Task\.sleep|timeIntervalSince\(|asyncAfter|Thread\.sleep' App/Kern/Server/Nachgestellt*.swift App/Kern/Kalender/Nachgestellt*.swift App/Bereiche/Assistent/CheckInBeispiel.swift | grep -vE 'Task\.sleep\(for: \.milliseconds\(([0-9]{1,2}|100)\)\)'
  grep -nE '(isHeld|isSlow).*Task\.sleep' App/Kern/AppModel.swift | sed 's#^#App/Kern/AppModel.swift:#'
  grep -rnE 'sleep\(.*(Date\(\)|timeIntervalSince)' UITests --include='*.swift' | grep -v '^UITests/Hilfen\.swift:'; })
[ -n "$hits" ] && report "Feste Dauer im Nachgestellten oder im Test. Lösung: in der App mit Halt.….wait() anhalten, im Test mit Bediener.release(.…) weiterlaufen lassen, Fristen mit „lichtstand.uhr.vor“." "$hits"
# Einen Tipp, den der Simulator verliert, erkennt nur Bediener.tap. In einem Fenster von iOS (Springboard) sieht die App keine Berührung, dort direkt.
hits=$(grep -rnE '\.tap\(\)' UITests --include='*.swift' | grep -v '^UITests/Hilfen\.swift:' | grep -v 'allow\.tap()')
[ -n "$hits" ] && report "Tipp ohne Prüfung, ob er ankam. Lösung: user.tap(element) statt element.tap()." "$hits"
# UITests übersetzt nur der Mac. Den Block „hat gewirkt“ gibt es nur für ein Element, mit Text wäre es dort ein Baufehler.
hits=$(grep -rnE '\.tap\("[^"]*"(, in: [^)]*)?\) *\{' UITests --include='*.swift')
[ -n "$hits" ] && report "user.tap(\"…\") nimmt keinen Block. Lösung: user.tap(user.element(\"…\", in: .button)) { … }." "$hits"
# Texte, die es so nicht mehr gibt oder die etwas anderes treffen: rot erst nach Stunden auf dem Mac oder, schlimmer, grün ohne zu prüfen.
hits=$(grep -rnE '\.tap\("(Freies Training|Ganzkörper [AB] starten)"' UITests --include='*.swift')
[ -n "$hits" ] && report "Die Startseite hat diesen Knopf nicht mehr. Lösung: user.startTraining(\"Ganzkörper A\"), ohne Routine user.startTraining(nil)." "$hits"
hits=$(grep -rnE '\.tap\([a-z]+\.app\.buttons\["Fertig"\]' UITests --include='*.swift')
[ -n "$hits" ] && report "Bei offener Tastatur trifft das deren Taste „Fertig“. Lösung: user.button(\"Fertig\")." "$hits"
hits=$(grep -rnE "(CONTAINS|BEGINSWITH|ENDSWITH)(\[c\])? '[^']* (min|kg|km|Satz|Sätze)\\b" UITests --include='*.swift')
[ -n "$hits" ] && report "Zahl und Einheit hält TrainingText.joined mit einem geschützten Leerzeichen zusammen, diese Suche findet nie etwas. Lösung: nach der Kennung suchen, z. B. user.trainings(…) oder user.entries(…)." "$hits"
# XCTest wartet vor dem ersten Blick rund eine Sekunde, auch wenn alles dasteht. Tippen und Schreiben warten danach ohnehin selbst.
hits=$(find UITests -name '*.swift' ! -name Hilfen.swift -print0 | xargs -0 perl Scripts/wartezeit.pl 2>&1)
[ -n "$hits" ] && report "Unnötige Sekunde vor dem Tippen. Lösung: element.isThere(within: …) statt element.waitForExistence(timeout: …). Vor einem Bild, einem abgelesenen Wert oder „ist nicht da“ bleibt waitForExistence." "$hits"
calls() { grep -oE '"lichtstand\.(beruehrt\.[ab]|haptik\.[ab]|da|bist\.du\.da)"' "$1" | sort -u; }
[ "$(calls App/Kern/Zuruf.swift | wc -l)" = 6 ] && [ "$(calls App/Kern/Zuruf.swift)" = "$(calls UITests/Hilfen.swift)" ] || report "Test und App rufen sich mit verschiedenen Namen. Lösung: „lichtstand.beruehrt.a“ und „.b“, „lichtstand.haptik.a“ und „.b“, „lichtstand.da“ und „lichtstand.bist.du.da“ angleichen." "App/Kern/Zuruf.swift, UITests/Hilfen.swift"
# Eine Meldung, die nach Sekunden verschwindet, verpasst ein Test auf einem langsamen Mac.
hits=$(perl -0777 -ne '
  while (/Task\.sleep\(for: \.seconds\((?:[^()\n]*\b(?:[2-9]|\d\d+)|pause\.remaining\(\))\)\)[^\n]*(?:\n[^\n]*){0,2}?\b(?:is[A-Z]\w* = false|\w+ = nil)/g) { my $n = 1 + (substr($_, 0, $-[0]) =~ tr/\n//); print "$ARGV:$n\n" }' $(find App -name '*.swift' ! -name Zuruf.swift))
[ -n "$hits" ] && report "Kurze Meldung mit fester Dauer. Lösung: await Kurzmeldung.wait(.seconds(…)), im Test nach dem Hinsehen Bediener.release(.meldung)." "$hits"
halts() { sed -n '/enum Halt: String/,/^ *}$/p' "$1" | grep -oE '^ *case [a-z, ]+' | sed 's/case//' | tr -d ' ' | tr ',' '\n' | sort; }
[ -n "$(halts App/Kern/Zuruf.swift)" ] && [ "$(halts App/Kern/Zuruf.swift)" = "$(halts UITests/Hilfen.swift)" ] || report "Test und App kennen verschiedene Halte, ein Ruf ginge ins Leere. Lösung: beide Listen „enum Halt“ angleichen." "App/Kern/Zuruf.swift, UITests/Hilfen.swift"
# Geht beim Umbau oder Zusammenführen ein Blatt verloren, setzt der Knopf davor nur noch einen Schalter, den niemand liest.
hits=$(find App Watch WatchWidgets Widgets WidgetsAnsichten KomplikationAnsichten -name '*.swift' -print0 | xargs -0 perl Scripts/tote-schalter.pl 2>&1)
[ -n "$hits" ] && report "Schalter ohne Wirkung, der Knopf dazu täte nichts. Lösung: das Blatt, Ziel oder die Bedingung dazu ergänzen (.sheet(isPresented: …)) oder den Schalter entfernen." "$hits"
# Kommt in einer Gruppe ein Knopf dazu, schließt iOS das offene Menü daneben (gemessen am 30.12.2026).
hits=$(perl -0777 -ne 's/"(?:[^"\\\n]|\\.)*"/"\"" . ("x" x (length($&) - 2)) . "\""/ge; while (/\bToolbarItemGroup\s*(\((?:[^()]++|(?1))*\))\s*(\{(?:[^{}]++|(?2))*\})/g) { my ($at, $bar) = ($-[0], $2); next unless $bar =~ s/\b(?:Menu|MehrMenu)\b\s*(?:\((?:[^()]++|\([^()]*\))*\))?\s*(\{(?:[^{}]++|(?1))*\})//g && $bar =~ /\b(?:if|switch)\b/; my $n = 1 + (substr($_, 0, $at) =~ tr/\n//); print "$ARGV:$n\n" }' $(find App -name '*.swift'))
[ -n "$hits" ] && report "Menü in einer Gruppe, in der etwas dazukommen kann: iOS schließt es dann. Lösung: jedem Knopf ein eigenes ToolbarItem geben, die Bedingung davor." "$hits"
# Knöpfe in Kopfleisten sind weiß, das „i“ unter Karten ist grau.
hits=$(perl -0777 -ne 's/"(?:[^"\\\n]|\\.)*"/"\"" . ("x" x (length($&) - 2)) . "\""/ge; while (/(?:\.toolbar|\bToolbarItem(?:Group)?)\s*(\((?:[^()]++|(?1))*\))?\s*(\{(?:[^{}]++|(?2))*\})/g) { my ($at, $bar) = ($-[2], $2); while ($bar =~ /\bInfoButton(\((?:[^()]++|(?1))*\))/g) { next if index($1, "isInBar: true") >= 0; my $n = 1 + (substr($_, 0, $at + $-[0]) =~ tr/\n//); print "$ARGV:$n\n" } }' $(find App -name '*.swift'))
[ -n "$hits" ] && report "Graues „i“ in einer Kopfleiste. Lösung: InfoButton(…, isInBar: true)." "$hits"
# Ein #require im anderen übersetzt Swift nicht, das zeigt sonst erst der Lauf auf GitHub.
hits=$(find Packages/LichtstandKit/Tests -name '*.swift' -print0 | xargs -0 perl -ne 'while (/#require(\((?:[^()]++|(?1))*\))/g) { if (index($1, "#require") >= 0) { print "$ARGV:$.: $_"; last } } close ARGV if eof')
[ -n "$hits" ] && report "Ein #require im anderen. Lösung: das innere vorher in eine Konstante." "$hits"

# Tagesnummer und Wochenbeginn sind `package`. Die App sieht sie nicht, das zeigte sonst erst der Bau auf dem Mac.
hits=$(grep -rnE '\b([a-z]\w*D|d)ay\.number\b|\b(today|yesterday|tomorrow|key)\.number\b|\b[a-z]\w*\.monday\b|DayKey(\.init)?\(number:' App Watch Widgets WatchWidgets WidgetsGemeinsam WidgetsAnsichten KomplikationAnsichten UITests --include='*.swift')
[ -n "$hits" ] && report "Tagesnummer oder Wochenbeginn (monday) außerhalb des Pakets, das übersetzt nicht. Lösung: Tage direkt vergleichen (a >= b), day.adding(-7) oder a.days(since: b)." "$hits"

# Ein Mac läuft nur für Teile aus der Liste in Scripts/teile.sh, eine vergessene Testklasse liefe nie.
hits=$(Scripts/teile.sh pruefen)
[ -n "$hits" ] && report "Testklassen und Teile passen nicht zusammen. Lösung: in Scripts/teile.sh in ALLE eintragen; läuft die Klasse in einem anderen Teil mit, in ZUSATZ und in Scripts/uitests.sh starten; hat der Teil keine Klasse, in ALLE, OHNE_KLASSE und in uitests.sh einen Zweig." "$hits"
hits=$(Scripts/teile.sh jobs)
[ -n "$hits" ] && report "Mac-Job, der bei jedem Push liefe. Lösung: „needs: kern“ und „if: needs.kern.outputs.liste != '[]'“ (oder die Matrix daraus) ergänzen." "$hits"
hits=$(Scripts/teile-test.sh)
[ $? != 0 ] && report "Scripts/teile.sh wählt falsch. Lösung: Skript oder Beispiele in Scripts/teile-test.sh anpassen." "$hits"
hits=$(Scripts/wiederholbar-test.sh)
[ $? != 0 ] && report "Scripts/wiederholbar.sh ließe einen Bedientest falsch neu laufen. Lösung: Skript oder Beispiele in Scripts/wiederholbar-test.sh anpassen." "$hits"

# Jede Bedienung hat genau eine Haptik aus dem Vokabular `Haptic`. Was als versorgt gilt, steht in Scripts/haptik.pl.
haptik=$(perl Scripts/haptik.pl Scripts/haptik-ausnahmen.txt App Packages/LichtstandKit/Sources/LichtstandUI 2>&1)
haptik_regel() { hits=$(sed -n "s/^$1: //p" <<<"$haptik"); [ -n "$hits" ] && report "$2" "$hits"; }
haptik_regel direkt "sensoryFeedback oder ein eigener FeedbackGenerator am Vokabular vorbei. Lösung: „.haptic(.select, trigger: …)“ oder „Haptic.select.play()“ mit einem Fall aus Haptic."
haptik_regel diagramm "chartXSelection als neue Stelle. Lösung: „.scrub(…)“ aus Streichen.swift, das bringt Strich, Punkt, Wert und Haptik mit."
haptik_regel still "Knopf mit einem Stil ohne Haptik. Lösung: „.buttonStyle(.tap)“ statt „.plain“ und „.borderless“, bei „.glass“ „Haptic.tap.play()“ in der Handlung."
haptik_regel knopf "Knopf ohne Haptik. Lösung: „Haptic.tap.play()“ an den Anfang der Handlung, bei NavigationLink „.arrivalHaptic()“ ans Ziel, oder ein eigener Stil wie „.tap“. Bringt sie ein Stil mit, den das Skript nicht sieht, steht direkt darüber „// Haptik: der Stil …“. Eine Meldung danach reicht nicht. Für Link „.linkHaptic()“, für PhotosPicker und Ähnliches „.openingHaptic()“."
haptik_regel stumm "Knopf bewusst ohne Haptik. Lösung: „nil“ weglassen. Jeder Tipp antwortet sofort, doppelte fängt HapticTouch ab. Nur wo „.haptic(…)“ am selben Knopf jeden Schritt spielt, bleibt „nil“."
haptik_regel geste "onTapGesture ohne Haptik. Lösung: „Haptic.tap.play()“ an den Anfang."
haptik_regel doppelt "Haptik doppelt, aus dem Stil und noch einmal am selben Knopf. Lösung: „play()“, „.haptic(…)“ oder „arrivalHaptic()“ weglassen oder den Stil abschalten, z. B. „.tap(nil)“."
haptik_regel stil "Eigener Knopfstil ohne Haptik. Lösung: „.pressHaptic(isPressed: configuration.isPressed)“ ans Ende."
haptik_regel auswahl "Auswahl, Stepper oder Löschen in der Liste ohne Haptik. Lösung: „selection: \$wert.haptic(.select)“, beim Stepper ebenso „value: \$wert.haptic(.select)“, bei „.onDelete“ „Haptic.tap.play()“ in den Aufruf, bei DatePicker „selection: \$tag.dayHaptic()“, bei DisclosureGroup „isExpanded: \$offen.haptic(.tap)“."
haptik_regel liste "Scripts/haptik-ausnahmen.txt nennt mehr, als es noch gibt. Lösung: dort die Zahlen senken, bei 0 0 0 die Zeile löschen."
grep -q '\.tippwache()' App/Kern/RootView.swift || report "Ohne die Tippwache spielen Zurück, Menüs und Textfelder nichts, und Knöpfe spielen doppelt. Lösung: „.tippwache()“ wieder an die Wurzel in RootView." "App/Kern/RootView.swift"
hits=$(grep -vE '^(direkt|diagramm|still|knopf|doppelt|stumm|stil|auswahl|geste|liste): ' <<<"$haptik" | grep .)
[ -n "$hits" ] && report "Scripts/haptik.pl ist gescheitert." "$hits"
hits=$(Scripts/haptik-liste.sh "${GITHUB_BASE_REF:-}")
case $hits in
  "") ;;
  HINWEIS:*) echo "$hits" ;;
  FEHLT:*) report "Der Zielzweig fehlt für den Vergleich von Scripts/haptik-ausnahmen.txt. Lösung: ihn vorher holen, siehe .github/workflows/ci.yml." "$hits" ;;
  *) report "Scripts/haptik-ausnahmen.txt ist gewachsen. Lösung: „scrub“ und Haptic benutzen, die Liste wird nur kleiner." "$hits" ;;
esac
hits=$(Scripts/haptik-test.sh)
[ $? != 0 ] && report "Scripts/haptik.pl prüft falsch. Lösung: Skript oder Beispiele in Scripts/haptik-test.sh anpassen." "$hits"

if command -v swiftc >/dev/null; then
  # Einzeln, weil Dateinamen in verschiedenen Targets doppelt vorkommen dürfen.
  out=$(find "${src[@]}" UITests -name '*.swift' -print0 | xargs -0 -n 1 -P 4 swiftc -frontend -parse 2>&1 | grep -E 'error:')
  [ -n "$out" ] && report "Syntaxfehler" "$out"
fi
[ $fail = 0 ] && echo "Alles in Ordnung."
exit $fail
