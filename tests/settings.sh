#!/bin/bash
# settings.sh SERVER: postgresql.conf, ALTER SYSTEM, arguments, pg_reload_conf(), Unix sockets, and ANALYZE without being asked, locales.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-settings.XXXXXX") failed=0 port=5521
trap 'kill -9 $server 2>/dev/null; rm -rf "$d"' EXIT
at() { psql -X -qAt -h "$d" -p $port -U postgres postgres "$@" 2>&1; }
start() { "$binary" -D "$d/data" -p $port -k "$d" "$@" >> "$d/log" 2>&1 & server=$!; for _ in $(seq 100); do [[ $(at -c 'select 1') == 1 ]] && return; kill -0 $server 2> /dev/null || return; sleep 0.05; done; }
stop() { kill -9 $server; wait $server 2> /dev/null; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
start
is "a Unix socket" "$(at -c "select client_addr is null, client_port from pg_stat_activity where pid = pg_backend_pid(); show unix_socket_directories; show max_connections")" $'t|-1\n'"$d"$'\n100'
is "through both" "$(psql -X -qAt -h 127.0.0.1 -p $port -U postgres postgres -c 'show port')" $port
cat >> "$d/data/postgresql.conf" <<END
work_mem = 8MB      # a comment
Search_Path 'one, "Two"'
max_connections = 12
work_mem = '6MB'
my.own = 'it''s'
END
is "not read yet" "$(at -c 'show work_mem')" 4MB
is "read again" "$(at -c "set statement_timeout = 5000; select pg_reload_conf()" -c "select 1" -c "show work_mem; show search_path; show my.own; show max_connections; show statement_timeout")" $'t\n1\n6MB\none, "Two"\nit\'s\n100\n5s'
is "where from" "$(at -c "select name, setting, source, right(sourcefile, 16), sourceline > 1, pending_restart from pg_settings where name in ('work_mem', 'port', 'max_connections', 'enable_sort') order by 1")" \
  $'enable_sort|on|default|||f\nmax_connections|100|default|||t\nport|5521|command line|||f\nwork_mem|6144|configuration file|/postgresql.conf|t|f'
is "the file" "$(at -c 'select name, setting, applied, error from pg_file_settings order by seqno')" \
  $'work_mem|8MB|f|\nSearch_Path|one, "Two"|t|\nmax_connections|12|f|parameter "max_connections" cannot be changed without restarting the server\nwork_mem|6MB|t|\nmy.own|it\'s|t|'
is "a session's own" "$(at -c "set work_mem = '1MB'" -c "alter system set work_mem = '7MB'" -c "select pg_reload_conf()" -c "show work_mem" -c "reset work_mem" -c "show work_mem")" $'t\n1MB\n7MB'
is "ALTER SYSTEM" "$(at -c "alter system set search_path to \"\$user\", public; alter system set timezone = 'Europe/Berlin'" -c "alter system set search_path to \"\$user\", public" -c "alter system set timezone = 'Europe/Berlin'" -c "alter system set nonsense = 1" -c "alter system set port = 'x'" -c "alter system set work_mem = '1kB'" -c "alter system set role = 'me'" -c "alter system set my.own = 'a\\b''c'" -c "select pg_reload_conf()" -c "select 1" -c "show search_path; show timezone; show my.own; select '2024-07-01 12:00+00'::timestamptz")" \
  $'ERROR:  ALTER SYSTEM cannot run inside a transaction block\nERROR:  unrecognized configuration parameter "nonsense"\nERROR:  invalid value for parameter "port": "x"\nERROR:  1 kB is outside the valid range for parameter "work_mem" (64 kB .. 2147483647 kB)\nERROR:  parameter "role" cannot be changed\nt\n1\n"$user", public\nEurope/Berlin\na\\b\'c\n2024-07-01 14:00:00+02'
