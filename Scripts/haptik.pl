#!/usr/bin/env perl
# Meldet Bedienung ohne Haptik und Haptik am Vokabular `Haptic` vorbei. Aufruf: haptik.pl <Ausnahmen> <Ordner…>, aus `Scripts/pruefe.sh`.
# Jede Zeile beginnt mit der Regel: direkt, diagramm, still, knopf, doppelt, stumm, stil, auswahl, geste, liste.
# Ein Knopf gilt als versorgt, wenn sein Stil oder ein Stil darüber eine Haptik mitbringt, wenn seine Handlung `Haptic.….play()` ruft, wenn das Ziel
# eines Verweises außen `arrivalHaptic()` trägt oder wenn „// Haptik: der Stil …“ in derselben Zeile oder allein in der Zeile direkt darüber steht.
# Eine Meldung danach zählt nicht: Sie kann spät kommen, und so lange bliebe der Tipp ohne Antwort.
# Grenzen, das Skript liest nur Text: Es sieht nicht, ob die Haptik passt, ob ein Auslöser an Daten statt an der
# Bedienung hängt und ob ein „// Haptik: …“ stimmt. Stile in eigenen Funktionen und Variablen kennt
# es nicht. Zeichenketten mit # prüft es nicht. Ein `Menu` öffnen, Zurück und Textfelder übernimmt `Tippwache` zur Laufzeit, doppelte fängt `HapticTouch` ab.
# `ShareLink` in einem Menü bleibt stumm („// Haptik: fehlt“), iOS nennt den Tipp nirgends. In der Kopfleiste spielt „// Haptik: die Tippwache“.
# Ein `play()` nur in einem Zweig der Handlung und einen `Toggle` in einem Menü sieht es nicht.
# Zwei Fehlalarme sind bekannt: ein Verweis, dessen Ziel aus `if`/`else` besteht (`arrivalHaptic()` dann außen an eine `Group` hängen), und ein Knopf, in
# dessen Handlung vor `Haptic.….play()` ein Aufruf mit `label:` steht (`play()` an den Anfang der Handlung setzen).
use strict; use warnings; use utf8; use open qw(:std :utf8);
use File::Find;
require './Scripts/swiftcode.pl';     # `blank`

