#!/usr/bin/env perl
# Meldet Dateien, die einen öffentlichen Typ aus einem Modul des Pakets benutzen, ohne es zu importieren. Unter Linux fiele das bei App und Uhr nicht auf, dort baut sie niemand.
# Aufruf: importe.pl <Ordner…>, aus `Scripts/pruefe.sh`. Die Namen kommen aus dem Code, eine neue Liste braucht es nie.
# Grenze: Mitglieder aus Erweiterungen (`.card`, `.haptic(…)`) sieht es nicht.
use strict; use warnings; use utf8; use open qw(:std :utf8);
use File::Find;
require './Scripts/swiftcode.pl';     # `blank`

my $sources = 'Packages/LichtstandKit/Sources';
my $kind = qr/(?:struct|enum|class|actor|protocol|typealias)/;
sub code { my $file = shift; open my $in, '<', $file or die "$file: $!"; my $all = do { local $/; <$in> }; close $in; my $code = blank($all);
    # Was in eine Zeichenkette eingesetzt ist, ist Code: `"\\(Haptic.tap)"`. Kommentare und Zeichenketten darin bleiben leer.
    while ($all =~ /\\(\((?:[^()]++|(?1))*\))/g) {
        my ($at, $part) = ($-[1], $1); my $line = substr $all, 0, $at; $line =~ s/.*\n//s;
        next if $line =~ m{(?:^|\s)///?(?:\s|$)};
        $part =~ s/"(?:[^"\\\n]|\\.)*"/' ' x length $&/ge;
        substr $code, $at, length $part, $part;
    }
    return $code;
}
sub files { my @f; find({ no_chdir => 1, wanted => sub { push @f, $_ if /\.swift$/ } }, @_); utf8::decode($_) for @f; return sort @f }

# Öffentliche Typen ganz außen, je Name die Module, die ihn haben.
my %home;
opendir my $dir, $sources or die "$sources: $!"; my @modules = sort grep { !/^\./ && -d "$sources/$_" } readdir $dir; closedir $dir;
for my $module (@modules) {
    for my $file (files("$sources/$module")) {
        my $code = code($file);
        $home{$1}{$module} = 1 while $code =~ /^(?:@\w+(?:\([^)\n]*\))?\s+)*public\s+(?:(?:final|indirect|nonisolated)\s+|@\w+\s+)*$kind\s+([A-Z]\w*)/gm;
    }
}
keys %home > 100 or die "importe.pl findet die öffentlichen Typen nicht mehr\n";

for my $root (@ARGV) {
    my %code = map { $_ => code($_) } files($root);
    # Heißt etwas im selben Ziel genauso, ist das gemeint.
    my %own; for (values %code) { $own{$1} = 1 while /\b$kind\s+([A-Z]\w*)/g }
    for my $file (sort keys %code) {
        my $code = $code{$file};
        my %has = map { $_ => 1 } $code =~ /^[ \t]*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:(?:public|package|internal|private|fileprivate)\s+)?import\s+(?:$kind\s+)?(\w+)/gm;
        my %told;
        while ($code =~ /(?<![\w.])([A-Z]\w*)\b/g) {
            my ($name, $at) = ($1, $-[0]);
            my $from = $home{$name} or next;
            next if $own{$name} || grep { $has{$_} } keys %$from;
            my $module = join ' oder ', sort keys %$from;
            next if $told{$module}++;
            print "$file:", 1 + (substr($code, 0, $at) =~ tr/\n//), ": $name aus $module\n";
        }
    }
}