is "taken back" "$(at -c "alter system reset timezone" -c "select pg_reload_conf()" -c "show timezone" -c "alter system reset all" -c "select pg_reload_conf()" -c "show work_mem" -c "create role joe login")" $'t\nUTC\nt\n6MB'
is "others may not" "$(psql -X -qAt -h "$d" -p $port -U joe postgres -c "alter system set work_mem = '1MB'" -c "select count(sourcefile) from pg_settings" -c "select pg_reload_conf()" 2>&1)" $'ERROR:  permission denied to set parameter "work_mem"\n0\nERROR:  permission denied for function pg_reload_conf'
echo 'oops' >> "$d/data/postgresql.conf"; is "a broken file changes nothing" "$(at -c "select pg_reload_conf()" -c "show work_mem"; grep -c 'syntax error in file .*, near end of line' "$d/log")" $'t\n6MB\n1'
stop; start; is "a broken file stops a start" "$(tail -n 1 "$d/log" | sed 's/.*FATAL/FATAL/; s/file ".*" line [0-9]*/file/')" 'FATAL:  syntax error in file, near end of line'
sed -i '$d' "$d/data/postgresql.conf"; start -c work_mem=9MB --enable-sort=off -h ''
is "after a restart" "$(at -c "show max_connections; show work_mem; show enable_sort; show listen_addresses; select source from pg_settings where name = 'work_mem'"; psql -h 127.0.0.1 -p $port -U postgres -c 'select 1' 2>&1 | grep -c refused)" $'12\n9MB\noff\n\ncommand line\n1'
at -c "alter system set autovacuum_naptime = '1s'" -c "select pg_reload_conf()" -c "create table public.worn (a int); create table public.left_alone (a int) with (autovacuum_enabled = off)" \
  -c "insert into public.worn select generate_series(1, 1000); insert into public.left_alone select a from public.worn; delete from public.worn where a > 500" > /dev/null
for _ in $(seq 250); do [[ $(at -c "select count(*) from pg_stats where tablename = 'worn'") == 1 ]] && break; sleep 0.1; done
is "ANALYZE by itself" "$(at -c "select relname, autovacuum_count > 0, autoanalyze_count > 0, analyze_count, n_mod_since_analyze from pg_stat_user_tables order by 1")" $'left_alone|f|f|0|1000\nworn|t|t|0|0'
for _ in $(seq 9); do at -c 'select pg_sleep(1)' > /dev/null & done; sleep 0.5
is "too many" "$(psql -X -qAt -h "$d" -p $port -U joe postgres -c 'select 1' 2>&1 | sed 's/.*FATAL/FATAL/')" 'FATAL:  remaining connection slots are reserved for roles with the SUPERUSER attribute'
is "room for one that helps" "$(at -c 'select 1')" 1
sed -i 's/^local .*/local all joe reject/' "$d/data/pg_hba.conf"; is "pg_hba.conf" "$(psql -X -h "$d" -p $port -U joe postgres 2>&1 | sed 's/.*FATAL/FATAL/')" 'FATAL:  pg_hba.conf rejects connection for host "[local]", user "joe", database "postgres", no encryption'
echo 'local all all trust' > "$d/data/pg_hba.conf"; stop; start -c shared_preload_libraries=nothing; is "an unknown library stops a start" "$(tail -n 1 "$d/log" | sed 's/.*FATAL/FATAL/')" 'FATAL:  could not access file "nothing": No such file or directory'
start -c log_line_prefix= -c shared_preload_libraries=auth_delay,passwordcheck -c auth_delay.milliseconds=300 -c session_preload_libraries=auto_explain -c auto_explain.log_min_duration=0; : > "$d/log"
is "a weak password" "$(at -c "create role eve login password 'eve'" | head -1)$(at -c "create role eve login password 'good 1 for all'")" 'ERROR:  password is too short'
at -c "prepare p (int) as select count(*) from public.worn where a < \$1; execute p(7)" -c "set auto_explain.log_min_duration = '1min'; select 5" > /dev/null
is "auto_explain" "$(grep -A 9 '^LOG:  duration' "$d/log" | grep -v '^[A-Z]' | sed 's/ *(cost.*//')" $'\tQuery Text: prepare p (int) as select count(*) from public.worn where a < $1; execute p(7)\n\tQuery Parameters: $1 = \'7\'\n\tAggregate\n\t  ->  Seq Scan on worn\n\t        Filter: (a < $1)'
echo 'host all eve all scram-sha-256' > "$d/data/pg_hba.conf"; before=$(date +%s%N); PGPASSWORD=no psql -X -h 127.0.0.1 -p $port -U eve postgres 2> /dev/null
is "auth_delay" $(( $(date +%s%N) - before > 300000000 )) 1
# A locale as the C library keeps one, with the German names, here in a folder of its own. PostgreSQL gives the same answers with its de_DE.UTF-8.
perl - "$d/locales/de_XX.utf8" <<'END'
my ($dir) = @ARGV; mkdir $dir =~ s!/[^/]*$!!r; mkdir $dir;
sub category {
    my ($name, $number, @fields) = @_; my ($at, $all) = (8 + 4 * @fields, '');
    my @places = map { my $p = $at + length $all; $all .= "$_\0"; $p } @fields;
    open my $f, '>', "$dir/$name" or die; print $f pack('V*', 0x20031115 ^ $number, scalar @fields, @places), $all;
}
my @days = qw(Sonntag Montag Dienstag Mittwoch Donnerstag Freitag Samstag);
my @months = qw(Januar Februar März April Mai Juni Juli August September Oktober November Dezember);
my @short = qw(Jan Feb Mär Apr Mai Jun Jul Aug Sep Okt Nov Dez);
category('LC_TIME', 2, map({ substr $_, 0, 2 } @days), @days, @short, @months, ('') x 72, 'UTF-8');
category('LC_NUMERIC', 1, ',', '.', "\3", ',', '.', 'UTF-8');
category('LC_MONETARY', 4, 'EUR ', '€', ',', '.', "\3", '', '-', "\2", "\2", '', "\1", '', "\1", "\1", "\1", ('') x 30, 'UTF-8');
END
echo 'local all all trust' > "$d/data/pg_hba.conf"; stop; LOCPATH="$d/locales" start -c lc_time=xx_XX
is "a locale that isn't there" "$(at -c "show lc_time" -c "set lc_time = 'xx_XX'" -c "set lc_monetary = '../de_XX.utf8'" -c "set lc_numeric = 'en_US.UTF-8'"; grep -c 'locale "xx_XX" of parameter "lc_time" is unknown' "$d/log")" \
  $'C\nERROR:  invalid value for parameter "lc_time": "xx_XX"\nERROR:  invalid value for parameter "lc_monetary": "../de_XX.utf8"\n1'
