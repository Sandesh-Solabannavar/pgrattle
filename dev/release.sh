#!/bin/bash
# release.sh: packs run/pgrattle with the licences of all that is in it. Builds of the same source give the same file.
set -euo pipefail
cd "$(dirname "$0")/.."; n=pgrattle-0.10.4-linux-x86_64; d=run/$n; rm -rf $d; mkdir -p $d/rattle
cp run/pgrattle LICENSE NOTICE README.md $d/; cp run/deps/rattle/LICENSE $d/rattle/; cp run/deps/rattle/NOTICE $d/rattle/; cp run/deps/rattle/rattle/NOTICE $d/rattle/NOTICE-rattle
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=2026-12-26 -C run -c $n | gzip -9n > $d.tar.gz; (cd run; sha256sum pgrattle $n.tar.gz)
