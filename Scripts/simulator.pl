#!/usr/bin/env perl
# Wählt einen Simulator, dessen System zum SDK passt. Einzige Stelle dafür, benutzt von uitests.sh und bilder.sh. Beispiele in teile-test.sh.
# Perl statt Python, weil die Beispiele auch unter Linux im Swift-Container laufen, und dort gibt es kein Python.
# Aufruf: xcrun simctl list devices available -j | Scripts/simulator.pl <iOS|watchOS> <Version des SDK> <Wunsch 1> [Wunsch 2 …]
# Ausgabe: Kennung, Laufzeit und Name, getrennt durch Tabs.
# Das System geht vor dem Gerät: zuerst die neueste Laufzeit, die nicht neuer ist als das SDK, darin der erste Wunsch, den es gibt.
# Eine ältere Hauptversion als das SDK zählt nicht, sonst liefe die App mit SDK 27 unbemerkt auf iOS 26.
use strict;
use warnings;
use JSON::PP;

my ($system, $sdk, @wishes) = @ARGV;

# „27-2“ oder „27.2“ als vergleichbare Zahl. Dahinter kann noch ein Gerät stehen: Das iPhone Duo hat ein eigenes iOS 27.2 („iOS-27-2-iPhone19…“).
sub number { my ($digits) = $_[0] =~ /^([0-9.-]*)/; my @part = $digits =~ /\d+/g; return sprintf '%05d%05d%05d', map { $part[$_] // 0 } 0 .. 2 }
sub major { return substr $_[0], 0, 5 }

my $devices = decode_json(do { local $/; <STDIN> })->{devices};
my %version = map { /\.\Q$system\E-([^.]*)$/ && @{ $devices->{$_} } ? ($_ => number($1)) : () } keys %$devices;
my $limit = number($sdk);

for my $runtime (sort { $version{$b} cmp $version{$a} || $a cmp $b } keys %version) {
    next if $version{$runtime} gt $limit || major($version{$runtime}) ne major($limit);
    for my $wish (@wishes) {
        for my $device (@{ $devices->{$runtime} }) {
            # Uhren heißen „Apple Watch Series 12 (42mm)“, da reicht ein Teil. „iPhone 17“ steckt auch in „iPhone 17 Pro“.
            next unless $device->{name} eq $wish || $system eq 'watchOS' && index($device->{name}, $wish) >= 0;
            print join("\t", $device->{udid}, $runtime, $device->{name}), "\n";
            exit 0;
        }
    }
}
my $there = join(', ', map { s/.*\.//r } sort keys %version) || 'keine';
die "::error title=Kein passender Simulator::Gesucht: " . join(', ', @wishes) . " mit derselben Hauptversion wie das SDK ($system $sdk), höchstens $sdk. Vorhandene Laufzeiten: $there\n";
