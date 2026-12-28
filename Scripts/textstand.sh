#!/usr/bin/env bash
# Ausnahme „reine Text-Änderung“ (AGENTS.md): Nennt den Commit, auf dem alle Mac-Teile grün liefen, wenn sich seitdem nur die Dateien aus TEXTE geändert haben.
# Sonst keine Ausgabe, Ende mit 1 und der Grund auf stderr. Jeder Zweifel zählt als Nein.
# Aufruf: Scripts/textstand.sh <Commit>, braucht REPO, GH_TOKEN und den Verlauf in git. Beispiele, auch die verbotenen Wege, in Scripts/teile-test.sh
set -uo pipefail
cd "$(dirname "$0")/.."

# Feste Liste. Hinein darf nur, was weder in die App noch in ein Skript eingeht, das prüft Scripts/teile-test.sh.
TEXTE="README.md LICENSE"
if [ "${1:-}" = texte ]; then echo "$TEXTE"; exit 0; fi

nein() { echo "Keine Text-Ausnahme: $1" >&2; exit 1; }
kopf=$(git rev-parse --verify --quiet "$1^{commit}") || nein "Commit $1 fehlt."

# Nur geänderte oder neue gewöhnliche Dateien aus der Liste. Eine Umbenennung ist hier Löschen und Anlegen.
nur_text() {
  local zeilen
  zeilen=$(git -c core.quotePath=true diff --raw --no-renames --no-abbrev --ignore-submodules=none "$1" "$kopf" --) || return 1
  [ -n "$zeilen" ] || return 0
  awk -F'\t' -v texte="$TEXTE" '
    BEGIN { n = split(texte, t, " "); for (i = 1; i <= n; i++) erlaubt[t[i]] = 1 }
    { split($1, f, " "); if (!(NF == 2 && $2 in erlaubt && f[2] == "100644" && (f[1] == ":100644" && f[5] == "M" || f[1] == ":000000" && f[5] == "A"))) schlecht = 1 }
    END { exit schlecht }' <<<"$zeilen"
}

# Ein Lauf am PR prüft den Merge mit dessen Basis, deshalb zählt nur main.
# Liefen in diesem Lauf wirklich alle Teile grün, für genau diesen Commit, in unserer ci.yml und aus unserem Repo?
lauf_gilt() {
  local lauf=$1 commit=$2 angaben jobs teil
  angaben=$(gh api "repos/$REPO/actions/runs/$lauf" --jq '[.path, .head_sha, .repository.full_name, .head_repository.full_name, .event, .status, .conclusion, ([.pull_requests[].base.ref] | unique | join(","))] | join(" ")') || return 1
  case "$angaben" in
    ".github/workflows/ci.yml $commit $REPO $REPO pull_request completed success main" | ".github/workflows/ci.yml $commit $REPO $REPO workflow_dispatch completed success "*) ;;
    *) return 1 ;;
  esac
  jobs=$(gh api --paginate "repos/$REPO/actions/runs/$lauf/jobs?per_page=100" --jq '.jobs[] | select(.conclusion == "success") | .name') || return 1
  grep -qxF "Archiv für TestFlight (macOS)" <<<"$jobs" || return 1
  for teil in $(sed -n 's/^ALLE="\(.*\)"$/\1/p' Scripts/teile.sh); do
    grep -qxF "App, Watch und Widgets (macOS, $teil)" <<<"$jobs" || return 1
  done
}

for commit in $(git rev-list --first-parent --max-count=20 "$kopf"); do
  nur_text "$commit" || nein "Seit $commit sind andere Dateien geändert, und vorher war kein Stand grün."
  # Der neueste Status vom Bot zählt: Urheber, Stand und Lauf. Von Hand gesetzte verdecken ihn nicht.
  status=$(gh api "repos/$REPO/commits/$commit/statuses?per_page=100" --jq '.[] | select(.context == "Alle Teile") | [.creator.login, .state, .target_url // ""] | join(" ")') || nein "Status von $commit nicht lesbar."
  status=$(grep '^github-actions\[bot\] ' <<<"$status" | head -n 1)
  case "$status" in
    "github-actions[bot] success https://github.com/$REPO/actions/runs/"*)
      lauf=${status##*/}
      # Ein übernommener Status zeigt auf einen Lauf ohne Mac und gilt hier nicht. Dann weiter bis zum getesteten Stand.
      if [[ $lauf =~ ^[0-9]+$ ]] && lauf_gilt "$lauf" "$commit"; then echo "$commit"; exit 0; fi ;;
    *" failure "* | *" error "*) nein "Auf $commit sind Mac-Teile rot." ;;
  esac
done
nein "Kein grün getesteter Stand gefunden."
