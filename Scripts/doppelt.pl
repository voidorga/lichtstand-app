#!/usr/bin/env perl
# Meldet einen Namen, der im selben Block zweimal mit `let` oder `var` angelegt wird. Das passiert beim Zusammenführen zweier Zweige, und App und Uhr übersetzt erst der Mac.
# Aufruf: doppelt.pl <Dateien…>, aus `Scripts/pruefe.sh`, Beispiele in `Scripts/doppelt-test.sh`.
# Grenzen: Doppelte Funktionen und Typen sieht es nicht, ebenso wenig Namen in Klammern und hinter `if`, `guard` und `case`.
use strict; use warnings; use utf8; use open qw(:std :utf8);
require './Scripts/swiftcode.pl';     # `blank`

for my $file (@ARGV) {
    open my $in, '<', $file or die "$file: $!"; my $all = do { local $/; <$in> }; close $in;
    # Je Block die Namen mit ihrer Zeile. `names`: gerade läuft `let a = …, b = …`, dann ist ein Name nach dem Komma auch neu.
    my @blocks = ({}); my ($line, $branch) = (0, 0);
    for my $text (split /\n/, blank($all)) {
        $line++;
        if ($text =~ /^\s*#(?:if|elseif|else|endif)\b/) { $branch++; next }
        # In `switch` ist jeder Fall ein eigener Block.
        $blocks[-1] = {} if $text =~ /^\s*(?:case\b.*|default\s*|\@unknown default\s*):/;
        my ($condition, $names) = (0, undef);
        while ($text =~ /([{}()\[\]])|\b(if|guard|while|for|case|catch)\b|(?<![\w.`])((?:static|class)\s+)?(?:let|var)\s+(\w+)(?=\s*[:={]|\s*$)|(;)|,\s*(\w+)(?=\s*(?::[^=,]*)?=(?!=))/g) {
            my ($brace, $word, $static, $name, $end, $next) = ($1, $2, $3, $4, $5, $6);
            if (defined $brace) {
                if ($brace =~ /[{(\[]/) { push @blocks, {}; $condition = 0 if $brace eq '{' } elsif (@blocks > 1) { pop @blocks }
                next;
            }
            if (defined $word) { $condition = 1; next }
            if (defined $end) { ($condition, $names) = (0, undef); next }
            if (defined $next) { next unless defined $names && $names->[0] == @blocks; ($static, $name) = ($names->[1], $next) }
            else { $names = $condition ? undef : [scalar @blocks, $static] }
            next if $condition || $name eq '_';
            my $key = ($static ? 'static ' : '') . $name; my $old = $blocks[-1]{$key};
            print "$file:$line: „$name“ gibt es in diesem Block schon in Zeile $old->[0]\n" if $old && $old->[1] == $branch;
            $blocks[-1]{$key} = [$line, $branch];
        }
    }
}
