#!/bin/bash
# spaces.sh SERVER: what is in a tablespace is in its folder, and nowhere else: after moves, a kill, in a backup of each kind
# and on a standby. A tablespace that has gone leaves nothing there.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-spaces.XXXXXX") failed=0 a=5535 b=5536
bin=$(pg_config --bindir 2> /dev/null || ls -d /usr/lib/postgresql/*/bin | tail -1)
declare -A pids; trap 'kill -9 ${pids[*]} 2> /dev/null; rm -rf "$d"' EXIT
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres "${@:2}" 2>&1; }
start() { "$binary" -D "$1" -p "$2" -c shared_buffers=16MB "${@:3}" 2>> "$d/log" & pids[$2]=$!; for _ in $(seq 100); do [[ $(at "$2" -c 'select 1') == 1 ]] && return; sleep 0.1; done; tail -5 "$d/log"; }
stop() { kill "-$1" "${pids[$2]}"; wait "${pids[$2]}" 2> /dev/null; unset "pids[$2]"; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }
# holds FOLDER WORD: whether some file there has a word.
holds() { grep -rqaF "$2" "$1" && echo yes || echo no; }
own=PG_18_202506291 sums="select count(*), sum(hashtext(v)) from t" by="set enable_seqscan = off; select count(*), sum(hashtext(v)) from t where v >= ''"

mkdir "$d/one" "$d/two" "$d/three"; start "$d/data" $a
is "none there" "$(at $a -c "create tablespace one location '$d/nowhere'")" "ERROR:  directory \"$d/nowhere\" does not exist"
at $a -c "create tablespace one location '$d/one'"; at $a -c "create tablespace two location '$d/two'"
is "taken" "$(at $a -c "create tablespace three location '$d/one'")" "ERROR:  directory \"$d/one/$own\" already in use as a tablespace"
at $a -c "create table t(id int primary key, v text, s text default 'straw') tablespace one" -c "insert into t select g, 'needle' || md5(g::text) || repeat('x', 150) from generate_series(1, 100000) g" \
  -c "create index tv on t(v) tablespace two" -c "create table u tablespace pg_default as select 'thread'::text w" -c "checkpoint"
want=$(at $a -c "$sums"); is "whole" "${want%|*}" 100000
rm -rf "$d/seen"; mkdir "$d/seen"; cp "$d/data"/pages* "$d/seen"
# The lists of pages are there too, with some of the indexes' keys.
is "each in its own" "$(holds "$d/one" straw)$(holds "$d/two" needle)$(holds "$d/seen" straw)$(holds "$d/seen" thread)$(holds "$d/one" thread)" yesyesnoyesno
is "sizes" "$(at $a -c "select pg_tablespace_size('one') between 1e7 and 1e8, pg_tablespace_size('one') = (select sum((pg_stat_file(f)).size) from (select 'pg_tblspc/' || oid || '/$own/' || pg_ls_dir('pg_tblspc/' || oid || '/$own') as f from pg_tablespace where spcname = 'one') x)")" "t|t"
stop 9 $a; start "$d/data" $a
is "after a kill" "$(at $a -c "$sums" -c "$by")" "$want"$'\n'"$want"

# Backups of each kind, which go elsewhere.
at $a -c "alter system set summarize_wal = on" -c "checkpoint"; stop 2 $a; start "$d/data" $a
copy() { "$bin/pg_basebackup" -h 127.0.0.1 -p $a -U postgres -c fast "$@" 2>&1; }
is "a backup" "$(copy -D "$d/full" -T "$d/one=$d/full1" -T "$d/two=$d/full2"; "$bin/pg_verifybackup" -n "$d/full" 2>&1)" "backup successfully verified"
is "a packed backup" "$(copy -D "$d/tar" -Ft -z; "$bin/pg_verifybackup" -n "$d/tar" 2>&1; ls "$d/tar" | wc -l)" "backup successfully verified"$'\n'5
at $a -c "update t set v = 'later' || v where id % 100 = 0" -c "insert into t select g, 'needle' || g from generate_series(100001, 101000) g"
later=$(at $a -c "$sums")
is "what changed" "$(copy -D "$d/more" -i "$d/full/backup_manifest" -T "$d/one=$d/more1" -T "$d/two=$d/more2")" ""
is "combined" "$("$bin/pg_combinebackup" "$d/full" "$d/more" -o "$d/whole" -T "$d/more1=$d/whole1" -T "$d/more2=$d/whole2" 2>&1)" ""
mkdir "$d/plain" "$d/plain1" "$d/plain2"; tar -xzf "$d/tar/base.tar.gz" -C "$d/plain"; tar -xzf "$d/tar/pg_wal.tar.gz" -C "$d/plain/pg_wal"; chmod 700 "$d/plain"
sed -i "s|$d/one|$d/plain1|; s|$d/two|$d/plain2|" "$d/plain/tablespace_map"
while read -r id to; do tar -xzf "$d/tar/$id.tar.gz" -C "$to"; done < "$d/plain/tablespace_map"
stop 9 $a # Nobody may look into its folders.
mv "$d/one" "$d/one.away"; mv "$d/two" "$d/two.away"
for kind in full whole plain; do
  start "$d/$kind" $b; [[ $kind == whole ]] && now=$later || now=$want
  is "from the $kind one" "$(at $b -c "$sums" -c "$by"; at $b -c "insert into t values (0, 'new')" -c "checkpoint" -c "select count(*) from t where id < 9")" "$now"$'\n'"$now"$'\n'9
  is "where the $kind one is" "$(at $b -c "select string_agg(pg_tablespace_location(oid), ' ' order by spcname) from pg_tablespace where oid > 16000"; holds "$d/${kind}1" needle)" "$d/${kind}1 $d/${kind}2"$'\n'yes
  stop 9 $b
done
"$binary" -D "$d/data" -p $a 2> "$d/log2"; is "not without its files" "$(grep -c "the file of a tablespace is missing" "$d/log2")" 1
mv "$d/one.away" "$d/one"; mv "$d/two.away" "$d/two"

# A copy that someone makes by hand, once with the file that says where they are now.
start "$d/data" $a
mkdir "$d/hand1" "$d/hand2"
cat > "$d/copy.sh" << E
cp -a "$d/data" "$d/hand"; cp -a "$d/one/." "$d/hand1"; cp -a "$d/two/." "$d/hand2"
psql -X -q -h 127.0.0.1 -p $a -U postgres postgres -c "drop index tv" -c "checkpoint"
E
psql -X -qAt -h 127.0.0.1 -p $a -U postgres postgres > /dev/null << E
select pg_backup_start('hand', true);
\\! bash $d/copy.sh
select labelfile, spcmapfile from pg_backup_stop(false) \\gset
\\o $d/hand/backup_label
select :'labelfile';
\\o $d/hand/tablespace_map
select :'spcmapfile';
E
sed -i "/^$/d; s|$d/one|$d/hand1|; s|$d/two|$d/hand2|" "$d/hand/tablespace_map"
rm -r "$d/hand/pg_wal"; cp -a "$d/data/pg_wal" "$d/hand"
start "$d/hand" $b; is "a copy by hand" "$(at $b -c "$sums" -c "select string_agg(pg_tablespace_location(oid), ' ' order by spcname) from pg_tablespace where oid > 16000")" "$later"$'\n'"$d/hand1 $d/hand2"; stop 9 $b
at $a -c "create index tv on t(v) tablespace two"; stop 9 $a

# A standby that has the tablespaces elsewhere gets new ones, and takes over.
start "$d/data" $a -c allow_in_place_tablespaces=on
rm -rf "$d"/full*; copy -D "$d/full" -R -C -S s1 -T "$d/one=$d/full1" -T "$d/two=$d/full2"
start "$d/full" $b -c allow_in_place_tablespaces=on
at $a -c "set allow_in_place_tablespaces = on" -c "create tablespace here location ''"
at $a -c "create table w tablespace here as select g, md5(g::text) m from generate_series(1, 50000) g" -c "create index on w(m) tablespace here" -c "alter table t set tablespace two"
for _ in $(seq 100); do [[ $(at $b -c "select count(*) from w") == 50000 ]] && break; sleep 0.1; done
for _ in 1 2 3 4; do at $b -c "checkpoint"; done
is "on the standby" "$(at $b -c "$sums" -c "$by" -c "select pg_tablespace_size('here') > 1000000")$(ls "$d/full/pg_tblspc"/*/$own/pages-3 | wc -l)$(holds "$d/full1" needle)" "$later"$'\n'"$later"$'\n'"t1no"
stop 9 $b; start "$d/full" $b; is "again" "$(at $b -c "$sums" -c "$by")" "$later"$'\n'"$later"
at $b -c "select pg_promote()" > /dev/null; is "promoted" "$(at $b -c "drop table w" -c "drop tablespace here" -c "select count(*) from t"; ls "$d/full/pg_tblspc" | wc -l)" $'101000\n2'
stop 9 $b

