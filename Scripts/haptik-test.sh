#!/usr/bin/env bash
# Gegenproben für Scripts/haptik.pl: je Regel ein Fehler, der auffallen muss, und Richtiges, das nicht auffallen darf. Scripts/pruefe.sh ruft es auf.
# „haptik-test.sh gewachsen <alt> <neu>“ nennt Zeilen der Ausnahmeliste, die neu sind oder größere Zahlen haben.
set -uo pipefail
cd "$(dirname "$0")/.."
gewachsen() { awk 'NF != 4 || /^#/ { next } FILENAME == ARGV[1] { for (i = 2; i <= 4; i++) alt[$1, i] = $i; next } { for (i = 2; i <= 4; i++) if ($i > alt[$1, i] + 0) { print; next } }' "$1" "$2"; }
[ "${1:-}" = gewachsen ] && { gewachsen "$2" "$3"; exit; }

dir=$(mktemp -d); trap 'rm -r "$dir"' EXIT
mkdir "$dir/App"; fail=0

# Aufruf: fall <erwartete Regeln, mit Leerzeichen> <Swift> [Zeile der Ausnahmeliste ohne Datei]
fall() {
  local got
  printf '%s\n' "$2" >"$dir/App/Probe.swift"
  echo "${3:+$dir/App/Probe.swift $3}" >"$dir/liste"
  got=$(perl Scripts/haptik.pl "$dir/liste" "$dir/App" 2>&1 | sed 's/:.*//' | sort -u | tr '\n' ' ' | sed 's/ $//')
  [ "$got" = "$1" ] || { echo "erwartet '$1', bekommen '$got': $2"; fail=1; }
}

# direkt
fall direkt 'Text("a").sensoryFeedback(.selection, trigger: day)'
fall "" 'Text("a").haptic(.select, trigger: day)   // statt sensoryFeedback'
# diagramm
fall diagramm 'Chart { }.chartXSelection(value: $x)'
fall "" 'Chart { }.chartXSelection(value: $x).sensoryFeedback(.selection, trigger: x)' "1 1 0"
fall "diagramm direkt" 'Chart { }.chartXSelection(value: $x).chartXSelection(value: $y).sensoryFeedback(.a, trigger: x).sensoryFeedback(.a, trigger: y)' "1 1 0"
# liste
fall liste 'Chart { }.scrub(points, at: $x)' "1 1 0"
# still
fall still 'Button { go() } label: { Text("a") }.buttonStyle(.plain)'
fall still 'Button("a") { go() }.font(.body).buttonStyle(.borderless)'
fall still 'Link("a", destination: url).buttonStyle(.glass)'
fall still 'VStack { Button("a") { go() } }.buttonStyle(.plain)'
fall "" 'Button("a") { Haptic.tap.play(); go() }.buttonStyle(.glass)'
fall "" 'Button { go() } label: { Text("a") }.buttonStyle(.tap)'
fall "" 'Menu { } label: { Text("a") }.buttonStyle(.plain)'
# knopf
fall knopf 'Button("a) b") { go() }.disabled(true)'
fall knopf 'Button(action: go) { Text("a") }.rueckfrage("b", isPresented: $b) { Button("c") { Haptic.tap.play() } }'
fall knopf 'NavigationLink { Seite() } label: { Text("a") }'
fall knopf 'Menu("m") { Button("a") { go() } }.buttonStyle(.tap)'
fall knopf $'// Haptik weiter oben zählt nicht\nstruct A: View {\n    var body: some View {\n        Button("a") { go() }\n    }\n}'
fall "" 'NavigationLink { Seite().arrivalHaptic() } label: { Text("a") }'
fall "" 'SectionHeader("a") { Button { go() } label: { LinkText("b") } }'
fall "" $'// Die Haptik spielt die Meldung danach.\nButton("a") { go() }'
fall "" $'/// Die Haptik bringt der Stil mit.\nprivate var save: some View {\n    HStack {\n        Button("a") { go() }\n    }\n}'
# doppelt
fall doppelt 'Button("a") { Haptic.tap.play(); go() }.buttonStyle(.tap)'
fall "" 'Button("a") { Haptic.tap.play(); go() }.buttonStyle(.tap(nil))'
# stil
fall stil 'struct Leise: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label } }'
fall "" 'struct Laut: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.pressHaptic(isPressed: configuration.isPressed) } }'
# auswahl
fall auswahl 'Picker("a", selection: $x) { Text("b") }'
fall auswahl 'Stepper(value: $x, in: 1...5) { Text("a") }'
fall "" 'Picker("a", selection: $x) { Text("b") }.pickerStyle(.wheel)'
fall "" 'Picker("a", selection: $x.haptic(.select)) { Text("b") }'
fall "" 'Stepper(value: $x, in: 1...5) { Text("a") } onEditingChanged: { if $0 { Haptic.select.play() } }'
# Die Liste darf nur kleiner werden.
printf 'A 1 1 0\n\nB 2 2 0\n' >"$dir/alt"
printf 'B 1 1 0\n' >"$dir/kleiner"; printf 'A 1 1 1\nC 1 1 0\nB 2 2 0\n' >"$dir/groesser"
[ -z "$(gewachsen "$dir/alt" "$dir/kleiner")" ] || { echo "eine kleinere Liste gilt als gewachsen"; fail=1; }
[ "$(gewachsen "$dir/alt" "$dir/groesser" | tr '\n' ';')" = "A 1 1 1;C 1 1 0;" ] || { echo "eine größere Liste fällt nicht auf"; fail=1; }
exit $fail