my ($list, @roots) = @ARGV; @roots or die "Aufruf: haptik.pl <Ausnahmen> <Ordner…>\n";
my %allowed;     # Datei: Zahl der chartXSelection, der sensoryFeedback und der Knöpfe ohne Haptik
open my $l, '<', $list or die "$list: $!"; while (<$l>) { next if /^\s*(#|$)/; my ($file, @n) = split; @n == 3 or die "$list: $_"; $allowed{$file} = \@n } close $l;

my $round = qr/(\((?:[^()]++|(?-1))*\))/;
my $curly = qr/(\{(?:[^{}]++|(?-1))*\})/;
my $quiet = qr/\.(?:plain|borderless|glass|glassProminent|bordered|borderedProminent|automatic)\b|\b(?:Plain|Borderless|Glass|GlassProminent|Bordered|BorderedProminent|Default)ButtonStyle\(/;
# Hier zeichnet iOS die Knöpfe, ein Stil von weiter außen gilt darin nicht.
my $drawn = qr/(?:\b(?:Menu|MehrMenu)|\.(?:contextMenu|swipeActions|toolbar|rueckfrage|confirmationDialog|alert))\b\s*$round?\s*$/;
my $plays = qr/\bHaptic\.\w+\.play\(\)/;

# Nur was unmittelbar in den Klammern des Aufrufs steht, ohne den Inhalt weiterer Klammern.
sub outer { my ($depth, $out) = (0, ''); for my $c (split //, shift) { $depth-- if $c =~ /[)}\]]/; $out .= $c if $depth <= 1; $depth++ if $c =~ /[({\[]/ } return $out }

my @files; find({ no_chdir => 1, wanted => sub { push @files, $_ if /\.swift$/ } }, @roots);
my %seen;
for my $file (sort @files) {
    utf8::decode($file);
    open my $in, '<', $file or die "$file: $!"; my $all = do { local $/; <$in> }; close $in;
    my $code = blank($all); length $code == length $all or die "$file: falsch gelesen\n";
    my @lines = split /\n/, $all, -1;
    my $line = sub { substr($all, 0, shift) =~ tr/\n// };
    my $say = sub { my ($rule, $at) = @_; my $n = $line->($at); print "$rule: $file:", $n + 1, ": ", $lines[$n] =~ s/^\s+//r, "\n" };
    my ($charts, $feedbacks, $buttons) = @{ $allowed{$file} // [0, 0, 0] };
    $seen{$file} = 1;

    my @direct; if ($file !~ m{LichtstandUI/Haptik\.swift$}) { push @direct, $-[0] while $code =~ /\bsensoryFeedback\b|\bUI\w*FeedbackGenerator\b/g }
    if (@direct > $feedbacks) { $say->('direkt', $_) for @direct }
    my @chart; push @chart, $-[0] while $code =~ /\bchartXSelection\b/g;
    if (@chart > $charts) { $say->('diagramm', $_) for @chart }

    while ($code =~ /\bstruct\s+\w+\s*(?:<[^{]*>)?\s*:[^{]*\b(?:Primitive)?ButtonStyle\b[^{]*(?=\{)/g) {
        my $at = $-[0]; $code =~ /\G$curly/gc; $say->('stil', $at) if $1 !~ /\bpressHaptic\b/;
    }

    while ($code =~ /\.onDelete\b/g) { my $at = $-[0]; $say->('auswahl', $at) unless $code =~ /\G\s*(?:$curly|$round)/gc && ($1 // $2) =~ $plays }

    while ($code =~ /\.onTapGesture\b/g) { my $at = $-[0]; $say->('geste', $at) unless $code =~ /\G\s*(?:$round\s*$curly?|$curly)/gc && join('', map { $_ // '' } $1, $2, $3) =~ $plays }

    # Ende eines Aufrufs ab dem Namen und danach die Kette der Modifier.
    my $head = sub { pos($code) = shift; 1 while $code =~ /\G[ \t]*(?:$round|$curly)/gc || $code =~ /\G\s*\w+:\s*$curly/gc; pos($code) // 0 };
    my $tail = sub {
        my ($end, @mods) = shift; pos($code) = $end;
        while ($code =~ /\G\s*#(?:if|endif)[^\n]*/gc || $code =~ /\G\s*\.(\w+)/gc) {
            my ($name, $from) = ($1, $-[0]); my $to = $head->(pos $code); pos($code) = $to; push @mods, [$name // '', substr $code, $from, $to - $from];
        }
        return @mods;
    };
    my $style = sub { my ($s) = map { $_->[1] } grep { $_->[0] eq 'buttonStyle' } @_; $s };

    # Eigene Gesten zum Tippen und Halten: `play()` in ihrer Handlung.
    my @gestures; push @gestures, [$-[0], $+[0]] while $code =~ /\b(?:TapGesture|SpatialTapGesture|LongPressGesture|onLongPressGesture)\b/g;
    for my $g (@gestures) {
        my $to = $head->($g->[1]); my $does = substr $code, $g->[1], $to - $g->[1];
        $does .= $_->[1] for grep { $_->[0] =~ /^on(?:Ended|Changed)$/ } $tail->($to);
        $say->('geste', $g->[0]) if $does !~ $plays;
    }

    my @calls; push @calls, [$-[0], $+[0], $1] while $code =~ /(?<![\w.])(Button|EditButton|NavigationLink|Link|Stepper|Picker|DatePicker|DisclosureGroup|PhotosPicker|ShareLink)\b(?=\s*[({])/g;
    my (@open, @silent); my $i = 0;
    for my $call (@calls) {
        my ($start, $end, $kind) = @$call;
        for (; $i < $start; $i++) { my $c = substr $code, $i, 1; if ($c =~ /[({\[]/) { push @open, $i } elsif ($c =~ /[)}\]]/) { pop @open } }
        my $to = $head->($end); my $own = substr $code, $end, $to - $end; my @mods = $tail->($to);
        if ($kind eq 'Stepper') { $say->('auswahl', $start) if $own !~ /\.haptic\(/; next }
        if ($kind eq 'Picker') {
            my $opens = grep { $_->[1] =~ /pickerStyle\(\.navigationLink\)/ } @mods;     # die eigene Seite öffnet sich ohne Handlung
            $say->('auswahl', $start) if $own !~ /\.haptic\(/ && !grep({ $_->[1] =~ /pickerStyle\(\.wheel\)/ } @mods) or $opens && !grep { $_->[0] eq 'openingHaptic' } @mods;
            next;
        }

        # Beim Rad und bei der bloßen Uhrzeit spielt iOS.
        if ($kind eq 'DatePicker') { $say->('auswahl', $start) if $own !~ /\.dayHaptic\(/ && $own !~ /displayedComponents:\s*\.hourAndMinute/ && !grep { $_->[1] =~ /datePickerStyle\(\.wheel\)/ } @mods; next }
        if ($kind eq 'DisclosureGroup') { $say->('auswahl', $start) if $own !~ /isExpanded:[^,]*\.haptic\(/; next }

        my $n = $line->($start);
        my $given = $style->(@mods); my $isDrawn = 0;
        for my $o (reverse @open) {
            next if substr($code, $o, 1) ne '{';
            my $before = substr $code, ($o > 400 ? $o - 400 : 0), ($o > 400 ? 400 : $o);
            $isDrawn ||= $before =~ $drawn;
            next if $given || $isDrawn;
            pos($code) = $o; $code =~ /\G$curly/gc; my $after = pos $code;
            if ($before =~ /\b(?:SectionHeader|TagebuchRaster)\s*$round?\s*$/ or $before =~ /\bTrainingAbschnitt\s*$round\s*$/ && substr($code, $after, 40) =~ /^\s*content:/) { $given = 'Baustein' }
            else { $given = $style->($tail->($head->($after))) }
        }
        my $isLoud = $given && $given !~ $quiet;
        my $isPlaying;
        if ($kind eq 'NavigationLink') { $isPlaying = outer($own) =~ /\.arrivalHaptic\(/ }     # nur am Ziel selbst, nicht irgendwo darin
        elsif ($kind eq 'Link') { $isPlaying = grep { $_->[0] eq 'linkHaptic' } @mods }
        elsif ($kind =~ /^(?:PhotosPicker|ShareLink|EditButton)$/) { $isPlaying = grep { $_->[0] eq 'openingHaptic' } @mods }
        else {
            my $does = $own =~ s/\blabel:.*//sr; $does =~ s/\bTask\b\s*(?:$round\s*)?$curly//g;     # was erst nach dem Warten spielt, zählt nicht
            $isPlaying = $does =~ $plays;
        }
        if ($isLoud && $given !~ /\bnil\b/ && ($isPlaying || grep { $_->[0] eq 'haptic' } @mods)) { $say->('doppelt', $start); next }
        next if $isPlaying;
        if ($isLoud && $given =~ /\bnil\b/ && !grep { $_->[0] eq 'haptic' } @mods) { $say->('stumm', $start); next }
        next if $isLoud;
        my $who = $kind eq 'ShareLink' ? qr/der Stil|die Tippwache|fehlt/ : qr/der Stil/;
        next if $lines[$n] =~ m{// Haptik: $who} || $n && $lines[$n - 1] =~ m{^\s*// Haptik: $who};     # darüber nur als reine Kommentarzeile
        push @silent, [$given ? 'still' : 'knopf', $start];
    }
    if (@silent > $buttons) { $say->(@$_) for @silent }
    if (my $a = $allowed{$file}) {
        my @is = (scalar @chart, scalar @direct, scalar @silent);
        print "liste: $file ", join(' ', @$a), " → ", join(' ', @is), "\n" if grep { $is[$_] < $a->[$_] } 0 .. 2;
    }
}
print "liste: $_ gibt es nicht mehr → Zeile entfernen\n" for grep { !$seen{$_} } sort keys %allowed;
