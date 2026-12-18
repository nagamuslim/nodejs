#!/bin/bash
# Fetch + patch the pinned Node tree into ./node-src. Idempotent: a stamp of (NODE_SHA + patches) says whether it is already good.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"; source VERSIONS.env
stamp=$( (echo "$NODE_SHA"; cat patches/node/*.patch) | sha256sum | cut -c1-16 )
if [ -f node-src/.nw-stamp ] && [ "$(cat node-src/.nw-stamp)" = "$stamp" ]; then log "node-src already patched ($stamp)"; exit 0; fi
rm -rf node-src node-src.tmp
grp "clone node $NODE_TAG"
run "$NW/scripts/retry.sh" 4 20 git clone --quiet --depth 1 --branch "$NODE_TAG" https://github.com/nodejs/node node-src.tmp
got=$(git -C node-src.tmp rev-parse HEAD); log "HEAD=$got want=$NODE_SHA"; test "$got" = "$NODE_SHA"
rm -rf node-src.tmp/.git; mv node-src.tmp node-src
endgrp
grp "apply patches"
for p in patches/node/*.patch; do run patch -d node-src -p1 --no-backup-if-mismatch < "$p"; done
echo "$stamp" > node-src/.nw-stamp
endgrp
