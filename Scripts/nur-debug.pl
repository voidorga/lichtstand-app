#!/usr/bin/env perl
# Findet Wege zu Beispieldaten in dem Code, der ausgeliefert wird: alles außer Kommentaren und dem, was nur in #if DEBUG steht.
# Aufruf: Scripts/nur-debug.pl <Swift-Dateien>. Jede Zeile der Ausgabe ist ein Fund.
use strict; use warnings; use utf8; use open qw(:std :encoding(UTF-8));

# Erfundene Werte und der einzige Schalter dafür.
my $sources = qr/\b(?:DemoData|DemoCycle|useSamples|loadSamples|Musterdokument)\b|\bHealthDocument\.samples\b|\bMeasuredNight\.demo\b|\bUserCollections\(demo:|\bshow\(sample:/;
# Was niemand mehr lesen soll. Auch der frühere Schlüssel in den Einstellungen.
my $words = qr/Demo-?\s?Modus|Beispieldaten|demoMode|Beispiel für dein|Daten gewechselt/i;

for my $path (@ARGV) {
  open my $in, '<', $path or die "$path: $!\n";
  my @open;      # je offenes #if: 'debug' = nur im Debug-Build, 'release' = nur in der ausgelieferten App, '' = beides
  my ($comment, $long) = (0, 0);      # in /* … */, in """ … """
  while (my $line = <$in>) {
    if ($line =~ /^\s*#if\s+(.*?)\s*(?:\/\/.*)?$/) { push @open, $1 eq 'DEBUG' || $1 =~ /^DEBUG\s*&&/ ? 'debug' : $1 eq '!DEBUG' ? 'release' : ''; next }
    if ($line =~ /^\s*#(?:else|elseif)\b/) { $open[-1] = $open[-1] eq 'debug' ? 'release' : $open[-1] eq 'release' ? 'debug' : '' if @open; next }
    if ($line =~ /^\s*#endif\b/) { pop @open; next }
    next if grep { $_ eq 'debug' } @open;
    if ($comment) { next unless $line =~ s/^.*?\*\///; $comment = 0 }
    my $text;
    if ($line =~ /"""/ || $long) {
      $long = !$long if $line =~ /"""/;
      $text = $line;
    } else {
      $line =~ s/\/\*.*?\*\///g;
      $comment = 1 if $line =~ s/\/\*.*$//;
      # „//“ in einer Adresse steht hinter einem Doppelpunkt und ist kein Kommentar.
      $line =~ s/(?<!:)\/\/.*$//;
      $text = join ' ', $line =~ /"((?:[^"\\]|\\.)*)"/g;
    }
    (my $shown = $line) =~ s/^\s+|\s+$//g;
    print "$path:$.: $shown\n" if $line =~ $sources || $line =~ /\bdemoMode\b/ || $text =~ $words;
  }
  close $in;
}
