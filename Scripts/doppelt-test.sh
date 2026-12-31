#!/usr/bin/env bash
# Beispiele zu Scripts/doppelt.pl: jede Zeile mit FEHLER wird gemeldet, sonst keine.
set -uo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
cat > "$dir/a.swift" <<'S'
func merged() {
    let demo = load(today: .today), now = model.clock
    update { $0 = demo }
    let now = model.clock // FEHLER
    var a = 1
    var a: Int = 2 // FEHLER
    let one = f(x: 1, two: 2), two = 3
    if let demo = other { let one = 1; print(demo, one) }
    guard let own = demo else { return }
    #if DEBUG
    let mode = 1
    #else
    let mode = 2
    #endif
    let text = "let now = 1"
}
func cases() {
    switch kind {
    case .a:
        let found = 1
    case .b(let found), .c(let found):
        let other = found
    default:
        let other = 2
    }
    items.map { let x = $0; return x }.map { let x = $0; return x }
}
struct Both { static let size = 1; let size = 2 }
S
want=$(grep -n FEHLER "$dir/a.swift" | cut -d: -f1 | tr '\n' ' ')
got=$(perl Scripts/doppelt.pl "$dir/a.swift" | sed 's/^[^:]*:\([0-9]*\):.*/\1/' | tr '\n' ' ')
[ "$want" = "$got" ] || { echo "erwartet: $want, gemeldet: $got"; exit 1; }
