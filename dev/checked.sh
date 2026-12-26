#!/bin/bash
# checked.sh: builds the server with rustc so that it reports each sum that is too large and each cast that loses something
# (see checked.py), runs all tests on that, and shows what it reported. Needs Rust with clippy, and dev/fetch.sh postgres.
cd "$(dirname "$0")/.."; b=run/pgrattle-checked; rm -f $b
dev/rustcheck.sh check > /dev/null 2>&1; python3 dev/checked.py; [[ -f $b ]] || exit 1
T=60 tests/regress.sh $b | tail -n 1; tests/contrib.sh $b | tail -n 1; tests/run.sh $b expected compat limits login again spill fuzz settings replication backup standby archive tls foreign | grep '=='
echo "Reported in the logs, by place:"; grep -ahE 'LOSSY|panicked|overflow' run/out/regress/log.* run/out/contrib/*/log | cut -c1-160 | sort | uniq -c | sort -rn
echo "(end)"