# Moves, and what is left once a tablespace has gone.
is "not empty" "$(at $a -c "drop tablespace two")" 'ERROR:  tablespace "two" is not empty'
at $a -c "alter table t set tablespace pg_default" -c "alter index tv set tablespace one"
is "moved" "$(at $a -c "drop tablespace two" -c "$sums" -c "$by")$(ls "$d/two")" "$later"$'\n'"$later"
at $a -c "create database d tablespace one"; psql -X -qAt -h 127.0.0.1 -p $a -U postgres d -c "create table x as select 'haystack' || g from generate_series(1, 9) g" -c "checkpoint"
is "a database's" "$(holds "$d/one" haystack)" yes
at $a -c "drop index tv" -c "drop database d" -c "drop tablespace one"
is "nothing left" "$(ls -A "$d/one"; ls -A "$d/two"; ls -A "$d/data/pg_tblspc" | wc -l; at $a -c "select count(*) from pg_tablespace where oid > 16000")" $'1\n1'
at $a -c "create tablespace three location '$d/three'"
is "temporary files" "$(at $a -c "set temp_tablespaces = three; set work_mem = 64; create temp table tt as select g from generate_series(1, 200000) g; select count(*) from (select * from tt order by g desc offset 1) x; checkpoint; select s.spcname, pg_tablespace_size('three') > 1000000 from pg_class c join pg_tablespace s on s.oid = reltablespace where relname = 'tt'")" $'199999\nthree|t'
is "nobody asks for those that aren't there" "$(at $a -c "set temp_tablespaces = nothere")" 'ERROR:  tablespace "nothere" does not exist'
exit $failed
