#!/bin/bash
# dumps.sh BINARY: whether PostgreSQL's pg_dump and pg_restore can move all that PostgreSQL's own regression tests leave behind.
# The first dump is restored without an error, and what that gives is dumped as the same text again, however often.
# Run dev/fetch.sh postgres first.
cd "$(dirname "$0")/.."; [[ -d run/deps/postgres ]] || { echo "Run dev/fetch.sh postgres first."; exit 1; }
tests/box.sh "$1" bash /pgrattle/tests/inside/dumps.sh