german="set lc_time = 'de_XX.UTF-8'; set lc_numeric = 'de_XX.utf8'; set lc_monetary = 'de_XX.UTF-8'"
is "names in another language" "$(at -c "$german" -c "select to_char(date '2024-03-05', 'TMDay TMDY, DD TMMonth TMMON; Day Mon')" -c "select to_date('5 MÄRZ 2024', 'DD TMMonth YYYY'), to_date('5 Dez 2024', 'DD TMMon YYYY')" -c "select to_date('5 March 2024', 'DD TMMonth YYYY')" 2>&1)" \
  $'Dienstag DI, 05 März MÄR; Tuesday   Mar\n2024-03-05|2024-12-05\nERROR:  invalid value "March" for "Month"\nDETAIL:  The given value did not match any of the allowed values for this field.'
is "numbers and money in another language" "$(at -c "$german" -c "select to_char(-1234567.891, 'S9G999G999D99L'), to_char(1234.5, '9,999.9'), to_number('1.234,56-', '9G999D99S')" \
  -c "select '-1.234,565 €'::money, 5::money::numeric, '7,5'::money * 2" -c "select '\$1'::money" \
  -c "create table public.paid (a money default '1,50' check (a > '0,75'), b money generated always as (a + '1.000 €') stored); create view public.pays as select a + '2,25' as c from public.paid; insert into public.paid default values; table public.paid; table public.pays" 2>&1)" \
  $'-1.234.567,89€| 1,234.5|-1234.56\n-1.234,57 €|5.00|15,00 €\nERROR:  invalid input syntax for type money: "$1"\nLINE 1: select \'$1\'::money\n               ^\n1,50 €|1.001,50 €\n3,75 €'
is "what is kept is the same in each language" "$(at -c "insert into public.paid default values; select * from public.paid, public.pays limit 1; select pg_get_constraintdef(oid) from pg_constraint where conrelid = 'public.paid'::regclass and contype = 'c'" -c "$german; insert into public.paid values ('0,50')" 2>&1 | head -4)" \
  $'$1.50|$1,001.50|$3.75\nCHECK ((a > \'$0.75\'::money))\nERROR:  new row for relation "paid" violates check constraint "paid_a_check"\nDETAIL:  Failing row contains (0,50 €, 1.000,50 €).'
