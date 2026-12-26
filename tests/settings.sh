#!/bin/bash
# settings.sh SERVER: postgresql.conf, ALTER SYSTEM, arguments, pg_reload_conf(), Unix sockets, and ANALYZE without being asked.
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
stop; start; is "a broken file stops a start" "$(tail -n 1 "$d/log" | sed 's/file ".*" line [0-9]*/file/')" 'FATAL: syntax error in file, near end of line'
sed -i '$d' "$d/data/postgresql.conf"; start -c work_mem=9MB --enable-sort=off -h ''
is "after a restart" "$(at -c "show max_connections; show work_mem; show enable_sort; show listen_addresses; select source from pg_settings where name = 'work_mem'"; psql -h 127.0.0.1 -p $port -U postgres -c 'select 1' 2>&1 | grep -c refused)" $'12\n9MB\noff\n\ncommand line\n1'
at -c "alter system set autovacuum_naptime = '1s'" -c "select pg_reload_conf()" -c "create table public.worn (a int); create table public.left_alone (a int) with (autovacuum_enabled = off)" \
  -c "insert into public.worn select generate_series(1, 1000); insert into public.left_alone select a from public.worn; delete from public.worn where a > 500" > /dev/null
for _ in $(seq 250); do [[ $(at -c "select count(*) from pg_stats where tablename = 'worn'") == 1 ]] && break; sleep 0.1; done
is "ANALYZE by itself" "$(at -c "select relname, autovacuum_count > 0, autoanalyze_count > 0, analyze_count, n_mod_since_analyze from pg_stat_user_tables order by 1")" $'left_alone|f|f|0|1000\nworn|t|t|0|0'
for _ in $(seq 9); do at -c 'select pg_sleep(1)' > /dev/null & done; sleep 0.5
is "too many" "$(psql -X -qAt -h "$d" -p $port -U joe postgres -c 'select 1' 2>&1 | sed 's/.*FATAL/FATAL/')" 'FATAL:  sorry, too many clients already'
is "room for one that helps" "$(at -c 'select 1')" 1
sed -i 's/^local .*/local all joe reject/' "$d/data/pg_hba.conf"; is "pg_hba.conf" "$(psql -X -h "$d" -p $port -U joe postgres 2>&1 | sed 's/.*FATAL/FATAL/')" 'FATAL:  pg_hba.conf rejects connection for host "[local]", user "joe", database "postgres", no encryption'
echo 'local all all trust' > "$d/data/pg_hba.conf"; stop; start -c shared_preload_libraries=nothing; is "an unknown library stops a start" "$(tail -n 1 "$d/log")" 'FATAL: could not access file "nothing": No such file or directory'
start -c shared_preload_libraries=auth_delay,passwordcheck -c auth_delay.milliseconds=300 -c session_preload_libraries=auto_explain -c auto_explain.log_min_duration=0; : > "$d/log"
is "a weak password" "$(at -c "create role eve login password 'eve'" | head -1)$(at -c "create role eve login password 'good 1 for all'")" 'ERROR:  password is too short'
at -c "prepare p (int) as select count(*) from public.worn where a < \$1; execute p(7)" -c "set auto_explain.log_min_duration = '1min'; select 5" > /dev/null
is "auto_explain" "$(grep -v '^LOG: duration' "$d/log" | sed 's/ *(cost.*//')" $'\tQuery Text: prepare p (int) as select count(*) from public.worn where a < $1; execute p(7)\n\tQuery Parameters: $1 = \'7\'\n\tAggregate\n\t  ->  Seq Scan on worn\n\t        Filter: (a < $1)'
echo 'host all eve all scram-sha-256' > "$d/data/pg_hba.conf"; before=$(date +%s%N); PGPASSWORD=no psql -X -h 127.0.0.1 -p $port -U eve postgres 2> /dev/null
is "auth_delay" $(( $(date +%s%N) - before > 300000000 )) 1
[[ $failed == 0 ]] && echo "settings: passed" || { echo "settings: FAILED"; exit 1; }
