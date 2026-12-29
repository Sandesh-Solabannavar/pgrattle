#!/usr/bin/perl
# protocol.pl HOST PORT: speaks the protocol by hand and prints what the server answers, message by message. protocol.want
# has what PostgreSQL 18.7 answers. HOST may be the folder of a Unix socket.
use strict; use warnings; use Socket qw(MSG_NOSIGNAL SHUT_WR); use IO::Socket::INET; use IO::Socket::UNIX; use IO::Select; use Time::HiRes qw(sleep time);
my ($host, $port) = @ARGV; $| = 1;
my ($s, $in, $pid, $key, %oids);

sub wire { $host =~ m{^/} ? IO::Socket::UNIX->new(Peer => "$host/.s.PGSQL.$port") : IO::Socket::INET->new("$host:$port") }
sub m { my ($kind, $body) = (@_, ''); $kind . pack('N', 4 + length $body) . $body }
sub parse { my ($name, $text, @tys) = @_; main::m('P', "$name\0$text\0" . pack('n N*', scalar @tys, @tys)) }
# Formats of the parameters, the parameters, formats of the results.
sub bind_ { my ($portal, $name, $in, $params, $out) = @_; main::m('B', "$portal\0$name\0" . pack('n n*', scalar @$in, @$in) . pack('n', scalar @$params) . join('', map { defined $_ ? pack('N/a*', $_) : "\xff\xff\xff\xff" } @$params) . pack('n n*', scalar @$out, @$out)) }
sub describe { main::m('D', "$_[0]$_[1]\0") } sub execute { main::m('E', "$_[0]\0" . pack('N', $_[1] // 0)) } sub close_ { main::m('C', "$_[0]$_[1]\0") }
sub query { main::m('Q', "$_[0]\0") } sub sync { main::m('S') }

# The next message, or '' when none comes in time, or 'end'.
sub next_ {
    my $until = time + shift;
    while (length $in < 5 or length $in < 1 + unpack('x N', $in)) {
        my $left = $until - time; return '' if $left <= 0 or !IO::Select->new($s)->can_read($left);
        my $n = sysread($s, $in, 65536, length $in); return 'end' if !$n;
    }
    my $size = unpack('x N', $in); my $kind = substr($in, 0, 1); my $body = substr($in, 5, $size - 4); $in = substr($in, 1 + $size); ($kind, $body)
}
sub shown { my $v = shift; defined $v ? $v =~ /^[\x20-\x7e]*$/ ? $v : 'x' . unpack('H*', $v) : 'null' }
sub show {
    my ($kind, $body) = @_;
    if ($kind =~ /^[EN]$/) { my %f = map { /^(.)(.*)$/s ? ($1, $2) : () } split /\0/, $body; $f{M} =~ s/\d{4,}/N/g; return "$kind $f{S} $f{C} $f{M}" . ($kind eq 'E' && $f{C} !~ /^(22012|34000|XX000)$/ ? ' [' . ($f{R} // '') . ']' : '') . (defined $f{P} ? " at $f{P}" : '') . ($f{W} ? " in $f{W}" : '') }
    if ($kind eq 'T') { my ($n, $rest) = unpack('n a*', $body); my @c; for (1 .. $n) { (my ($name, $table, $column, $ty, $size, $mod, $form), $rest) = unpack('Z* N n N s> l> n a*', $rest); push @c, join(' ', $name, $table ? "column $column" : '-', $ty < 16384 ? $ty : 'own', $size, $mod, $form) } return 'T ' . join(', ', @c) }
    if ($kind eq 'D') { my ($n, $rest) = unpack('n a*', $body); my @v; for (1 .. $n) { my $l = unpack('l>', $rest); push @v, $l < 0 ? undef : substr($rest, 4, $l); $rest = substr($rest, 4 + ($l < 0 ? 0 : $l)) } return 'D ' . join('|', map { shown($_) } @v) }
    if ($kind eq 't') { my ($n, @t) = unpack('n N*', $body); return "t $n: " . join(' ', map { $_ < 16384 ? $_ : 'own' } @t) }
    if ($kind eq 'A') { my (undef, $channel, $text) = unpack('N Z* Z*', $body); return "A $channel $text" }
    if ($kind eq 'S') { my ($name, $value) = split /\0/, $body; return "S $name=$value" }
    return 'K ' . length($body) if $kind eq 'K';
    $body =~ s/\0$//; length $body ? "$kind " . shown($body) : $kind
}
# Prints what comes until so many `ReadyForQuery`, or until nothing more does.
sub hear { my ($ends, $time) = (shift // 1, shift // 5); while ($ends) { my @got = next_($time); print '  ', $got[0] eq '' ? 'nothing' : $got[0] eq 'end' ? 'the end' : show(@got), "\n"; return if $got[0] eq '' or $got[0] eq 'end'; $ends-- if $got[0] eq 'Z' } }
sub say_ { send($s, join('', @_), MSG_NOSIGNAL) }
sub quietly { say_(@_); while (1) { my @got = next_(5); die "no answer to $_[0]" if $got[0] eq '' or $got[0] eq 'end'; return if $got[0] eq 'Z' } }
sub connect_ {
    my ($version, $loud, %more) = @_; $s = wire() or die 'no server'; $in = '';
    my $body = join("\0", 'user', 'postgres', 'database', $ENV{PGDATABASE} // 'postgres', %more) . "\0\0"; say_(pack('N N', 8 + length $body, $version) . $body);
    while (1) { my @got = next_(5); die 'refused' if $got[0] eq '' or $got[0] eq 'end'; print '  ', show(@got), "\n" if $loud && $got[0] =~ /^[vKE]$/; ($pid, $key) = unpack('N a*', $got[1]) if $got[0] eq 'K'; return if $got[0] eq 'Z' }
}
sub cancel { my $w = wire(); my $k = shift; send($w, pack('N N N', 12 + length $k, 80877102, $pid) . $k, MSG_NOSIGNAL); sysread($w, my $none, 1) }
sub scene { print "\n-- $_[0]\n" }

scene 'Versions of the protocol.';
connect_(196608, 1); connect_(196610, 1); connect_(196619, 1); connect_(196610, 1, '_pq_.something', 'on'); connect_(196608, 0);

scene 'A query, an empty one, several, and one that fails among them.';
say_(query("select 1 as a, 'x'::varchar(5), null")); hear; say_(query('')); hear; say_(query('select 1; ; select 2')); hear; say_(query('select 1; select 1/0; select 2')); hear;
scene 'Errors of the plan come before the columns, others after them.';
say_(query('select 1/0 as a')); hear; quietly(query('create table t(a int primary key, b varchar(8), c text)')); say_(query('select 1/a from (select 0 as a offset 0) x')); hear;

scene 'An extended query.';
say_(parse('s', 'select $1::int + a, b, c as other from t where b = $2'), describe('S', 's'), bind_('', 's', [], [1, 'x'], [1, 0, 0]), describe('P', ''), execute(''), sync()); hear;
say_(parse('s', 'select 1'), sync()); hear; say_(close_('S', 's'), close_('S', 'none'), close_('P', 'none'), parse('s', 'select 1'), sync()); hear;
say_(parse('', 'select 1; select 2'), sync()); hear; say_(parse('', ''), bind_('', '', [], [], []), describe('P', ''), execute(''), sync()); hear;
scene 'What follows an error is skipped, up to the next Sync.';
say_(parse('', 'select wrong'), bind_('', '', [], [], []), execute(''), sync(), parse('', 'select 2'), bind_('', '', [], [], []), execute(''), sync()); hear 2;
say_(bind_('', 'none', [], [], []), sync()); hear; say_(execute('none'), sync()); hear; say_(describe('P', 'none'), sync()); hear; say_(describe('S', 'none'), sync()); hear;
scene 'Types of parameters.';
say_(parse('', 'insert into t values ($1, $2, $3)'), describe('S', ''), sync()); hear; say_(parse('', 'select $1, $2, pg_typeof($1), pg_typeof($2)', 23, 0), describe('S', ''), bind_('', '', [], [5, 'x'], []), execute(''), sync()); hear;
say_(parse('', 'select $1'), describe('S', ''), sync()); hear; say_(parse('', 'select $2::int'), sync()); hear;
say_(parse('', 'select $1', 987654321), describe('S', ''), sync()); hear;
scene 'Wrong numbers of parameters and formats.';
quietly(parse('two', 'select $1::int, $2::int'), sync());
say_(bind_('', 'two', [], [1], []), sync()); hear; say_(bind_('', 'two', [0, 0, 0], [1, 2], []), sync()); hear; say_(bind_('', 'two', [], [1, 2], [0, 0, 0]), sync()); hear; say_(bind_('', 'two', [7], [1, 2], []), sync()); hear;
say_(bind_('', 'two', [], ['x', 2], []), sync()); hear; say_(bind_('', 'two', [1], ["\0\0", 2], []), sync()); hear; say_(bind_('', 'two', [1], ["\0\0\0\0\0", "\0\0\0\1"], []), sync()); hear;
scene 'Messages with too much or too little.';
say_(main::m('Q', "select 1\0 more\0")); hear; say_(main::m('P', "a\0select 1\0\0\0more"), sync()); hear; say_(main::m('B', "\0two\0"), sync()); hear; say_(main::m('E', "\0"), sync()); hear; say_(main::m('Q', 'select 1')); hear;

scene 'Binary forms.';
say_(parse('', q{select 1::int2, -2::int8, 1.5::float8, 'x'::"char", true, '-123.4500'::numeric, date '2024-02-29', timestamptz '2024-02-29 12:00+00', interval '1 mon 2 days 3 s', '{1,null,3}'::int[], '\xdead'::bytea, row(1,'a'::text), '[1,5)'::int4range, 'a=>1'::text, '{"a": 1}'::jsonb, '10.0.0.1/8'::inet, '00000000-0000-0000-0000-000000000001'::uuid, 'b'::name, time '01:00', '12:00+01'::timetz, B'101', point '(1,2)', '1'::xid8, '{[1,2),[4,5)}'::int4multirange}), bind_('', '', [], [], [1]), execute(''), sync()); hear;
say_(parse('', 'select $1::int, $2::int[], $3::numeric, $4::text, $5::jsonb'), bind_('', '', [1], [pack('N', 7), pack('N N N N N N N N', 1, 0, 23, 2, 1, 4, 5, 4) . pack('N', 6), pack('n n n n n n', 2, 0, 0x4000, 2, 12, 3400), 'text', "\1[1]"], [0]), execute(''), sync()); hear;

scene 'Rows by portions.';
say_(query('begin'), parse('', 'select g from generate_series(1, 5) g'), bind_('p', '', [], [], []), execute('p', 2), execute('p', 2), sync()); hear 2; say_(execute('p', 2), execute('p', 2), sync()); hear;
say_(parse('', 'select g from generate_series(1, 5) g'), bind_('q', '', [], [], []), execute('q', 1), sync()); hear; say_(query('fetch 2 from q')); hear; say_(execute('q', 1), describe('P', 'q'), sync()); hear;
say_(bind_('q', '', [], [], []), sync()); hear; say_(query('commit')); hear; say_(execute('q'), sync()); hear;
say_(parse('', q{insert into t select g, 'v' || g from generate_series(1, 3) g returning a, b}), bind_('', '', [], [], []), describe('P', ''), execute('', 1), execute(''), sync()); hear; say_(query('select count(*) from t')); hear;

scene 'All up to a Sync is one transaction, unless it has its own.';
say_(parse('', 'insert into t values (10)'), bind_('', '', [], [], []), execute(''), parse('', 'insert into t values (10)'), bind_('', '', [], [], []), execute(''), sync()); hear; say_(query('select count(*) from t where a = 10')); hear;
say_(parse('', 'begin'), bind_('', '', [], [], []), execute(''), parse('', 'insert into t values (11)'), bind_('', '', [], [], []), execute(''), parse('', 'commit'), bind_('', '', [], [], []), execute(''), parse('', 'select 1/(a - a) from t'), bind_('', '', [], [], []), execute(''), sync()); hear; say_(query('delete from t where a >= 10')); hear;

scene 'After an error, all up to the next Sync is left out.';
quietly(query('begin'), query('savepoint a')); hear 1, 0.3; say_(parse('', 'select 1/count(*) from t where false'), bind_('', '', [], [], []), execute(''), query('release a'), main::m('H'), main::m('F', pack('N n n n', 1, 0, 0, 0)), main::m('d', 'x'), main::m('c'), sync()); hear; say_(query('rollback to a; release a')); hear; quietly(query('commit'));
say_(parse('', 'select 1/count(*) from t where false'), bind_('', '', [], [], []), execute(''), query('select 1'), parse('', 'select 2'), sync(), query('select 3')); hear 2;
say_(parse('', 'select $1::cidr'), bind_('', '', [1], [pack('CCCCC4', 2, 4, 1, 4, 127, 0, 0, 1)], []), sync()); hear; say_(bind_('', '', [1], [pack('CCCCC4', 2, 40, 1, 4, 127, 0, 0, 1)], []), sync()); hear; say_(bind_('', '', [1], [pack('CCCCC4', 5, 4, 1, 4, 127, 0, 0, 1)], []), sync()); hear; say_(bind_('', '', [1], [pack('CCCCC2', 2, 4, 1, 2, 127, 0)], []), sync()); hear;

scene 'A cursor with binary forms gives those that are asked for, and by a query its own.';
quietly(query('begin')); quietly(query('declare c binary cursor for select 258 union all select 1 union all select 2')); say_(parse('', 'fetch 1 from c'), bind_('', '', [], [], []), describe('P', ''), execute(''), sync()); hear;
say_(parse('', 'fetch 1 from c'), bind_('', '', [], [], [1]), execute(''), sync(), query('fetch 1 from c'), query('commit')); hear 3;

scene 'Plans that are out of date.';
quietly(parse('all', 'select * from t'), parse('put', 'insert into t(c) values ($1)'), sync()); quietly(query('alter table t add d int'));
say_(bind_('', 'all', [], [], []), execute(''), sync()); hear; quietly(query('alter table t alter c type int using null')); say_(bind_('', 'put', [], ['1'], []), execute(''), sync()); hear;
quietly(query(q{create type e as enum ('a', 'b')})); quietly(query(q{drop type e})); quietly(query(q{create type e as enum ('c', 'b')})); quietly(query(q{create table u(x e)})); say_(parse('fresh', q{insert into u values ('c') returning x}), bind_('', 'fresh', [], [], []), execute(''), sync()); hear; quietly(query('drop table u'));

quietly(query('create table u(x e)')); quietly(parse('stale', 'insert into u values ($1::e)'), sync()); quietly(query('drop table u'), query('drop type e'), query(q{create type e as enum ('c', 'b')}), query('create table u(x e)')); hear 3; say_(bind_('', 'stale', [], ['c'], []), execute(''), sync()); hear; quietly(query('drop table u'));

scene 'COPY.';
say_(query('copy t(a, b) from stdin')); hear 1, 0.3; say_(main::m('d', "20\tx\n21\t"), main::m('d', "y\n"), main::m('c')); hear; say_(query('copy t(a, b) from stdin'), main::m('d', "22\tx\n"), main::m('f', "stop\0")); hear;
say_(query('copy t(a, b) from stdin'), main::m('d', "x\tx\n"), main::m('c'), query('select 1')); hear 2; say_(query('copy (select a, b from t where a >= 20 order by a) to stdout')); hear; say_(query('copy (select 1, null::text) to stdout binary')); hear;
say_(parse('', 'copy t(a, b) from stdin'), bind_('', '', [], [], []), describe('P', ''), execute(''), sync(), main::m('d', "23\tx\n"), main::m('c'), sync()); hear;
say_(query('copy t(a, b) from stdin'), query('select 1')); hear; connect_(196608, 0);

scene 'A function call.';
say_(main::m('F', pack('N n n n N a4 N a4 n', 141, 1, 1, 2, 4, pack('N', 6), 4, pack('N', 7), 1))); hear; say_(main::m('F', pack('N n n n', 141, 0, 0, 0))); hear; say_(main::m('F', pack('N n n n', 1, 0, 0, 0))); hear;

scene 'A call whose argument is declared as void, as JDBC does for results.';
quietly(query('create procedure twice(a int, inout b int) language plpgsql as $$begin b := a * 2; end$$')); say_(parse('', 'call twice($1, $2)', 23, 2278), describe('S', ''), bind_('', '', [], [4, undef], []), execute(''), sync()); hear; say_(query('drop procedure twice')); hear;

scene 'Notifications come at once, but not in a transaction.';
quietly(query('listen news')); my @first = ($s, $in); connect_(196608, 0); quietly(query(q{notify news, 'one'})); my @other = ($s, $in); ($s, $in) = @first; hear 1, 0.3;
say_(query('begin')); hear; @first = ($s, $in); ($s, $in) = @other; quietly(query(q{notify news, 'two'})); ($s, $in) = @first; hear 1, 0.3; say_(query('commit')); hear;

scene 'Cancels.';
cancel($key ^ "\1" x length $key); connect_(196610, 0); say_(query('select 1 as a, pg_sleep(5)')); sleep 0.3; cancel("\0" x 32); hear 1, 0.3; cancel($key); hear;
cancel($key); sleep 0.2; say_(query('select 2')); hear; say_(parse('', 'select 1, pg_sleep(5)'), bind_('', '', [], [], []), describe('P', ''), execute(''), sync()); sleep 0.3; cancel($key); hear;

scene 'Timeouts.';
quietly(query(q{set statement_timeout = '200ms'})); say_(query('select pg_sleep(5)')); hear; say_(query('select 1')); hear;
say_(parse('', 'select pg_sleep(0.05)'), (bind_('', '', [], [], []), execute('')) x 30, sync()); { my %seen; while (1) { my @got = next_(5); last if $got[0] eq '' or $got[0] eq 'end'; print '  ', show(@got), "\n" if $got[0] eq 'E'; last if $got[0] eq 'Z' } }
say_(parse('', 'select g from generate_series(1, 2) g, pg_sleep(0.15)'), bind_('p', '', [], [], []), execute('p', 1), parse('', 'select pg_sleep(0.15)'), bind_('', '', [], [], []), execute(''), sync()); hear;
say_(parse('', 'select g from generate_series(1, 2) g, pg_sleep(0.12)'), bind_('p', '', [], [], []), execute('p'), parse('', 'select pg_sleep(0.12)'), bind_('', '', [], [], []), execute(''), sync()); hear;
say_(parse('', 'select g from generate_series(1, 2) g'), bind_('p', '', [], [], []), execute('p', 1), main::m('H')); sleep 0.4; say_(execute('p', 1), sync()); hear;
quietly(query('reset statement_timeout')); quietly(query(q{set idle_in_transaction_session_timeout = '200ms'})); sleep 0.4; say_(query('begin')); hear 2, 1;
connect_(196608, 0); quietly(query(q{set idle_session_timeout = '200ms'})); hear 1, 1; connect_(196608, 0); quietly(query(q{set transaction_timeout = '200ms'})); sleep 0.4; say_(query('select 1')); hear; say_(query('select pg_sleep(5)')); hear;

scene 'The end.';
connect_(196608, 0); say_(query('drop table t'), query('drop type e'), query('select 1'), main::m('X')); hear 4; connect_(196608, 0); say_('?' . pack('N', 4)); hear;
