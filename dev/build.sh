#!/bin/bash
# build.sh [OUT]: builds the server, by default run/pgrattle, with what fetch.sh got. The compiler runs in a container
# without a network, as we didn't build it. Prints the binary's hash, which has to be the same on each machine.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p run/out; out=${1:-run/pgrattle}
docker run --rm --network none --cap-drop ALL --security-opt no-new-privileges --user "$(id -u):$(id -g)" --tmpfs /tmp:exec,mode=1777 \
    -v "$PWD:/pgrattle:ro" -v "$PWD/run/out:/out" -v "${RATTLE:-$PWD/run/deps/rattle}:/rattle:ro" -v "${COMPILER:-$PWD/run/deps/compiler/rattle}:/compiler:ro" \
    --entrypoint /pgrattle/build.sh "${PG_IMAGE:-postgres:18.7}" /rattle /compiler /out/built
mv run/out/built "$out"; sha256sum "$out"
