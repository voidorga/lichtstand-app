#!/usr/bin/env perl
# Nennt jeden `@State`-Schalter (`true`/`false`) und jedes `@State`-Ziel ohne Anfangswert (`Type?`), das eine Ansicht setzt, aber nirgends liest.
# Dann fehlt meist das Blatt dazu, und der Knopf bewirkt nichts. Aufruf: tote-schalter.pl <Dateien>
# Grenzen: Gesucht wird in derselben Ansicht samt ihren Erweiterungen in derselben Datei. Ob ein Lesen etwas zeigt, wird nicht geprüft.
use strict; use warnings;
local $/;
for my $file (@ARGV) {
  open my $in, '<', $file or die "$file: $!"; my $text = <$in>; close $in;
  $text =~ s{(?<!:)//[^\n]*}{' ' x length($&)}ge;
  # Eine Ansicht reicht bis zur schließenden Klammer am Zeilenanfang, Erweiterungen gehören dazu.
  my %views;
  while ($text =~ /^(?:@\w+(?:\([^)\n]*\))?\s+|(?:private|fileprivate|public|final)\s+)*(?:struct|class|extension)\s+(\w+).*?^\}/gms) { push @{ $views{$1} }, [$-[0], $&] }
  for my $name (sort keys %views) {
    my $all = join "\n", map { $_->[1] } @{ $views{$name} };
    for my $part (@{ $views{$name} }) {
      my ($start, $body) = @$part;
      while ($body =~ /\@State\s+(?:private\s+)?var\s+(\w+)(?:\s*:\s*Bool)?\s*(?:=\s*(?:true|false)\b|:\s*[\w.]+\?(?=\s*(?:\n|$)))/g) {
        my ($switch, $at) = ($1, $-[0]);
        (my $rest = $all) =~ s/\@State\s+(?:private\s+)?var\s+\Q$switch\E\b[^\n]*//g;
        $rest =~ s/\.haptic(\((?:[^()]++|(?1))*\))//g;      # Ein Tippgefühl zeigt nichts.
        my $sets = () = $rest =~ /(?<![\w.\$])(?:self\.)?\Q$switch\E(?:\s*=(?!=)|\.toggle\(\))/g;
        my $uses = () = $rest =~ /(?:(?<![\w.])|(?<=self\.))\Q$switch\E\b(?!\s*=(?!=)|\.toggle\(\)|:)/g;
        next if !$sets || $uses;
        my $line = 1 + (substr($text, 0, $start + $at) =~ tr/\n//);
        print "$file:$line: $name.$switch\n";
      }
    }
  }
}
