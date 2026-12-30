#!/usr/bin/env bash
# Testet den Rechenkern und meldet Ausdrücke, an denen der Typprüfer von Xcode scheitern kann.
set -uo pipefail
cd "$(dirname "$0")/.."
log=$(mktemp)
swift test --package-path Packages/LichtstandKit "$@" -Xswiftc -Xfrontend -Xswiftc -warn-long-expression-type-checking=400 2>&1 | tee "$log" | grep -vE '^\[[0-9]+/[0-9]+\]'
result=${PIPESTATUS[0]}
slow=$(grep -E '^/.*/Sources/.*expression took' "$log" | sort -u)
[ -n "$slow" ] && { echo "FEHLER: Ausdruck zu komplex. Lösung: in Teilausdrücke mit Typangabe zerlegen."; echo "$slow"; result=1; }

# Noch einmal ohne DEBUG, wie in der ausgelieferten App: Dort gibt es keine Beispieldaten, und nichts darf sie noch brauchen.
# Sonst fiele das erst beim Archiv auf dem Mac auf.
kit=Packages/LichtstandKit/Sources modules=$(mktemp -d)
release() { find "$kit/$1" -name '*.swift' -print0 | xargs -0 swiftc -swift-version 5 -suppress-warnings -package-name lichtstandkit -module-name "$@"; }
release LichtstandKit -typecheck > "$modules/kit.txt" 2>&1 & check=$!
release LichtstandKit -wmo -emit-module -emit-module-path "$modules/LichtstandKit.swiftmodule" > "$modules/modul.txt" 2>&1 \
  && release LichtstandAktionen -typecheck -I "$modules" > "$modules/aktionen.txt" 2>&1; actions=$?
wait "$check" && [ "$actions" = 0 ] || {
  echo "FEHLER: Der Rechenkern lässt sich ohne DEBUG nicht übersetzen. Lösung: Was Beispieldaten braucht, steht in #if DEBUG."
  sort -u "$modules"/*.txt | grep 'error:'; result=1; }
rm -rf "$modules"
exit "$result"
