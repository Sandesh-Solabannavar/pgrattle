#!/bin/bash
# Writes src/catalog/*.tsv, PostgreSQL's own system catalogs, from a fresh PostgreSQL 18 in a container.
set -euo pipefail
cd "$(dirname "$0")/../src/catalog"
docker rm -f catalog-source > /dev/null 2>&1 || true
docker run -d --name catalog-source --network none -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_INITDB_ARGS="--no-locale -E UTF8" "${PG_IMAGE:-postgres:18.7}" > /dev/null
trap 'docker rm -f catalog-source > /dev/null' EXIT
sql() { docker exec -i catalog-source psql -X -qAt -U postgres -h 127.0.0.1 postgres -c "$1"; }
until sql 'select 1' > /dev/null 2>&1; do sleep 0.5; done
copy() { sql "copy ($2) to stdout" > "$1.tsv"; }
# The other files here are from: PostgreSQL's errcodes.txt and time zone names (errcodes, zones), its pg_init_privs, and dev/*.py.
# Each system relation: its oid, schema, name, kind, and a view's query.
copy relations "select c.oid, n.nspname, c.relname, c.relkind, case when c.relkind = 'v' then pg_get_viewdef(c.oid) end
  from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind in ('r','v','t') and n.nspname in ('pg_catalog','information_schema','pg_toast') order by c.oid"
# The rows of the tables that have some from the start.
for t in pg_type pg_proc pg_operator pg_aggregate pg_am pg_amop pg_amproc pg_opclass pg_opfamily pg_language pg_range \
  pg_ts_config pg_ts_config_map pg_ts_dict pg_ts_parser pg_ts_template pg_conversion pg_tablespace pg_cast; do
  # A function's name can stand for several, so a column of them gives their oids.
  columns=$(sql "select string_agg(quote_ident(attname) || case when atttypid = 'regproc'::regtype then '::oid' else '' end, ', ' order by attnum)
    from pg_attribute where attrelid = 'pg_catalog.$t'::regclass and attnum > 0")
  copy "$t" "select $columns from pg_catalog.$t order by 1"
done
copy pg_attribute "select a.* from pg_attribute a join pg_class c on c.oid = a.attrelid where a.attnum > 0 order by attrelid, attnum"
copy pg_class "select c.* from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname in ('pg_catalog','information_schema','pg_toast') order by c.oid"
copy pg_index "select * from pg_index order by 1"
copy pg_constraint "select oid, conname, connamespace, contype, condeferrable, condeferred, conenforced, convalidated, conrelid, contypid, conindid, conparentid,
  confrelid, confupdtype, confdeltype, confmatchtype, conislocal, coninhcount, connoinherit, conperiod, conkey, confkey, conpfeqop, conppeqop, conffeqop,
  confdelsetcols, conexclop, pg_get_expr(conbin, 0) from pg_constraint order by oid"
# The rules of the system's views get other numbers here.
copy pg_depend "select * from pg_depend where classid <> 'pg_rewrite'::regclass order by 1, 2, 3, 4, 5, 6"
copy pg_collation "select * from pg_collation order by oid"
# The image has few of the C library's locales, but knows the names of all. We sort by the same rules under both kinds of names.
docker exec catalog-source grep ' UTF-8$' /usr/share/i18n/SUPPORTED | awk 'BEGIN { OFS = "\t"; oid = 15000 } { sub(/\.UTF-8/, "", $1); split($1, p, "@"); full = p[1] ".utf8" (p[2] ? "@" p[2] : "")
  if ($1 != "en_US" && $1 != "C") { print oid++, full, 11, 10, "c", "t", 6, full, full, "\\N", "\\N", "2.41"; print oid++, $1, 11, 10, "c", "t", 6, full, full, "\\N", "\\N", "2.41" } }' >> pg_collation.tsv
copy pg_description "select * from pg_description order by 2, 1, 3"
copy settings "select name, setting, unit, category, short_desc, context, vartype, boot_val, enumvals, min_val, max_val, array_to_string(pg_settings_get_flags(name), ',') from pg_settings order by name"
copy waits "select type, name, description from pg_wait_events order by type collate \"C\", name collate \"C\""
copy keywords "select * from pg_get_keywords() order by 1"
copy defaults "select oid, pg_get_expr(proargdefaults, 0) from pg_proc where pronargdefaults > 0 order by 1"
copy bodies "select oid, pg_get_function_sqlbody(oid) from pg_proc where prosqlbody is not null order by 1"
