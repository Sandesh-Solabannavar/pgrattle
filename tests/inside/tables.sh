#!/bin/bash
# tables.sh PORT FILE: runs the statements of a file, and shows names of columns.
psql -X -qA -h 127.0.0.1 -p "$1" -U postgres postgres < "$2" 2>&1
