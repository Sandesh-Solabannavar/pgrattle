#!/bin/bash
# Checks src/*.rt with rustc through dev/shim.rs, which is quick. The real build is Rattle's.
# Usage: dev/rustcheck.sh [CARGO ARGUMENTS], such as `test` or `build --release`.
set -eu
cd "$(dirname "$0")/.."
out=run/rustcheck
mkdir -p "$out/src"
rm -f "$out"/src/*.new
for f in src/*.rt; do
    sed -E -e '/^ *#!?\[(targets\(.*|unconfined)\]/d' \
        -e 's/, Drop\)\]/)]/; s/#\[derive\(Drop\)\]//' \
        -e 's/ \+ (Drop|Unconditional)//g; s/([<, ][A-Z]): Drop([,>])/\1\2/g' \
        -e 's/use std::sync::(\{|Mutex|Arc|RwLock)/use crate::shim::\1/' \
        -e 's/use std::num::(MaybeNan|casts::FloatCast)/use crate::shim::\1/; s/shim::casts::/shim::/' \
        -e 's/std::signal::/crate::shim::/g' \
        -e 's/std::os::linux::(flock|umask|poll|fadvise64|ioctl_fionread|[gs]etsockopt_[a-z_]+)/crate::shim::\1/' \
        -e 's/leaves\.range\(/leaves.range::<(Key, Tid), _>(/' \
        -e 's/worker\.join\(\)/crate::shim::Join::joined(worker)/' \
        "$f" > "$out/src/$(basename "$f" .rt).rs.new"
    cmp -s "$out/src/$(basename "$f" .rt).rs.new" "$out/src/$(basename "$f" .rt).rs" 2>/dev/null ||
        cp "$out/src/$(basename "$f" .rt).rs.new" "$out/src/$(basename "$f" .rt).rs"
    rm "$out/src/$(basename "$f" .rt).rs.new"
done
mkdir -p "$out/src/catalog" "$out/src/ext"
cp -r src/catalog/* "$out/src/catalog/"
cp -r src/ext/* "$out/src/ext/"
cp dev/shim.rs "$out/src/shim.rs"
sed -i -e "1i #![deny(unreachable_patterns)]" -e 's/^mod sql;/mod shim;\nmod sql;/' "$out/src/main.rs"
cp dev/Cargo.toml "$out/"
export RUST_MIN_STACK=67108864
cd "$out" && nice cargo "${@:-check}"
