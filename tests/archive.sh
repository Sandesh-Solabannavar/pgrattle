#!/bin/bash
# archive.sh SERVER: archiving the log, recovering from the archive up to some point, and commits that wait for standbys.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-archive.XXXXXX") failed=0
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
trap 'kill -9 $(cat "$d"/*.pid 2>/dev/null) 2>/dev/null; rm -rf "$d"' EXIT
a=5551 b=5552 c=5553; mkdir "$d/arch" "$d/lib"
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
run() { "$binary" -D "$d/$1" -p "$1" -k "$d" -c wal_retrieve_retry_interval=200ms -c wal_receiver_status_interval=1s "${@:2}" > /dev/null 2>> "$d/$1.log" & echo $! > "$d/$1.pid"; disown; }
start() { run "$@"; until_is "$1 starts" "$1" 'select 1' 1; }
stop() { kill -9 "$(cat "$d/$1.pid")"; while kill -0 "$(cat "$d/$1.pid")" 2> /dev/null; do sleep 0.05; done; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
# until_is WHAT PORT QUERY RESULT: waits for a result.
until_is() { local got; for _ in $(seq 150); do got=$(at "$2" -c "$3"); [[ $got == "$4" ]] && return; sleep 0.1; done; is "$1" "$got" "$4"; tail -5 "$d/$2.log"; }
archived() { until_is "$1 is archived" $a "select last_archived_wal >= '$1' from pg_stat_archiver" t; }
copy() { "$bin/pg_basebackup" -h "$d" -p "$1" -U postgres -D "$d/$2" -c fast "${@:3}" 2>&1; }
archiving=(-c archive_mode=on -c "archive_command=test ! -f $d/arch/%f && cp %p $d/arch/%f")
restore=(-c "restore_command=cp $d/arch/%f \"%p\"")

is "a command that takes a shell" "$("$binary" -D "$d/x" -p $c -c 'archive_command=gzip < %p > /x/%f' 2>&1 | tail -1 | sed 's/.*FATAL/FATAL/' | cut -c1-90)" 'FATAL:  the command in "archive_command" is not supported, as this server can'\''t start prog'
start $a "${archiving[@]}"
at $a -c "create table t(n int primary key, x text); insert into t select g, repeat('a', 200) from generate_series(1, 1000) g"
is "a backup" "$(copy $a base -X none)" "NOTICE:  all required WAL segments have been archived"
file=$(at $a -c "update t set x = x where n = 1" -c "select pg_walfile_name(pg_switch_wal())"); archived "$file"
is "a segment" "$(stat -c %s "$d/arch/$file"; at $a -c "select pg_walfile_name(pg_switch_wal()) > '$file', failed_count from pg_stat_archiver")" $'16777216\nt|0'
xid=$(at $a -c "begin; insert into t values (2000); select pg_current_xact_id(); commit")
at $a -c "insert into t values (2001)" -c "select pg_create_restore_point('here')" > /dev/null; at $a -c "insert into t values (2002)"
sleep 0.1; time=$(at $a -c "select clock_timestamp()"); sleep 0.1; at $a -c "insert into t values (2003)"; place=$(at $a -c "select pg_current_wal_lsn()"); at $a -c "insert into t values (2004)"
# Enough for several segments, with a crash meanwhile.
for i in $(seq 6); do at $a -c "insert into t select g + $i * 100000, repeat('b', 300) from generate_series(1, 20000) g" -c "delete from t where n > 100000"; [[ $i == 3 ]] && { stop $a; start $a "${archiving[@]}"; }; done
at $a -c "insert into t values (2005)"; archived "$(at $a -c "select pg_walfile_name(pg_switch_wal())")"
names=$(cd "$d/arch" && ls | tr '\n' ' '); first=$((16#${names:16:8})); is "no gaps" "$names" "$(for n in $(seq $first $((first + $(ls "$d/arch" | wc -l) - 1))); do printf '0000000100000000%08X ' "$n"; done)"

# recover NAME SETTING...: a server from the backup, up to where the settings say.
recover() { rm -rf "${d:?}/$b" "$d/$b.log"; cp -r "$d/base" "$d/$b"; touch "$d/$b/recovery.signal"; start $b "${restore[@]}" "${@:2}"; until_is "$1 ends" $b "select pg_is_in_recovery()" f; [[ ${SHOW:-} ]] && cat "$d/$b.log"; is "$1" "$(at $b -c "select count(*), max(n) from t; insert into t values (3000); set enable_seqscan = off; select count(*) from t where n > 0; select timeline_id from pg_control_checkpoint()" | tr '\n' ' ')" "$want"; stop $b
  grep -o 'starting point-in-time.*\|recovery stopping.*' "$d/$b.log" | sed -E 's/[0-9]{4}-.*/TIME/; s/(XID|transaction) [0-9]+/\1 N/; s/"[0-9A-F]+\/[0-9A-F]+"/"LSN"/' >> "$d/said"; }
promote=(-c recovery_target_action=promote)
want='1006|2005 1007 2 ' recover "to the end"
want='1001|2000 1002 2 ' recover "to a transaction" -c "recovery_target_xid=$xid" "${promote[@]}"
want='1000|1000 1001 2 ' recover "to before it" -c "recovery_target_xid=$xid" -c recovery_target_inclusive=off "${promote[@]}"
want='1002|2001 1003 2 ' recover "to a name" -c recovery_target_name=here "${promote[@]}"
want='1003|2002 1004 2 ' recover "to a time" -c "recovery_target_time=$time" "${promote[@]}"
want='1004|2003 1005 2 ' recover "to a place" -c "recovery_target_lsn=$place" -c recovery_target_inclusive=off "${promote[@]}"
want='1000|1000 1001 2 ' recover "to where all is consistent" -c recovery_target=immediate "${promote[@]}"
is "what the log says" "$(cat "$d/said")" 'starting point-in-time recovery to XID N
recovery stopping after commit of transaction N, time TIME
starting point-in-time recovery to XID N
recovery stopping before commit of transaction N, time TIME
starting point-in-time recovery to "here"
recovery stopping at restore point "here", time TIME
starting point-in-time recovery to TIME
recovery stopping before commit of transaction N, time TIME
starting point-in-time recovery to WAL location (LSN) "LSN"
recovery stopping before WAL location (LSN) "LSN"
starting point-in-time recovery to earliest consistent point
recovery stopping after reaching consistency'
rm -rf "${d:?}/$b"; cp -r "$d/base" "$d/$b"; touch "$d/$b/recovery.signal"
run $b "${restore[@]}" -c recovery_target_name=nowhere; for _ in $(seq 100); do kill -0 "$(cat "$d/$b.pid")" 2> /dev/null || break; sleep 0.1; done; is "to nowhere" "$(tail -1 "$d/$b.log" | sed 's/.*FATAL/FATAL/')" "FATAL:  recovery ended before configured recovery target was reached"
rm -rf "${d:?}/$b"; cp -r "$d/base" "$d/$b"; touch "$d/$b/recovery.signal"
is "without a command" "$(timeout 5 "$binary" -D "$d/$b" -p $b 2>&1 | tail -1 | sed 's/.*FATAL/FATAL/')" 'FATAL:  must specify "restore_command" when standby mode is not enabled'
is "two targets" "$(timeout 5 "$binary" -D "$d/$b" -p $b "${restore[@]}" -c recovery_target_name=a -c recovery_target_xid=5 2>&1 | grep -c 'multiple recovery targets')" 1
# It stops for a look, and goes on as a primary, which archives its own history.
start $b "${restore[@]}" "${archiving[@]}" -c recovery_target_name=here; until_is "a pause" $b "select pg_get_wal_replay_pause_state()" paused
is "a look" "$(at $b -c "select count(*) from t" -c "insert into t values (1)" -c "select pg_wal_replay_resume()")" $'1002\nERROR:  cannot execute INSERT in a read-only transaction'
until_is "it goes on" $b "select pg_is_in_recovery()" f; at $b -c "insert into t values (4000)"; file=$(at $b -c "select pg_walfile_name(pg_switch_wal())"); until_is "its archive" $b "select last_archived_wal from pg_stat_archiver" "$file"
is "a new history" "$(cd "$d/arch" && ls | grep '^00000002' | head -2; cut -f 1 "$d/arch/00000002.history")" "$(printf '%s\n00000002.history\n1' "$file")"
stop $b
want='1003|4000 1004 3 ' recover "to the end of the new history"
want='1006|2005 1007 3 ' recover "to the end of the old one" -c recovery_target_timeline=current

# A standby that only has the archive, and commits that wait for others.
rm -rf "${d:?}/$b"; copy $a $b -X stream > /dev/null; touch "$d/$b/standby.signal"; start $b "${restore[@]}" -c recovery_target_timeline=1 -c "archive_cleanup_command=pg_archivecleanup $d/arch %r"
at $a -c "insert into t values (5000)" -c "select pg_switch_wal()" > /dev/null; until_is "a standby of the archive" $b "select max(n), pg_is_in_recovery() from t" '5000|t'
old=$(ls "$d/arch" | grep -c '^00000001'); at $b -c checkpoint; is "cleaning up" "$(($(ls "$d/arch" | grep -c '^00000001') < old))" 1; stop $b
printf "primary_conninfo = 'host=127.0.0.1 port=%s user=postgres application_name=near'\n" $a >> "$d/$b/postgresql.auto.conf"; start $b
is "an error in the names" "$(at $a -c "alter system set synchronous_standby_names = 'any (near)'" 2>&1)" $'ERROR:  invalid value for parameter "synchronous_standby_names": "any (near)"\nDETAIL:  syntax error at or near "("'
at $a -c "alter system set synchronous_standby_names = 'far, near'" -c "select pg_reload_conf()" > /dev/null
until_is "who counts" $a "select application_name, state, sync_priority, sync_state from pg_stat_replication" 'near|streaming|2|sync'
is "each commit is there" "$(for i in $(seq 100); do at $a -c "set synchronous_commit = remote_apply; insert into t values (6000 + $i)"; [[ $(at $b -c "select max(n) from t") == $((6000 + i)) ]] || echo "$i isn't"; done)" ""
is "how it is on the disk" "$(at $a -c "insert into t values (6200)" -c "select flush_lsn >= pg_current_wal_lsn() from pg_stat_replication")" t
at $a -c "alter system set synchronous_standby_names = 'ANY 1 (near, far)'" -c "select pg_reload_conf()" > /dev/null; until_is "any of them" $a "select sync_priority, sync_state from pg_stat_replication" '1|quorum'
stop $b; is "nobody is there" "$(at $a -c "set statement_timeout = 700; insert into t values (7000)" -c "set synchronous_commit = local; insert into t values (7001)" -c "select count(*) from t where n > 7000 - 1")" $'WARNING:  canceling wait for synchronous replication due to user request\nDETAIL:  The transaction has already committed locally, but might not have been replicated to the standby.\n2'
at $a -c "insert into t values (7002)" & one=$!; sleep 0.5; is "nobody sees it yet" "$(at $a -c "select count(*) from t where n = 7002")" 0; start $b; wait $one; is "it goes on" "$(at $a -c "select count(*) from t where n = 7002")" 1; stop $b
at $a -c "alter system reset synchronous_standby_names" -c "select pg_reload_conf()" > /dev/null

# An archive that isn't there for a while, and the module.
stop $a; start $a -c archive_mode=on; at $a -c "alter system set archive_library = 'basic_archive'" -c "alter system set basic_archive.archive_directory = '$d/none'" -c "select pg_reload_conf()" > /dev/null
at $a -c "insert into t values (8000)"; file=$(at $a -c "select pg_walfile_name(pg_switch_wal())"); until_is "a failure" $a "select failed_count > 0, last_failed_wal from pg_stat_archiver" "t|$file"
at $a -c checkpoint -c "alter system set basic_archive.archive_directory = '$d/lib'" -c "select pg_reload_conf()" > /dev/null; archived "$file"; is "the module" "$(ls "$d/lib")" "$file"
at $a -c "select pg_stat_reset_shared('archiver')" > /dev/null; is "counted anew" "$(at $a -c "select archived_count, last_archived_wal is null, stats_reset > now() - interval '9 s' from pg_stat_archiver")" '0|t|t'
grep -a "panicked\|LOSSY" "$d"/*.log && failed=1
[[ $failed == 0 ]] && echo "archive: passed" || { echo FAILED; exit 1; }
