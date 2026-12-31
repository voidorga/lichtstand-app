#!/usr/bin/env bash
# Gegenproben für Scripts/importe.pl: ein fehlender Import muss auffallen, Richtiges darf nicht auffallen. Scripts/pruefe.sh ruft es auf.
set -uo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d) || exit 1
trap 'rm -rf "$dir"' EXIT
bad=0
# probe <erwartete Module, durch Leerzeichen getrennt> <Swift>
probe() {
  printf '%s\n' "$2" >"$dir/Probe.swift"
  got=$(perl Scripts/importe.pl "$dir" 2>&1 | sed 's/.* aus //' | sort -u | tr '\n' ' ' | sed 's/ $//')
  [ "$got" = "$1" ] || { echo "erwartet „$1“, gemeldet „$got“: $2"; bad=1; }
}
probe "LichtstandUI" $'import SwiftUI\nButton("Behalten") { Haptic.tap.play() }'
probe "LichtstandUI" $'import SwiftUI\nlet color = Theme.text'
probe "LichtstandAktionen" $'import LichtstandKit\nlet consent = ClaudeConsent()'
probe "LichtstandUI" $'import SwiftUI\nlet name = "Spielt \\(Haptic.tap)"'
probe "LichtstandKit LichtstandUI" $'import SwiftUI\nlet day = DayKey.today, color = Theme.text'
probe "" $'import LichtstandUI\nimport SwiftUI\nHaptic.tap.play()'
probe "" $'@testable import LichtstandUI\nHaptic.tap.play()'
probe "" $'import SwiftUI\n// Haptic.tap spielt, "\\(Theme.text)" auch nicht\nlet name = "Haptic und Theme"'
probe "" $'import SwiftUI\nenum Haptic { case tap }\nlet one = Haptic.tap'
probe "" $'import SwiftUI\nlet one = Eigenes.Haptic.tap'
exit $bad
