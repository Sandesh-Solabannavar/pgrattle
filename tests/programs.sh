#!/bin/bash
# programs.sh BINARY [FOLDER|FILE...]: PostgreSQL's tests in Perl, which start servers and use its programs with them, such as
# src/test/recovery or src/bin/pg_dump/t/001_basic.pl. Run dev/fetch.sh postgres first.
cd "$(dirname "$0")/.."; bin=$1; shift; image=${IMAGE:-pgrattle-programs}; P=run/deps/postgres
docker build -q -t $image tests/programs > /dev/null || exit 1
folders=(src/test/recovery src/test/subscription src/test/authentication src/test/ssl src/bin/{initdb,pg_dump,psql,scripts,pg_basebackup,pgbench,pg_verifybackup,pg_combinebackup,pg_walsummary,pg_ctl,pg_amcheck} src/test/{icu,kerberos,ldap,postmaster}
    src/interfaces/libpq/t/{003_load_balance_host_list,005_negotiate_encryption,006_service}.pl src/test/modules/{brin,commit_ts,test_misc} contrib/{amcheck,auto_explain,basebackup_to_shell,bloom,dblink,oid2name,pg_prewarm,pg_stat_statements,pg_visibility,postgres_fdw,test_decoding,vacuumlo})
rm -rf run/out/programs; mkdir -p run/out/programs
for w in "${@:-${folders[@]}}"; do if [[ $w == *.pl ]]; then echo "$w"; else (cd $P && ls "$w"/t/*.pl); fi; done > run/out/programs/list
echo "postgres:x:$(id -u):$(id -g)::/tmp:/bin/bash" > run/out/programs/passwd
PASSWD=$PWD/run/out/programs/passwd PG_IMAGE=$image tests/box.sh "$bin" bash /pgrattle/tests/inside/programs.sh "${JOBS:-$(nproc)}"
python3 - <<'E'
import re
all = [l.strip() for l in open('run/out/programs/list')]
total = [0, 0, 0]
for t in all:
    text = open('run/out/programs/' + t.replace('/', '-') + '.txt', errors='replace').read()
    ok = len(re.findall(r'^ok \d+(?!.* # skip)', text, re.M)); bad = len(re.findall(r'^not ok \d+(?!.* # TODO)', text, re.M))
    plan = re.findall(r'^1\.\.(\d+)', text, re.M); ended = 'exit: 0' in text
    skipped = re.search(r'^1\.\.0 # SKIP(.*)', text, re.M | re.I)
    what = 'skipped:' + skipped[1] if skipped else 'ok' if ended and not bad and plan else 'stopped early' if not plan else 'FAILED'
    total[0] += ok; total[1] += ok + bad; total[2] += what == 'ok'
    print(f'{t}: {ok} of {ok + bad}, {what}')
print(f'{total[0]} of {total[1]} checks, {total[2]} of {len(all)} files whole')
E
