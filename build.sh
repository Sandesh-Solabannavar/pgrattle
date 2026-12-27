#!/bin/bash
# Builds the server with Rattle's compiler, without Bazel. usage: build.sh RATTLE_REPOSITORY COMPILER OUT
# The profile says which code runs often, by dev/profile/make.sh. It changes how fast the server is, and not what it does.
set -euo pipefail
L=$(realpath "$1")/rattle/library here=$(dirname "$(realpath "$0")")
exec "$2" build --unproved -O3 --whole-program --profile "$here/dev/profile/profile.txt" --crate-name pgrattle --output "$3" --library-crates core,os,access,heap,global,alloc,std \
  core="$L/core/src/lib.rt" os="$L/os/src/lib.rt,core" access="$L/access/src/lib.rt,core,os" \
  heap="$L/heap/src/lib.rt,core,os,access" global="$L/global/src/lib.rt,core" alloc="$L/alloc/src/lib.rt,core,global" \
  std="$L/std/src/lib.rt,core,os,access,heap,global,alloc" pgrattle="$here/src/main.rt,core,std"
