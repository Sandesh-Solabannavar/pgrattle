# badnet.pl PORT TARGET SEED CALM: a bad network between two ports of this machine. Connections are refused, slow, come in
# pieces, stall, are reset or closed in the middle of a message, or fall silent, until the file CALM exists. Says what it did.
use strict; use warnings; use IO::Socket::INET; use IO::Select; use Socket qw(SOL_SOCKET SO_LINGER); use Time::HiRes qw(time sleep);
my ($port, $target, $seed, $calm) = @ARGV;
$| = 1; $SIG{CHLD} = 'IGNORE'; srand($seed);
my $l = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => $port, Listen => 50, ReuseAddr => 1) or die "listen: $!";
while (1) {
    my $a = $l->accept or next;
    my $s = int(rand(1 << 30));
    next if fork; # The parent's copy of the connection closes at the next round.
    srand($s); close $l;
    my $reset = sub { setsockopt($_, SOL_SOCKET, SO_LINGER, pack('ii', 1, 0)) for grep { $_ } @_; print "reset\n"; exit };
    $reset->($a) if !-e $calm && rand() < 0.1;
    my $b = IO::Socket::INET->new(PeerAddr => '127.0.0.1', PeerPort => $target) or exit;
    my $how = (qw(reset reset closed silent stalled))[rand 5];
    my $end = time + (0.05, 0.5, 2, 6)[rand 4] * rand();
    my ($size, $wait) = @{ ([65536, 0], [65536, 0.002], [1448, 0.0005], [97, 0]) [rand 4] };
    my %to = ($a => $b, $b => $a); my $both = IO::Select->new($a, $b); my $n = 0;
    $SIG{ALRM} = sub { print "stuck\n"; exit };
    while (1) {
        for my $from ($both->can_read(0.1)) {
            my $is_calm = -e $calm;
            my $got = sysread($from, my $bytes, $is_calm || ++$n % 4000 > 2000 ? 65536 : $size);
            exit if !$got;
            my $is_cut = !$is_calm && time > $end;
            # What is cut may end anywhere in a message.
            $bytes = substr($bytes, 0, int(rand(length($bytes) + 1))) if $is_cut && $how ne 'stalled';
            alarm 200;
            for (my $at = 0; $at < length $bytes;) { $at += syswrite($to{$from}, $bytes, length($bytes) - $at, $at) // exit }
            alarm 0;
            if ($is_cut) {
                $reset->($a, $b) if $how eq 'reset';
                print "$how\n";
                exit if $how eq 'closed';
                if ($how eq 'silent') { sleep 200; exit }
                sleep rand(3); $end = time + 3;
            }
            sleep $wait if $wait && !$is_calm;
        }
    }
}
