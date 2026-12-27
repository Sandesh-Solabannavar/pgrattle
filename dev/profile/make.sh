#!/bin/bash
# make.sh: writes profile.txt anew. That says which code runs often, and Rattle's compiler puts it together by that. An
# old one still fits what hasn't changed, and only costs speed. All is done in containers, and only the first, which
# gets Rattle's prover from its sources, has a network. It takes about 25 minutes, and 10 more the first time.
set -euo pipefail
cd "$(dirname "$0")/../.."; here=$PWD/dev/profile w=$PWD/run/profile; mkdir -p "$w/home"
rattle=$(realpath "${RATTLE:-run/deps/rattle}") compiler=$(realpath "${COMPILER:-run/deps/compiler/rattle}") image=rust:1-bookworm
box() { docker run --rm --memory "${MEMORY:-12g}" --cap-drop ALL --security-opt no-new-privileges --user "$(id -u):$(id -g)" --tmpfs /tmp:exec,mode=1777 -v "$w:/w" -v "$rattle:/rattle:ro" -v "$compiler:/compiler:ro" -v "$here:/here:ro" -w /w "$@"; }
if [[ ! -x $w/counting ]]; then
    rm -rf "${w:?}/rattle"; cp -r "$rattle" "$w/rattle"
    [[ -x $w/target/release/antt ]] || box -e HOME=/w/home -e CARGO_HOME=/w/home/cargo -e RUSTUP_HOME=/w/home/rustup -e CARGO_TARGET_DIR=/w/target -w /w/rattle/antt $image \
        cargo build --release --package antt --locked --config profile.release.lto=false --config profile.release.codegen-units=16
    box --network none -e HOME=/w/home $image bash /here/compiler.sh
fi
rm -rf "${w:?}/src"; cp -r src "$w/src"; cp "$here/counts.rt" "$w/src/"
sed -i '0,/^mod copy;/s//mod copy;\nmod counts;/; s/^    journal::collect(&folder);$/&\n    counts::begin(\&folder);/' "$w/src/main.rt"
[[ $(grep -c 'counts::begin\|^mod counts' "$w/src/main.rt") == 2 ]]
train() { docker run --rm --network none --memory "${MEMORY:-12g}" -v "$w:/w" -v "$PWD:/pgrattle:ro" -v "$(realpath run/deps/postgres):/postgres:ro" --tmpfs /tmp:exec,mode=1777 --tmpfs /dev/shm:exec,size=5g --entrypoint bash "${PG_IMAGE:-postgres:18.7}" /pgrattle/dev/profile/train.sh "/w/$1" "/w/$2"; }
folders() { echo "$w/$1/small" "$w/$1/large" "$w/$1/tests=0.02"; }
# Which calls are worth to be inlined comes first, as that changes the functions whose blocks are counted then.
box --network none $image bash /here/server.sh /w/server1; train server1 first
python3 "$here/lines.py" calls $(folders first) > "$w/calls.txt"
box --network none $image bash /here/server.sh /w/server2 /w/calls.txt; train server2 second
python3 "$here/lines.py" functions $(folders second) | cat "$w/calls.txt" - > "$here/profile.txt"; ls -l "$here/profile.txt"
