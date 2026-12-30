#!/usr/bin/env perl
# Meldet Blätter und Formulare, die Kopf, Hauptknopf, Überschrift oder Höhe selbst bauen statt mit den gemeinsamen Teilen. Aufruf aus `Scripts/pruefe.sh`.
# Kommentare zählen nicht. Grenzen, das erkennt es nicht:
# - Knöpfe aus einer eigenen Eigenschaft (`{ saveButton }`), außer bei `.confirmationAction` und `.cancellationAction`
# - den Platz `.automatic`, wenn davor eine `id:` oder ein Zeilenumbruch steht
# - die Plätze `.navigationBarTrailing`, `.navigationBarLeading` und `.bottomBar`
# - ein sichtbares „Abbrechen“ mit `"xmark"` irgendwo im Knopf
# - eine eigene Überschrift, die in `header:` erst in einer `Group` oder einer eigenen Ansicht steckt
# - einen selbst gezeichneten Kopf oder Knopf im Inhalt der Seite
use strict; use warnings; use utf8; use open qw(:std :utf8);
my $round = qr/(?<r>\((?:[^()]++|(?&r))*\))/;
my $curly = qr/(?<c>\{(?:[^{}]++|(?&c))*\})/;
# Ein Knopf mit Titel statt nur mit Zeichen: Button("…"), Button(titel), Button(action: …) { Text(…) } oder Button { … } label: { Text(…) }.
sub hasTextButton {
    my ($body) = @_;
    while ($body =~ /\bButton\s*(?<args>$round)?\s*(?<first>$curly)?(?:\s*label:\s*(?<label>$curly))?/g) {
        my ($args, $first, $label) = ($+{args} // '', $+{first} // '', $+{label});
        return 1 if $args =~ /\blabel:\s*\{\s*Text\b/;
        if ($args ne '' && $args !~ /^\(\s*(?:action|role):/) { return 1 if $args !~ /\bsystemImage:/; next }
        return 1 if ($label // ($args =~ /\baction:/ ? $first : '')) =~ /^\{\s*Text\b/;
    }
    return 0;
}
# Menüs und Rückfragen zeichnet iOS, ihre Knöpfe zählen nicht.
sub withoutMenus { my ($body) = @_; $body =~ s/\b(?:Menu|MehrMenu|confirmationDialog|rueckfrage)\b\s*(?:$round)?\s*$curly//g; return $body }
# Gemeinsame Teile und Blätter mit eigener, gemessener Höhe.
my %ownHeight = map { ("App/$_" => 1) } qw(Bereiche/Assistent/AntwortBausteine.swift Bereiche/Assistent/FotoAnhang.swift Bereiche/Assistent/GedaechtnisView.swift
    Bereiche/Tagebuch/TagebuchBausteine.swift Bereiche/Verbinden/FremdeVorschlaege.swift);

for my $file (@ARGV) {
    next if $file eq 'App/Kern/Hauptknopf.swift';
    open my $in, '<', $file or die "$file: $!"; local $/; my $all = <$in>;
    $all =~ s{("(?:\\.|[^"\\\n])*")|//[^\n]*|(/\*.*?\*/)}{ defined $1 ? $1 : defined $2 ? $2 =~ s/[^\n]//gr : '' }gse;
    my @found; my $add = sub { push @found, [1 + (substr($all, 0, $_[0]) =~ tr/\n//), $_[1]] };

    # Kopfleiste: links das X, rechts nur Zeichen.
    while ($all =~ /\bplacement:\s*(?:ToolbarItemPlacement)?\.(?<p>\w+)\s*(?:\)|,\s*content:)\s*$curly/g) {
        my ($place, $body, $at) = ($+{p}, $+{c}, $-[0]);
        my ($before) = substr($all, 0, $at) =~ /([^\n]*)\z/;
        next if $place eq 'automatic' && $before !~ /\bToolbarItem(?:Group)?\(\s*\z/;     # auch `searchable` kennt diesen Platz
        next if $before =~ /if isTyping \{/ && $body =~ /^\{\s*Button\("Fertig"\) $curly\s*\}$/;     # schließt nur die Tastatur
        my $bare = withoutMenus($body);
        if ($place eq 'confirmationAction') { $add->($at, 'Hauptknopf oben rechts') }
        elsif ($place =~ /^(?:primaryAction|topBarTrailing|automatic)$/) { $add->($at, 'Hauptknopf oben rechts') if hasTextButton($bare) }
        elsif ($place eq 'cancellationAction') { $add->($at, 'Schließen ohne X') if $body !~ /"xmark"/ }
        elsif ($place eq 'topBarLeading') { $add->($at, 'Schließen ohne X') if hasTextButton($bare) }
    }
    while ($all =~ /\bToolbarItem(?:Group)?\s*(?:\(\s*\))?\s*$curly/g) { my ($body, $at) = ($+{c}, $-[0]); $add->($at, 'Knopf ohne Platz in der Kopfleiste') if hasTextButton(withoutMenus($body)) }
    while ($all =~ /\.toolbar\s*$curly/g) {
        my ($body, $at) = ($+{c}, $-[0]);
        $body =~ s/\bToolbarItem(?:Group)?\s*(?:$round)?\s*(?:$curly)?//g;
        $add->($at, 'Knopf ohne Platz in der Kopfleiste') if $body =~ /\bButton\b/;
    }
    while ($all =~ /\bheader:\s*$curly/g) { my ($body, $at) = ($+{c}, $-[0]); $add->($at, 'eigene Überschrift') if $body =~ /^\{\s*(?:Text|HStack|VStack|Label)\b/ && $body !~ /\bFormTitel\(/ }
    $add->($-[0], 'eigene Überschrift') while $all =~ /(?<![.\w])Section\((?!ganz:|content:|header:|footer:|isExpanded:)/g;
    if (!$ownHeight{$file}) { $add->($-[0], 'Blatt mit eigener Höhe') while $all =~ /\.blattHoehe\(/g }
    print "$file:$_->[0]: $_->[1]\n" for sort { $a->[0] <=> $b->[0] } @found;
}
