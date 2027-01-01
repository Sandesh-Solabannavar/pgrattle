#!/bin/bash
# box.sh BINARY COMMAND...: runs a command in a container that has PostgreSQL 18.7's own clients and no network.
# It sees the server's binary as /server, this repository as /pgrattle, and PostgreSQL's source, if run/deps has it, as
# /postgres. With BOX_MEMORY=3g it has no more memory than that. It can write to /tmp, which goes away with it, and to /out, which is run/out.
here=$(cd "$(dirname "$0")/.." && pwd); binary=$(realpath "$1") || exit 1; shift
mkdir -p "$here/run/out"; more=(); [[ -n ${BOX_MEMORY:-} ]] && more=(--memory "$BOX_MEMORY" --memory-swap "$BOX_MEMORY")
[[ -d $here/run/deps/postgres ]] && more+=(-v "$here/run/deps/postgres:/postgres:ro")
for e in pgvector pgtap pg_partman pgmq; do [[ -d $here/run/deps/$e ]] && more+=(-v "$here/run/deps/$e:/$e:ro"); done
exec docker run --rm --init --network none --cap-drop ALL --security-opt no-new-privileges --user "$(id -u):$(id -g)" --tmpfs /tmp:exec,mode=1777 --shm-size 1g \
    -v "${PASSWD:-/etc/passwd}:/etc/passwd:ro" -e HOME=/tmp -e PGUSER=postgres -e T -e FIRST -e ROUNDS -e CUTS -e KEEP -e SEED -e MEMORY -e LINES_MAX -v "$here:/pgrattle:ro" -v "$binary:/server:ro" -v "$here/run/out:/out" "${more[@]}" \
    --entrypoint "$1" "${PG_IMAGE:-postgres:18.7}" "${@:2}"
