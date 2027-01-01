#!/bin/bash
# fetch.sh [rattle] [compiler] [postgres] [pgvector] [pgtap] [pg_partman] [pgmq] [pgrust]: downloads what the build, the tests and the benchmark need, all of it
# if nothing is named, to run/deps. Each is the version that our results are from, and is checked against its hash.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p run/deps; cd run/deps
commit() { # commit FOLDER URL HASH
    [[ -d $1 ]] || git init -q "$1"
    [[ $(git -C "$1" rev-parse -q --verify HEAD) == "$3" ]] || { git -C "$1" fetch -q --depth 1 "$2" "$3"; git -C "$1" checkout -q FETCH_HEAD; }
    [[ $(git -C "$1" rev-parse HEAD) == "$3" ]] && echo "ok: $1 at $3"
}
for what in ${*:-rattle compiler postgres pgvector pgtap pg_partman pgmq pgrust}; do
    case $what in
        rattle) commit rattle https://github.com/anthropics/rattle 3237c1496bb7566637d2bacf51c67d8c984d4e56 ;;
        # PostgreSQL 18.7, for its tests.
        postgres) commit postgres https://github.com/postgres/postgres f5c41f6681c910b3f69951bf6fb97c6d74605d25 ;;
        # For its tests.
        pgvector) commit pgvector https://github.com/pgvector/pgvector e0ad4e01eb0177d3f2506463f80a28d244bf8779 ;;
        # For theirs, which show whether extensions made of SQL work.
        pgtap) commit pgtap https://github.com/theory/pgtap 8b2e4800f68b8902612a3976f76851a7967b1295 ;;
        pg_partman) commit pg_partman https://github.com/pgpartman/pg_partman e0a6c384a6c77846d2560f9251089339c9637814 ;;
        pgmq) commit pgmq https://github.com/pgmq/pgmq 77f8b012f82eee80e8baea5bd1852fa0baf197c6 ;;
        # Someone else's build of Rattle's compiler, by GitHub's machines, which GitHub keeps until 2027-03-22. It needs `gh auth login`.
        compiler)
            [[ -f compiler/rattle ]] || gh run download 51012593138 -R psiloceyeben/rattle-compiler -n rattle-compiler -D compiler
            sha256sum -c - <<< "f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0  compiler/rattle"; chmod +x compiler/rattle ;;
        pgrust)
            n=pgrust-0.4-beta-linux-x86_64
            [[ -f $n.tar.gz ]] || curl -sSfLO "https://pgrust.com/downloads/v0.4-beta/$n.tar.gz"
            sha256sum -c - <<< "9a53fdc039ca338808702641369b0ac7d6c163124f76f2bfd21860b0be9fb7bb  $n.tar.gz"; tar xzf $n.tar.gz; rm -rf pgrust; mv $n pgrust ;;
        *) echo "There is no $what."; exit 1 ;;
    esac
done
