#!/bin/bash
# wide-one.sh PORT: wide.sh runs this in the container.
exec psql -X -qAt -h 127.0.0.1 -p "$1" -U postgres postgres < "$(dirname "$0")/wide.sql" 2>&1
