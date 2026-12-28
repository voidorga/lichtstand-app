#!/usr/bin/env perl
# Nennt jedes `waitForExistence`, nach dem direkt `x.type(…)` oder `x.tap("…")` kommt. Aufruf: wartezeit.pl <Dateien>
# Nicht gemeint ist, wer Abwesenheit verlangt: `XCTAssertFalse(…)`, `!x.waitForExistence(…)` außer in `if !…`, `== false`. `XCTAssertEqual(…)` liest einen Wert ab.
use strict; use warnings;
local $/;
for my $file (@ARGV) {
  open my $in, '<', $file or die "$file: $!"; my $text = <$in>; close $in;
  # Kommentare und Inhalt von Texten ausblenden, Länge und Zeilen bleiben.
  $text =~ s{("(?:\\(\((?:[^()"]++|"(?:\\.|[^"\\])*"|(?2))*\))|\\.|[^"\\\n])*")|(//[^\n]*)}{ defined $1 ? '"' . ('x' x (length($1) - 2)) . '"' : ' ' x length($3) }ge;
  while ($text =~ /\.waitForExistence(\((?:[^()]++|(?1))*\))/g) {
    my ($at, $end) = ($-[0], $+[0]);
    # Rückwärts bis zum Anfang der Anweisung, `$open` zählt Klammern darum herum.
    my ($i, $depth, $open) = ($at - 1, 0, 0);
    for (; $i >= 0; $i--) {
      my $c = substr($text, $i, 1);
      if ($c =~ /[)\]]/) { $depth++ }
      elsif ($c =~ /[(\[]/) { $depth ? $depth-- : $open++ }
      elsif (!$depth && $c =~ /[;{}]/) { last }
      elsif (!$depth && $c eq "\n") { last unless substr($text, 0, $i) =~ /(?:[(,]|&&|\|\|)\s*\z/ }
    }
    my $before = substr($text, $i + 1, $at - $i - 1);
    1 while $before =~ s/\([^()]*\)//g;
    my ($operand) = $before =~ /([^\s(,&|]*)\z/;
    my $waitsIf = $before =~ /^\s*if\b/;
    my $isNegated = $operand =~ /^!/ || substr($text, $end) =~ /^\s*==\s*false/;
    next if $before =~ /\bXCTAssert(?:False|Equal|NotEqual)\(/ || ($isNegated && !$waitsIf) || ($waitsIf && !$isNegated);
    # Vorwärts bis zum Ende der Anweisung, den Block von `guard … else` und `if !…` überspringen.
    my $rest = substr($text, $end); my $next;
    while ($rest =~ /\G([^(){};\n]*)([(){};\n])/gc) {
      my $c = $2;
      if ($c eq '(') { $open++ } elsif ($c eq ')') { $open-- }
      elsif ($c eq '{' && !$open) {
        last unless $waitsIf || $before =~ /^\s*guard\b/;
        pos($rest) = pos($rest) - 1; $rest =~ /\G(\{(?:[^{}]++|(?1))*\})/gc or last;
        $next = substr($rest, pos $rest); last;
      }
      elsif ($c eq '}' && !$open) { last }
      elsif ($c eq ';' || $c eq "\n" && !$open && substr($rest, pos $rest) !~ /^\s*(?:&&|\|\||[.?:{]|else\b)/ && substr($rest, 0, pos $rest) !~ /(?:,|&&|\|\|)\s*\z/) { $next = substr($rest, pos $rest); last }
    }
    next unless defined $next && $next =~ /^[\s;]*\w+\.(?:type\(|tap\(")/;
    print "$file:", 1 + (substr($text, 0, $at) =~ tr/\n//), "\n";
  }
}
