#!/bin/bash
# compiler.sh, in the container of make.sh: builds a compiler that has O3 count how often each block runs, with the
# patch that Rattle has for its own profile. It has no prover, and only the steps that server.sh takes.
set -euo pipefail
cd /w/rattle/rattle; export PATH=/w/target/release:$PATH ANTT_CACHE_DIR=/w/antt-cache; mkdir -p /w/antt-cache
patch -s -p1 < tools/profile/counting.patch
# It is the server that is counted, and not the compiler.
sed -i '/^pub mod counts;$/d' compiler/base/src/lib.rt; sed -i 's/"base::counts::/"pgrattle::counts::/' compiler/backend/link/src/counting.rt
top=compiler/cli/counting; mkdir -p $top/src; cp /here/counting/*.rt compiler/cli/rattle/src/{bodies,config,notes}.rt $top/src/
{ echo 'deps = ['; for d in backend/bodies:mir_library backend/build/objects backend/build:backend backend/codegen backend/codegen/optimizing/worker:o3_worker backend/fallback \
    backend/link/versions:link_versions backend/object backend/profile base cli driver limits pool; do echo "    \"//compiler/$d\","; done; echo '    "//library/std",'; echo ']'; } > $top/BUILD.bazel
source bootstrap/steps.sh; export PATH=/w/target/release:$PATH
tables=build/compiler/backend/abi/tables/listings/src hash=build/compiler/cli/source-hash/src; mkdir -p $tables $hash
{ cat compiler/backend/abi/tables/listings/line.rt; antt nf --whole --no-cache compiler/backend/abi/tables/assembly/src/Print.antt text | tr -d '"'; } > $tables/lib.rt
printf counting | compiler/cli/source-hash/quote.sh > $hash/lib.rt
crates=()
for c in $(crates $top); do crates+=("$(name "$c")=$(realpath "$(root "$c")")$(for d in $(dependencies "$c" | awk '!s[$0]++'); do printf ,%s "$(name "$d")"; done)"); done
/compiler build --unproved --crate-name counting --output /w/counting --library-crates core,os,access,heap,global,alloc,std "${crates[@]}"
