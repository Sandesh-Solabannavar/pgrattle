#!/bin/bash
# fuzz.sh PORT: runs the statements of fuzz.sql, which were made at random. cmp.py compares what comes out with fuzz.want.
exec psql -X -h 127.0.0.1 -p "$1" -U postgres postgres -a < "$(dirname "$0")/fuzz.sql" 2>&1
