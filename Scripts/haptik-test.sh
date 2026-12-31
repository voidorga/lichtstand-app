#!/usr/bin/env bash
# Gegenproben für Scripts/haptik.pl: je Regel ein Fehler, der auffallen muss, und Richtiges, das nicht auffallen darf. Scripts/pruefe.sh ruft es auf.
set -uo pipefail
cd "$(dirname "$0")/.."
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
fall direkt 'let geber = UIImpactFeedbackGenerator(style: .light)'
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
fall still 'Button("a") { go() }.buttonStyle(PlainButtonStyle())'
fall still 'VStack { Button("a") { go() } }.buttonStyle(BorderlessButtonStyle())'
fall "" 'Button("a") { go() }.buttonStyle(TextButtonStyle())'
fall "" 'Button("a") { Haptic.tap.play(); go() }.buttonStyle(.glass)'
fall "" 'Button { go() } label: { Text("a") }.buttonStyle(.tap)'
fall "" 'Menu { } label: { Text("a") }.buttonStyle(.plain)'
# knopf
fall knopf 'Button("a) b") { go() }.disabled(true)'
fall knopf 'Button(action: go) { Text("a") }.rueckfrage("b", isPresented: $b) { Button("c") { Haptic.tap.play() } }'
fall knopf 'NavigationLink { Seite() } label: { Text("a") }'
fall knopf 'Menu("m") { Button("a") { go() } }.buttonStyle(.tap)'
fall knopf 'NavigationLink { Seite { Haptic.tap.play() } } label: { Text("a") }'
fall knopf 'NavigationLink { VStack { NavigationLink { B().arrivalHaptic() } label: { Text("b") } } } label: { Text("a") }'
fall knopf $'// Ohne Haptik, weil es stört\nButton("a") { go() }'
fall knopf $'// Haptik: der Stil\nprivate var save: some View {\n    Button("a") { go() }\n}'
fall "" $'/* Früher:\nButton("a") { go() }\n*/\nText("b")'
fall knopf $'let art = "image/*"\nButton("a") { go() }\nlet ende = "*/"'
fall "" 'NavigationLink { Seite().arrivalHaptic() } label: { Text("a") }'
fall "" 'SectionHeader("a") { Button { go() } label: { LinkText("b") } }'
fall "" $'// Haptik: der Stil von außen\nButton("a") { go() }'
fall knopf $'// Haptik: die Meldung danach\nButton("a") { go() }'
fall "" 'Link("a", destination: url).linkHaptic()'
fall knopf 'Link("a", destination: url).formularZeile()'
fall "" 'Button("a") { go() }   // Haptik: der Stil von außen'
fall knopf $'Button("a") { go() }   // Haptik: der Stil von außen\nButton("b") { go() }'
# doppelt
fall doppelt 'Button("a") { Haptic.tap.play(); go() }.buttonStyle(.tap)'
fall "" 'Button("a") { Haptic.tap.play(); go() }.buttonStyle(.tap(nil))'
fall doppelt 'Button("a") { go() }.buttonStyle(.tap).haptic(.toggle, trigger: isOn)'
fall doppelt 'NavigationLink { Seite().arrivalHaptic() } label: { Text("a") }.buttonStyle(.card)'
fall "" 'Button("a") { go() }.buttonStyle(.card(nil)).haptic(.select, trigger: steps)'
# stumm
fall stumm 'Button("a") { go() }.buttonStyle(.main(nil))'
fall stumm 'VStack { Button("a") { go() } }.buttonStyle(.card(nil))'
# geste
fall geste 'Text("a").onTapGesture { go() }'
fall geste 'Text("a").onTapGesture(perform: go)'
fall "" 'Text("a").onTapGesture { Haptic.tap.play(); go() }'
fall "" 'Text("a").onTapGesture(count: 2) { Haptic.tap.play(); go() }'
fall geste 'Text("a").simultaneousGesture(TapGesture().onEnded { go() })'
fall geste 'Text("a").onLongPressGesture { go() }'
fall "" 'Text("a").simultaneousGesture(TapGesture().onEnded { Haptic.tap.play(); go() })'
fall geste $'Text("a").gesture(TapGesture().onEnded { go() })\nButton("b") { Haptic.tap.play(); go() }'
# von iOS geöffnet
fall knopf $'// Haptik: fehlt\nButton("a") { go() }'
fall knopf 'PhotosPicker(selection: $x) { Text("a") }'
fall knopf 'ShareLink(item: x) { Text("a") }'
fall "" 'PhotosPicker(selection: $x) { Text("a") }.openingHaptic()'
fall "" 'PhotosPicker(selection: $x) { Text("a") }.buttonStyle(.tap)'
fall "" $'// Haptik: die Tippwache\nShareLink(item: x) { Text("a") }'
fall knopf 'Button("a") { Task { await go(); Haptic.success.play() } }'
fall "" 'Button("a") { Haptic.tap.play(); Task { await go() } }'
# stil
fall stil 'struct Leise: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label } }'
fall "" 'struct Laut: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.pressHaptic(isPressed: configuration.isPressed) } }'
# auswahl
fall auswahl 'Picker("a", selection: $x) { Text("b") }'
fall auswahl 'Stepper(value: $x, in: 1...5) { Text("a") }'
fall auswahl 'DatePicker("a", selection: $x, displayedComponents: .date)'
fall auswahl 'DatePicker("a", selection: $x, displayedComponents: [.date, .hourAndMinute])'
fall auswahl 'DisclosureGroup { Text("a") } label: { Text("b") }'
fall "" 'DatePicker("a", selection: $x.dayHaptic(), displayedComponents: .date)'
fall "" 'DatePicker("a", selection: $x, displayedComponents: .hourAndMinute)'
fall "" 'DatePicker("a", selection: $x, displayedComponents: .date).datePickerStyle(.wheel)'
fall "" 'DisclosureGroup(isExpanded: $x.haptic(.tap)) { Text("a") } label: { Text("b") }'
fall "" 'Picker("a", selection: $x) { Text("b") }.pickerStyle(.wheel)'
fall "" 'Picker("a", selection: $x.haptic(.select)) { Text("b") }'
fall "" 'Stepper(value: $x.haptic(.select), in: 1...5) { Text("a") }'
fall auswahl 'Stepper(value: $x, in: 1...5) { Text("a") } onEditingChanged: { if $0 { Haptic.select.play() } }'
fall auswahl 'Picker("a", selection: $x.haptic(.select)) { Text("b") }.pickerStyle(.navigationLink)'
fall "" 'Picker("a", selection: $x.haptic(.select)) { Text("b") }.pickerStyle(.navigationLink).openingHaptic()'
fall auswahl 'ForEach(x) { a in Text(a) }.onDelete { x.remove(atOffsets: $0) }'
fall auswahl 'ForEach(x) { a in Text(a) }.onDelete(perform: remove)'
fall "" 'ForEach(x) { a in Text(a) }.onDelete { Haptic.tap.play(); x.remove(atOffsets: $0) }'
# Die Liste darf nur kleiner werden, verglichen mit dem Zielzweig.
repo=$dir/repo; git init -q "$repo"
stand() { mkdir -p "$repo/Scripts"; printf "$1" >"$repo/Scripts/haptik-ausnahmen.txt"; }
merken() { git -C "$repo" add -A; git -C "$repo" -c user.name=x -c user.email=x -c commit.gpgsign=false commit -q --allow-empty -m x; git -C "$repo" update-ref refs/remotes/origin/ziel HEAD; }
# Aufruf: liste <Zielzweig> <erwartet> <Bezeichnung>
liste() { local got; got=$(cd "$repo" && "$OLDPWD/Scripts/haptik-liste.sh" "$1" | tr '\n' ';'); [[ $got == $2 ]] || { echo "Liste, $3: erwartet '$2', bekommen '$got'"; fail=1; }; }
merken; stand 'A 1 1 0\n'
liste "" 'HINWEIS: *' "lokal ohne Ziel"
liste ziel 'HINWEIS: *' "im Ziel gibt es sie noch nicht"
liste fehlt 'FEHLT: *' "Zielzweig nicht geholt"
stand 'A 1 1 0\n\nB 2 2 0\n'; merken
liste ziel '' "unverändert"
stand 'B 1 1 0\n'; liste ziel '' "kleiner"
stand 'A 1 1 1\nC 1 1 0\nB 2 2 0\n'; liste ziel 'A 1 1 1;C 1 1 0;' "gewachsen"
stand '# leer\n'; merken; stand 'A 1 1 0\n'; liste ziel 'A 1 1 0;' "nach dem Leeren wieder gewachsen"
exit $fail
