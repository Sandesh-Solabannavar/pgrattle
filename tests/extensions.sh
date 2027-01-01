#!/bin/bash
# extensions.sh SERVER: an extension that comes as files, from its installation by a user to a dump that is restored elsewhere.
set -uo pipefail
binary=$(realpath "$1") d=$(mktemp -d "${TMPDIR:-/tmp}/pgrattle-extensions.XXXXXX") failed=0 a=5535 b=5536
declare -A pids; trap 'kill -9 ${pids[*]} 2> /dev/null; rm -rf "$d"' EXIT
at() { psql -X -qAt -h 127.0.0.1 -p "$1" -U "${as:-postgres}" postgres "${@:2}" 2>&1; }
start() { "$binary" -D "$d/$1" -p "$1" -c "extension_control_path=\$system:$d/files" 2>> "$d/log" & pids[$1]=$!; for _ in $(seq 100); do [[ $(at "$1" -c 'select 1') == 1 ]] && return; sleep 0.1; done; tail -5 "$d/log"; }
is() { [[ $2 == "$3" ]] && echo "ok: $1" || { echo "FAILED: $1"; diff <(echo "$3") <(echo "$2") | head -20; failed=1; }; }

mkdir -p "$d/files/extension"; cd "$d/files/extension" || exit 1
printf "comment = 'counts things'\ndefault_version = '1.1'\nrelocatable = false\nschema = tally\ntrusted = true\nrequires = 'hstore'\n" > tally.control
cat > tally--1.0.sql <<'S'
\echo Use "CREATE EXTENSION tally" to load this file. \quit
create table settings (name text primary key, value text);
insert into settings values ('step', '1');
select pg_catalog.pg_extension_config_dump('settings', $$where name <> 'step'$$);
create table counts (name text, n int);
create function bump(what text) returns int language plpgsql as $$
begin
  insert into @extschema@.counts select what, value::int from @extschema@.settings where name = 'step';
  return (select sum(n) from @extschema@.counts where name = what);
end $$;
grant select, insert, update on settings, counts to @extowner@;
create function step_of(h @extschema:hstore@.hstore) returns text language sql immutable begin atomic select h operator(@extschema:hstore@.->) 'step'; end;
S
echo "alter table counts add column at int default 7; create view totals as select name, sum(n) as n from counts group by name; grant select on totals to @extowner@; select pg_catalog.pg_extension_config_dump('counts', '');" > tally--1.0--1.1.sql
echo "create table half(i int); select 1/0;" > broken--1.sql; echo "default_version = 1" > broken.control
echo "default_version = 1" > plain.control; echo "create function one() returns int language sql return 1;" > plain--1.sql

start $a; at $a -c "create role ann login; grant create on database postgres to ann"
is "what there is" "$(at $a -c "select name, default_version, installed_version, comment from pg_available_extensions where name in ('tally', 'plain')" -c "select version, trusted, requires from pg_available_extension_versions where name = 'tally' order by 1" -c "select * from pg_extension_update_paths('tally')")" \
  $'plain|1||\ntally|1.1||counts things\n1.0|t|{hstore}\n1.1|t|{hstore}\n1.0|1.1|1.0--1.1\n1.1|1.0|'
is "not for everyone" "$(as=ann at $a -c "create extension plain")" $'ERROR:  permission denied to create extension "plain"\nHINT:  Must be superuser to create this extension.'
is "nothing of one that fails" "$(at $a -c "create extension broken" -c "select to_regclass('half'), count(*) from pg_extension where extname = 'broken'" | grep -v '^CONTEXT\|^extension\|^LINE\|\^')" $'ERROR:  division by zero\n|0'
is "needs another" "$(as=ann at $a -c "create extension tally version '1.0'")" $'ERROR:  required extension "hstore" is not installed\nHINT:  Use CREATE EXTENSION ... CASCADE to install required extensions too.'
is "a user's" "$(as=ann at $a -c "create extension tally version '1.0' cascade" -c "select tally.bump('a')" -c "select tally.step_of('step=>4')" -c "select extname, extversion, extowner::regrole from pg_extension where extname <> 'plpgsql' order by 1")" $'NOTICE:  installing required extension "hstore"\n1\n4\nhstore|1.8|ann\ntally|1.0|ann'
is "its parts stay" "$(at $a -c "drop table tally.counts")" $'ERROR:  cannot drop table tally.counts because extension tally requires it\nHINT:  You can drop extension tally instead.'
is "updated" "$(as=ann at $a -c "alter extension tally update" -c "insert into tally.settings values ('color', 'red')" -c "update tally.settings set value = 5 where name = 'step'" -c "select tally.bump('a')" -c "select * from tally.totals" -c "select extversion from pg_extension where extname = 'tally'")" $'6\na|6\n1.1'
kill -9 "${pids[$a]}"; wait "${pids[$a]}" 2> /dev/null; start $a
is "after a kill" "$(at $a -c "select tally.bump('b')" -c "select count(*) from pg_depend where refclassid = 'pg_extension'::regclass and refobjid = (select oid from pg_extension where extname = 'tally') and deptype = 'e'" -c "select count(*) from pg_init_privs where privtype = 'e'")" $'5\n11\n3'
pg_dump -h 127.0.0.1 -p $a -U postgres postgres > "$d/dump"
is "a dump has only what it says" "$(grep -c 'CREATE FUNCTION\|CREATE TABLE\|CREATE VIEW\|^GRANT.*tally' "$d/dump"; grep '^CREATE EXTENSION\|^COPY' "$d/dump")" $'0\nCREATE EXTENSION IF NOT EXISTS hstore WITH SCHEMA public;\nCREATE EXTENSION IF NOT EXISTS tally WITH SCHEMA tally;\nCOPY tally.counts (name, n, at) FROM stdin;\nCOPY tally.settings (name, value) FROM stdin;'
start $b; at $b -c "create role ann" > /dev/null; at $b -v ON_ERROR_STOP=1 -f "$d/dump" > /dev/null
is "restored" "$(at $b -c "table tally.counts" -c "table tally.settings" -c "select extversion from pg_extension where extname = 'tally'")" $'a|1|7\na|5|7\nb|5|7\nstep|1\ncolor|red\n1.1'
is "gone" "$(at $a -c "drop extension hstore" | head -2; at $a -c "drop extension tally" -c "select count(*) from pg_class where relnamespace = to_regnamespace('tally')")" $'ERROR:  cannot drop extension hstore because other objects depend on it\nDETAIL:  extension tally depends on extension hstore\n0'
[[ $failed == 0 ]] && echo "extensions: passed" || { echo "extensions: FAILED"; exit 1; }