# What the files name may be gone. That keeps neither the server nor a session from starting.
at -c "create role gone login" -c "alter role gone set default_tablespace = 'nosuch'" -c "alter role gone set temp_tablespaces = 'nosuch'" > /dev/null; cp "$d/data/postgresql.conf" "$d/conf"
printf '%s\n' "default_tablespace = nosuch" "temp_tablespaces = nosuch" "default_table_access_method = nosuch" "default_text_search_config = nosuch" >> "$d/data/postgresql.conf"; stop; start
is "names of what isn't there" "$(at -c "create table public.gone (a int)" -c "create temp table b using heap as select 1 as a; select a from b" -c "select to_tsvector('a')" -c "alter system set default_tablespace = 'nosuch'")" \
  $'ERROR:  access method "nosuch" does not exist\n1\nERROR:  text search configuration "nosuch" does not exist\nERROR:  invalid value for parameter "default_tablespace": "nosuch"\nDETAIL:  Tablespace "nosuch" does not exist.'
cp "$d/conf" "$d/data/postgresql.conf"
is "a session's too" "$(psql -X -qAt -h "$d" -p $port -U gone postgres -c 'show temp_tablespaces' 2>&1)" $'WARNING:  invalid value for parameter "default_tablespace": "nosuch"\nDETAIL:  Tablespace "nosuch" does not exist.\nnosuch'
stop; : > "$d/log"; start -c allow_alter_system=off -c track_activity_query_size=100 -c external_pid_file="$d/pid" -c unix_socket_group="$(id -g)" -c shared_buffers=16MB -c max_wal_size=2MB -c checkpoint_timeout=30s -h ''
is "ALTER SYSTEM can be off" "$(at -c "alter system set work_mem = '1MB'")" 'ERROR:  ALTER SYSTEM is not allowed in this environment'
is "a PID file and the socket's group" "$(cat "$d/pid") $(stat -c %g "$d/.s.PGSQL.$port")" "$server $(id -g)"
is "how much of a statement others see" "$(at -c "select length(query) /* $(printf 'é%.0s' $(seq 99)) */ from pg_stat_activity where pid = pg_backend_pid()" -c "set track_activities = off" -c "select state, query, query_start from pg_stat_activity where pid = pg_backend_pid()")" $'61\ndisabled||'
is "= NULL" "$(at -c "set transform_null_equals = on; select 1 = null, null = null; reset transform_null_equals; select 1 = null")" 'f|t'
is "quotes after a backslash" "$(at -c "select E'it\\'s'; set backslash_quote = off" -c "select E'it\\'s'")" $'it\'s\nERROR:  unsafe use of \\\' in a string literal\nLINE 1: select E\'it\\\'s\'\n                   ^\nHINT:  Use \'\' to write quotes in strings. \\\' is insecure in client-only encodings.'
is "temp_file_limit" "$(at -c "create table public.large as select i, repeat('x', 200) as b from generate_series(1, 400000) i" -c "set temp_file_limit = '1MB'" -c "select count(*) from (select * from public.large order by b, i desc offset 0) x" -c "reset temp_file_limit" -c "select count(*) from (select * from public.large order by b, i desc offset 0) x")" $'ERROR:  temporary file size exceeds "temp_file_limit" (1024kB)\n400000'
for _ in $(seq 100); do grep -q 'too frequently' "$d/log" && break; sleep 0.1; done
is "checkpoint_warning" "$(grep -m 1 -A 1 'too frequently' "$d/log" | sed 's/.*\(LOG\|HINT\)/\1/; s/([0-9]* seconds\?/(N seconds/')" $'LOG:  checkpoints are occurring too frequently (N seconds apart)\nHINT:  Consider increasing the configuration parameter "max_wal_size".'
# The log: each step of a connection, statements with their parameters and times, errors, waits, and other forms and files.
echo 'local all all trust' > "$d/data/pg_hba.conf"; stop; : > "$d/log"
start -c log_statement=mod -c log_connections=all -c log_disconnections=on -c log_lock_waits=on -c deadlock_timeout=100ms -c 'log_line_prefix=%q%a|%u@%d|%l|%e|%-7i|' -c log_checkpoints=off
for _ in $(seq 100); do grep -q disconnection "$d/log" && break; sleep 0.05; done; : > "$d/log"
at -c "create table public.q (a int primary key, b text)" -c "select 1" -c "select nope" -c "prepare p as insert into public.q values (\$1, \$2)" -c "execute p(1, 'x')" -c "do \$\$ begin raise log 'noted'; raise notice 'not noted'; end \$\$" > /dev/null
printf '%s\n' "insert into public.q values (\$1, \$2) \\bind 2 'it''s' \\g" "select 1/\$1 \\bind 0 \\g" "set log_min_duration_statement = 0;" "select 7;" | at > /dev/null
is "the log" "$(sed 's/time: [0-9:.]*/time: T/; s/[0-9.]* ms/N ms/g; s/ (.*pg_hba.conf:/ (pg_hba.conf:/' "$d/log")" "$(cat <<'END'
[unknown]|[unknown]@[unknown]|1|00000|       |LOG:  connection received: host=[local]
[unknown]|[unknown]@[unknown]|2|00000|       |LOG:  connection authenticated: user="postgres" method=trust (pg_hba.conf:1)
psql|postgres@postgres|3|00000|idle   |LOG:  connection authorized: user=postgres database=postgres application_name=psql
psql|postgres@postgres|4|00000|idle   |LOG:  connection ready: setup total=N ms, fork=N ms, authentication=N ms
psql|postgres@postgres|5|00000|CREATE TABLE|LOG:  statement: create table public.q (a int primary key, b text)
psql|postgres@postgres|6|42703|SELECT |ERROR:  column "nope" does not exist at character 8
psql|postgres@postgres|6|42703|SELECT |STATEMENT:  select nope
psql|postgres@postgres|7|00000|PREPARE|LOG:  statement: prepare p as insert into public.q values ($1, $2)
psql|postgres@postgres|8|00000|EXECUTE|LOG:  statement: execute p(1, 'x')
psql|postgres@postgres|8|00000|EXECUTE|DETAIL:  prepare: prepare p as insert into public.q values ($1, $2)
psql|postgres@postgres|9|00000|DO     |LOG:  noted
psql|postgres@postgres|9|00000|DO     |CONTEXT:  PL/pgSQL function inline_code_block line 1 at RAISE
psql|postgres@postgres|9|00000|DO     |STATEMENT:  do $$ begin raise log 'noted'; raise notice 'not noted'; end $$
psql|postgres@postgres|10|00000|idle   |LOG:  disconnection: session time: T user=postgres database=postgres host=[local]
[unknown]|[unknown]@[unknown]|1|00000|       |LOG:  connection received: host=[local]
[unknown]|[unknown]@[unknown]|2|00000|       |LOG:  connection authenticated: user="postgres" method=trust (pg_hba.conf:1)
psql|postgres@postgres|3|00000|idle   |LOG:  connection authorized: user=postgres database=postgres application_name=psql
psql|postgres@postgres|4|00000|idle   |LOG:  connection ready: setup total=N ms, fork=N ms, authentication=N ms
psql|postgres@postgres|5|00000|INSERT |LOG:  execute <unnamed>: insert into public.q values ($1, $2) 
psql|postgres@postgres|5|00000|INSERT |DETAIL:  Parameters: $1 = '2', $2 = 'it''s'
psql|postgres@postgres|6|22012|SELECT |ERROR:  division by zero
psql|postgres@postgres|6|22012|SELECT |STATEMENT:  select 1/$1 
psql|postgres@postgres|7|00000|SET    |LOG:  duration: N ms  statement: set log_min_duration_statement = 0;
psql|postgres@postgres|8|00000|SELECT |LOG:  duration: N ms  statement: select 7;
psql|postgres@postgres|9|00000|idle   |LOG:  disconnection: session time: T user=postgres database=postgres host=[local]
END
)"
: > "$d/log"; at -c "begin; delete from public.q; select pg_sleep(0.6); commit" > /dev/null & waited=$!; sleep 0.2; at -c "delete from public.q" > /dev/null; wait $waited
is "a wait for a lock" "$(grep -oE 'still waiting for ShareLock on transaction|acquired ShareLock on transaction|Process holding the lock' "$d/log")" $'still waiting for ShareLock on transaction\nProcess holding the lock\nacquired ShareLock on transaction'
stop; start -c logging_collector=on -c log_destination=stderr,csvlog,jsonlog -c log_filename=a.log
is "its files" "$(at -c "select pg_current_logfile(), pg_current_logfile('jsonlog'), pg_rotate_logfile()" -c "select 'a,\"b', nope"; cat "$d/data/current_logfiles"; grep -c 'nope' "$d/data/log/a.log")" \
  $'log/a.log|log/a.json|t\nERROR:  column "nope" does not exist\nLINE 1: select \'a,"b\', nope\n                       ^\nstderr log/a.log\ncsvlog log/a.csv\njsonlog log/a.json\n2'
