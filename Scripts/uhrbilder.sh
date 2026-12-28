#!/usr/bin/env bash
# Braucht dieser Lauf die Watch-Bilder (Scripts/bilder.sh, 11 bis 15 Minuten)? Ausgabe: noetig=true|false.
# Ja im vollen Lauf (ALLE=true) und wenn sich gegen die Basis Watch-Code oder etwas geändert hat, das die Watch-App benutzt.
# Basis ist die Basis des offenen PR zu diesem Branch, sonst main. Lässt sich das nicht klären, werden sie gemacht.
# Aufruf in der CI: Scripts/uhrbilder.sh, Eingaben über ALLE, REPO, BRANCH, SHA und GH_TOKEN.
# Scripts/uhrbilder.sh betrifft   liest Dateinamen und endet mit 0, wenn einer davon die Watch-App betrifft.
set -uo pipefail

# Die Watch-App hängt an LichtstandKit, LichtstandUI und LichtstandHealth (project.yml), nicht an LichtstandAktionen.
betrifft() { grep -qE '^(Watch/|WatchWidgets/|Config/|project\.yml$|Lichtstand\.xcodeproj/|Scripts/(bilder\.sh|uhrkopf\.py)$|Packages/LichtstandKit/(Package\.swift$|Sources/Lichtstand(Kit|UI|Health)/))'; }
if [ "${1:-}" = betrifft ]; then betrifft; exit; fi

ja() { echo "::notice title=Watch-Bilder::$1" >&2; echo noetig=true; exit 0; }
[ "${ALLE:-}" != true ] || ja "Voller Lauf."
basis=$(gh api "repos/$REPO/pulls?state=open&head=${REPO%%/*}:$BRANCH" --jq '.[0].base.ref // "main"') && [ -n "$basis" ] || ja "Die Basis ließ sich nicht klären."
# GitHub nennt höchstens 300 Dateien.
dateien=$(gh api "repos/$REPO/compare/$basis...$SHA" --jq '.files[] | .filename, (.previous_filename // empty)') || ja "Der Vergleich mit $basis ging nicht."
[ "$(grep -c . <<<"$dateien")" -lt 300 ] || ja "Zu viele Dateien geändert."
betrifft <<<"$dateien" && ja "Watch-Code gegen $basis geändert."
echo "::notice title=Watch-Bilder::Übersprungen, gegen $basis ist nichts geändert, was die Watch-App benutzt. Im vollen Lauf kommen sie immer." >&2
echo noetig=false
