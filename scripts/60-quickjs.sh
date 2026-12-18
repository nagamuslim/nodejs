#!/bin/bash
# PLAN C (independent of V8): QuickJS-ng built straight to wasm32. No simulator, no Node API; proves the toolchain + gives a speed baseline.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"; source VERSIONS.env; : "${KIT:?}"
export PATH="$KIT/bin:$PATH" LD_LIBRARY_PATH="$KIT/lib" WASM_MAX_MEMORY=${WASM_MAX_MEMORY:-536870912}
rm -rf quickjs-src out-qjs; mkdir -p out-qjs
run "$NW/scripts/retry.sh" 4 20 git clone --quiet "$QUICKJS_REPO" quickjs-src
run git -C quickjs-src checkout -q "$QUICKJS_SHA"
cd quickjs-src
SRCS="quickjs.c libregexp.c libunicode.c dtoa.c quickjs-libc.c $NW/tests/qjs-mini.c"
run wasmcc -O2 -D_GNU_SOURCE -DQJS_BUILD_LIBC -include "$NW/tests/fork_stub.h" -I. $SRCS -o "$NW/out-qjs/qjs.wasm"
ls -l "$NW/out-qjs/qjs.wasm"; head -c4 "$NW/out-qjs/qjs.wasm" | xxd | head -1
run gcc -O2 -D_GNU_SOURCE -DQJS_BUILD_LIBC -I. $SRCS -o "$NW/out-qjs/qjs-host" -lm -lpthread -ldl
log "host reference run (native x64 quickjs-ng):"; "$NW/out-qjs/qjs-host" "$NW/tests/bench.js"
