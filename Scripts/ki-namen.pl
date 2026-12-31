#!/usr/bin/perl
# In der Oberfläche heißt die KI „Lichtstand Intelligence“ und der Anschluss für andere KIs „Lichtstand MCP“.
# Meldet „Claude“ und „eigene KI“ in jedem Text außerhalb dieser Liste. Kommentare zählen nicht, Bezeichner wie `withoutClaude` auch nicht.
# Eine Ausnahme, die es nicht mehr gibt, meldet es ebenso: Sonst verschwände der Satz aus der Zustimmung, wer die Daten bekommt.
use strict; use warnings; use utf8; use open qw(:std :utf8);

my ($app, $actions) = ("App/Bereiche", "Packages/LichtstandKit/Sources/LichtstandAktionen");
# Ganze Dateien, in denen jeder Text dazugehört.
my %files = (
  "$app/Verbinden/Dienst.swift" => "Anleitung für die eigene App der Person",
  "App/Kern/Server/NachgestellterServer.swift" => "nachgestellte Verbindungen, nur beim Entwickeln",
);
# Sonst nur genau diese Worte.
my @phrases = (
  ["$app/Assistent/ClaudeEinrichtung.swift", "Darf Claude mitlesen?", "Zustimmung"],
  ["$app/Assistent/ClaudeEinrichtung.swift", "Lichtstand Intelligence nutzt Claude, die KI von Anthropic. Damit Claude antworten kann", "Zustimmung"],
  ["$app/Assistent/ClaudeEinrichtung.swift", "Lichtstand Intelligence nutzt Claude, die KI von Anthropic. Für deinen Plan verlassen", "Zustimmung vor einem Plan mit KI"],
  ["$app/Assistent/ClaudeEinrichtung.swift", "über unseren Server in Frankfurt an Anthropic in den USA", "Zustimmung"],
  ["$app/Assistent/ClaudeEinrichtung.swift", "Claude ist eine KI und kann sich irren.", "Zustimmung"],
  ["$app/Einstellungen/CoachEinstellungenView.swift", "Ab sofort geht nichts mehr an Claude von Anthropic.", "Zustimmung zurückziehen"],
  ["$app/Einstellungen/CoachEinstellungenView.swift", "Es geht nichts mehr an Claude von Anthropic.", "Zustimmung zurückziehen"],
  ["$app/Einstellungen/KalenderView.swift", "an Claude von Anthropic in den USA", "Zustimmung für den Kalender"],
  ["$app/Einstellungen/MeinZiel.swift", "Darf Claude dein Ziel kennen?", "Zustimmung für das Ziel"],
  ["$app/Einstellungen/MeinZiel.swift", "Lichtstand Intelligence nutzt Claude von Anthropic.", "Zustimmung für das Ziel"],
  ["$actions/Aktionen/OutgoingGoal.swift", "An Claude von Anthropic geht er erst, wenn du zustimmst.", "Datenschutz beim Ziel"],
  ["$app/Assistent/FreieAntwort.swift", "Dann geht alles an Claude von Anthropic, auch dieser Wert.", "Freigabe eines Laborwerts"],
  ["$app/Assistent/FotoAnhang.swift", "in diesem Gespräch an Claude von Anthropic.", "Datenschutz beim Foto"],
  ["$app/Tagebuch/EssenSchaetzung.swift", "über unseren Server an Claude von Anthropic.", "Datenschutz beim Schätzen"],
  ["$app/Einstellungen/CoachEinstellungenView.swift", "der letzten Wochen an Claude von Anthropic", "Datenschutz bei den Karten"],
  ["$app/Start/StartView.swift", "über unseren Server an Claude von Anthropic.", "Datenschutz beim ersten Start"],
  ["$app/Verbinden/EigeneKIView.swift", "Geht mit Claude, auch kostenlos.", "die eigene App der Person"],
  ["$app/Einstellungen/AenderungenBeispiel.swift", 'name: "Claude"', "Name einer Verbindung, nur beim Entwickeln"],
  ["$actions/Abgleich/SyncState.swift", '("Claude", "https", "claude.ai")', "Name einer Verbindung vom Server"],
  ["$actions/Abgleich/SyncState.swift", 'case .claude: "Claude"', "Name einer Verbindung"],
  ["Packages/LichtstandKit/Sources/LichtstandKit/Daten/ChangeLog.swift", 'unknownName = "Eigene KI"', "gespeicherter Wert, angezeigt wird „Eine verbundene KI“"],
  ["$actions/Gespraech/Research.swift", "Textblöcke von Claude hinter", "Vertrag mit dem Server"],
  ["$actions/Gespraech/Research.swift", "Textblock von Claude, auch", "Vertrag mit dem Server"],
);

my %used;
for my $file (@ARGV) {
  utf8::decode($file); $file =~ s{^\./}{};
  open(my $in, "<:encoding(UTF-8)", $file) or do { print "$file: nicht lesbar\n"; next };
  while (my $line = <$in>) {
    $line =~ s{(?<!:)//.*}{} if $file =~ /\.swift$/;
    next unless $line =~ /\bClaudes?\b|an Anthropic in den USA|\b[Ee]igene[nrs]?(?:\s|\\u\{A0\})+KIs?\b/;
    if ($files{$file}) { $used{$file} = 1; next }
    for my $i (0..$#phrases) { my ($where, $words) = @{$phrases[$i]}; $used{$i} = 1 if $where eq $file and $line =~ s/\Q$words\E//g }
    print "$file:$.: $&\n" if $line =~ /.{0,40}(?:\bClaudes?\b|\b[Ee]igene[nrs]?(?:\s|\\u\{A0\})+KIs?\b).{0,40}/;
  }
}
for my $file (sort keys %files) { print "$file: Ausnahme ohne Stelle ($files{$file})\n" unless $used{$file} }
for my $i (0..$#phrases) { print "$phrases[$i][0]: Es fehlt „$phrases[$i][1]“ ($phrases[$i][2])\n" unless $used{$i} }