is "their forms" "$(grep -c ',ERROR,42703,"column ""nope"" does not exist",,,,,,"select '"'a,\"\"b'"', nope",16,,"psql","client backend",,0$' "$d/data/log/a.csv"; grep -c '"message":"column \\"nope\\" does not exist","statement":"select '"'a,\\\\\"b'"', nope","cursor_position":16' "$d/data/log/a.json")" $'1\n1'
stop; start -c shared_preload_libraries=pg_prewarm -c exit_on_error=on -c log_statement_stats=on -c logging_collector=off; : > "$d/log"
is "an error ends a session" "$(at -c "select 1/0" -c "select 2" | head -3)" $'FATAL:  division by zero\nserver closed the connection unexpectedly\n\tThis probably means the server terminated abnormally'
is "what a statement took" "$(at -c "select 3"; grep -c 'QUERY STATISTICS' "$d/log")" $'3\n1'
at -c "create extension pg_prewarm schema public" -c "select count(*) from public.worn" > /dev/null; is "what is in memory" "$(at -c "select public.autoprewarm_dump_now() > 0"; head -c 2 "$d/data/autoprewarm.blocks")" $'t\n<<'
stop; start -c shared_preload_libraries=pg_prewarm; is "it is read again" "$(for _ in $(seq 50); do grep -q 'autoprewarm successfully prewarmed' "$d/log" && break; sleep 0.1; done; grep -c 'autoprewarm successfully prewarmed' "$d/log")" 1
stop; is "without a server" "$(printf 'select 1 as a, null as b;\nselect nope\n;' | "$binary" --single -D "$d/data" postgres 2> /dev/null | tr '\t' ' ' | grep -v stand-alone)" \
  $'\nbackend>   1: a (typeid = 23, len = 4, typmod = -1, byval = t)\n  2: b (typeid = 25, len = -1, typmod = -1, byval = f)\n ----\n  1: a = "1" (typeid = 23, len = 4, typmod = -1, byval = t)\n ----\nbackend> backend> backend> '
