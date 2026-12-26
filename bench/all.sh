#!/bin/bash
# all.sh BINARY [FOLDER]: the whole benchmark, as in results/, in about 50 minutes. First transfers on the disk, with the
# servers in each of the six orders, as a disk's speed varies. Then everything in memory, also in several orders, so that
# whatever else the machine does meanwhile doesn't only slow down one of them. Run dev/fetch.sh pgrust first.
set -euo pipefail
binary=$(realpath "$1") out=$(realpath -m "${2:-run/results}"); cd "$(dirname "$0")/.."; pgrust=run/deps/pgrust; n=0; mkdir -p "$out"; : > "$out/memory.tsv"
for order in "postgres pgrust pgrattle" "pgrattle postgres pgrust" "pgrust pgrattle postgres" "postgres pgrattle pgrust" "pgrattle pgrust postgres" "pgrust postgres pgrattle"; do
    n=$((n + 1)); SCALE=5 SECONDS_EACH=15 ROUNDS=1 ONLY=tpcb bench/bench.sh "$out/disk-$n.tsv" $pgrust "$binary" $order
done
for order in "postgres pgrust pgrattle" "pgrattle postgres pgrust" "pgrust pgrattle postgres" "postgres pgrattle pgrust" "pgrattle pgrust postgres"; do
    SCALE=20 SECONDS_EACH=15 ROUNDS=1 DATA=/dev/shm bench/bench.sh "$out/one.tsv" $pgrust "$binary" $order; cat "$out/one.tsv" >> "$out/memory.tsv"
done; rm "$out/one.tsv"
python3 bench/summary.py "$out/memory.tsv"; python3 bench/summary.py "$out"/disk-*.tsv; python3 bench/chart.py "$out/memory.tsv" "$out/chart.html"
