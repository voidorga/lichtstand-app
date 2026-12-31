# Gemeinsames Lesen von Swift für `mehrzeilig.pl`, `haptik.pl` und `importe.pl`.
use strict; use warnings; use utf8;

# Gleich langer Text, in dem Zeichenketten samt Einsetzungen und Kommentare leer sind. So zählt keine Klammer darin mit.
sub blank {
    my $all = shift; my $out = ''; my @in;     # je offener Zeichenkette ihr Ende, je offener Einsetzung die Zahl ihrer Klammern
    while ($all =~ /\G("""|"|\\\(|\\.|\/\/[^\n]*|\/\*(?s:.*?)\*\/|[()]|\n|[^"\\\/()\n]+|.)/gs) {
        my ($t, $from) = ($1, $-[0]); my $top = $in[-1]; my $isText = defined $top && $top =~ /"/; my $show = 0;
        if ($t =~ /^"/) {
            if (!$isText) { $show = !@in; push @in, $t } elsif ($t eq $top) { pop @in; $show = !@in }
            elsif ($top eq '"') { pop @in; pos($all) = $from + 1; $t = '"'; $show = !@in }
        }
        elsif ($isText) { push @in, 1 if $t eq '\\('; if ($t =~ m{^//}) { pos($all) = $from + 2; $t = '//' } elsif ($t =~ m{^/\*}) { pos($all) = $from + 2; $t = '/*' } }     # „https://“ ist kein Kommentar
        elsif (defined $top) { if ($t =~ /^\\?\($/) { $in[-1]++ } elsif ($t eq ')') { pop @in if !--$in[-1] } }
        else { $show = $t !~ m{^/[/*]} }
        $out .= $show ? $t : $t =~ s/[^\n]/ /gr;
    }
    return $out;
}

1;