chmod 755 "$d/data"; is "a folder open to others" "$("$binary" -D "$d/data" -p $port 2>&1 | grep -o 'FATAL.*' | sed 's/".*"/THIS/')" 'FATAL:  data directory THIS has invalid permissions'; chmod 700 "$d/data"

# Signals, and PostgreSQL's own pg_ctl, which sends them.
ctl=$(ls -d /usr/lib/postgresql/*/bin/pg_ctl | tail -1); export PGHOST=$d; log=$d/ctl.log
run() { "$ctl" -D "$d/data" -p "$binary" -l "$log" -o "-p $port -k $d" -s -w "$@" 2>&1; echo $?; }
pid() { head -1 "$d/data/postmaster.pid"; }
gone() { for _ in $(seq 100); do [[ -e $d/data/postmaster.pid ]] || { echo gone; return; }; sleep 0.05; done; echo still; }
: > "$log"; is "pg_ctl start" "$(run start; at -c 'create table public.kept as select 1 as a')" 0
is "pg_ctl status" "$("$ctl" -D "$d/data" status | head -1)" "pg_ctl: server is running (PID: $(pid))"
echo "work_mem = 9MB" >> "$d/data/postgresql.conf"; is "pg_ctl reload" "$(run reload; sleep 0.3; at -c 'show work_mem')" $'0\n9MB'
is "pg_ctl promote" "$(run promote)" $'pg_ctl: cannot promote server; server is not in standby mode\n1'
(at -c 'select pg_sleep(1.5), 7' > "$d/slept") & sleep 0.5; kill -TERM "$(pid)"; sleep 0.3
is "nobody comes in any more" "$(at -c 'select 1' | grep -c 'the database system is shutting down')" 1; is "SIGTERM waits for a client" "$(gone; cat "$d/slept")" $'gone\n|7'
run start > /dev/null; (at -c 'select pg_sleep(20)' > "$d/slept") & sleep 0.5; kill -TERM "$(pid)"; sleep 0.3; kill -INT "$(pid)"
is "SIGINT doesn't" "$(gone; head -1 "$d/slept")" $'gone\nFATAL:  terminating connection due to administrator command'
is "none of these was a crash" "$(run start; grep -c 'not properly shut down' "$log"; run -m immediate stop; run start; grep -c 'not properly shut down' "$log"; at -c 'table public.kept')" $'0\n0\n0\n0\n1\n1'
is "pg_ctl restart and stop" "$(run restart; run stop; ls "$d/data/postmaster.pid" 2> /dev/null)" $'0\n0'
[[ $failed == 0 ]] && echo "settings: passed" || { echo "settings: FAILED"; exit 1; }
