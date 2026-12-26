#!/bin/bash
# changes.sh PORT FILE: runs the statements of a file.
psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres < "$2" 2>&1
