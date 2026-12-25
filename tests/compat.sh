#!/bin/bash
# compat.sh PORT: psql prints for compat.sql what it did with PostgreSQL 18.7, which compat.want has.
# Two differences are expected and removed: errors here have no position, and there are no notices.
cd "$(dirname "$0")"
psql -X -h 127.0.0.1 -p "$1" -U postgres postgres -a < compat.sql 2>&1 | sed -E 's/ at character [0-9]+$//; /NOTICE:/d' | diff compat.want - &&
    echo "compat: same output, $(wc -l < compat.want) lines"
