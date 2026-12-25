#!/bin/bash
# Builds the server with Rattle's compiler, without Bazel. usage: build.sh RATTLE_REPOSITORY COMPILER OUT
set -euo pipefail
L=$(realpath "$1")/rattle/library
exec "$2" build --unproved -O3 --whole-program --crate-name pgrattle --output "$3" --library-crates core,os,access,heap,global,alloc,std \
  core="$L/core/src/lib.rt" os="$L/os/src/lib.rt,core" access="$L/access/src/lib.rt,core,os" \
  heap="$L/heap/src/lib.rt,core,os,access" global="$L/global/src/lib.rt,core" alloc="$L/alloc/src/lib.rt,core,global" \
  std="$L/std/src/lib.rt,core,os,access,heap,global,alloc" pgrattle="$(dirname "$(realpath "$0")")/src/main.rt,core,std"
