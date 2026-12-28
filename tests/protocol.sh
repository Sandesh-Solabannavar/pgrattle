#!/bin/bash
# protocol.sh PORT: the server answers protocol.pl's messages as PostgreSQL 18.7 did, which protocol.want has.
cd "$(dirname "$0")"
perl protocol.pl 127.0.0.1 "$1" 2>&1 | diff protocol.want - && echo "protocol: same answers, $(wc -l < protocol.want) lines"
