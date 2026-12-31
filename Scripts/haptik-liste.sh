#!/usr/bin/env bash
# Nennt Zeilen in Scripts/haptik-ausnahmen.txt, die es im Zielzweig des PR noch nicht gibt oder die dort kleinere Zahlen haben.
# Aufruf: haptik-liste.sh <Zielzweig>, in der CI aus GITHUB_BASE_REF. „HINWEIS:“ heißt nicht verglichen, „FEHLT:“ Zielzweig nicht geholt.
set -uo pipefail
list=Scripts/haptik-ausnahmen.txt ref=refs/remotes/origin/${1:-}
[ -n "${1:-}" ] || { echo "HINWEIS: $list nicht verglichen, ohne PR ist der Zielzweig unbekannt. Von Hand: GITHUB_BASE_REF=<Zielzweig> Scripts/pruefe.sh"; exit; }
git -c safe.directory='*' rev-parse -q --verify "$ref" >/dev/null || { echo "FEHLT: origin/$1"; exit; }
git -c safe.directory='*' cat-file -e "$ref:$list" 2>/dev/null || { echo "HINWEIS: $list nicht verglichen, in $1 gibt es sie noch nicht."; exit; }
awk 'NF != 4 || /^#/ { next } FILENAME == ARGV[1] { for (i = 2; i <= 4; i++) old[$1, i] = $i; next } { for (i = 2; i <= 4; i++) if ($i > old[$1, i] + 0) { print; next } }' \
  <(git -c safe.directory='*' show "$ref:$list") "$list"
