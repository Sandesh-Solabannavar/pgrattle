#!/bin/bash
# server.sh OUT [PROFILE], in the container of make.sh: builds the server of /w/src with counters
set -euo pipefail
library=/rattle/rattle/library t=/w/steps; mkdir -p $t
step() { /w/counting "$1" --library-crates core,os,access,heap,global,alloc,std --crate-name "$2" --output "$t/$2.$1" "${@:3}"; }
crate() { # NAME ROOT DEPENDENCY...
    local d all=(); for d in "${@:3}"; do all+=(--interface "$t/$d.interface" --codegen-interface "$t/$d.codegen-interface"); done
    for d in bodies interface codegen-interface; do step $d "$1" "${all[@]}" "$2"; done
}
crate core $library/core/src/lib.rt
crate os $library/os/src/lib.rt core
crate access $library/access/src/lib.rt core os
crate heap $library/heap/src/lib.rt core os access
crate global $library/global/src/lib.rt core
crate alloc $library/alloc/src/lib.rt core global
crate std $library/std/src/lib.rt core os access heap global alloc
crate pgrattle /w/src/main.rt core std
step object pgrattle -O3 --whole-program --threads "$(nproc)" ${2:+--profile "$2"} $t/{pgrattle,std,alloc,global,heap,access,os,core}.bodies
step link pgrattle --unproved $t/pgrattle.object; mv $t/pgrattle.link "$1"; chmod +x "$1"
