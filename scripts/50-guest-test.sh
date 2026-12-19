#!/bin/bash
# Run the built binaries inside the REAL wasm guest (tombl/linux 7.1.5 in headless Thorium) via kit/tools/wasm_test.py.
# env: NODE_BIN=/path/to/node (optional), QJS_BIN=/path/to/qjs.wasm (optional). Each test is an independent guest boot.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"; source VERSIONS.env; : "${KIT:?}"
export PATH="$KIT/bin:$PATH" LD_LIBRARY_PATH="$KIT/lib" SKILL_DIR="$NW/tests"
WEB="$NW/web-checkout"
if [ ! -d "$WEB" ]; then run "$NW/scripts/retry.sh" 4 20 git clone --quiet "$WEB_REPO" "$WEB"; git -C "$WEB" checkout -q "$WEB_SHA"; rm -rf "$WEB/.git"; fi
mkdir -p logs/guest; : > logs/guest/summary.txt; bad=0
gt() { # gt <name> <wasm-test args...>
  local name=$1; shift; local lf="logs/guest/$name.log"; grp "guest test: $name"
  local rc=0; timeout 1750 wasm-test --web "$WEB" --cpus 2 --timeout 1600 "$@" > "$lf" 2>&1 || rc=$?   # lib.sh has set -e: capture rc, do not abort
  local badexit; badexit=$(grep -cE -- '^--- exit [1-9]' "$lf" || true)
  [ -s "$lf" ] || echo "(wasm-test wrote no output; rc=$rc)"; tail -60 "$lf"; local v=PASS; { [ "$rc" != 0 ] || [ "$badexit" != 0 ] || grep -q "wasm-test:.*failed" "$lf"; } && { v=FAIL; bad=$((bad+1)); }
  echo "$v  $name  (rc=$rc, nonzero-guest-exits=$badexit)" | tee -a logs/guest/summary.txt; endgrp
}
if [ -n "${NODE_BIN:-}" ] && [ -f "$NODE_BIN" ]; then
  ls -l "$NODE_BIN"
  gt node-version  --data "$NODE_BIN=/root/node" --cmd 'chmod +x /root/node; /root/node --version'
  gt node-v8       --data "$NODE_BIN=/root/node" --cmd 'chmod +x /root/node; /root/node -p "[process.version,process.arch,process.versions.v8].join(\" \")"'
  gt node-smoke    --data "$NODE_BIN=/root/node" --data "$NW/tests/smoke.js=/root/smoke.js" --cmd 'chmod +x /root/node; /root/node /root/smoke.js'
  gt node-bench    --data "$NODE_BIN=/root/node" --data "$NW/tests/bench.js=/root/bench.js" --cmd 'chmod +x /root/node; /root/node /root/bench.js'
  tar czf /tmp/npm.tgz -C node-src/deps npm
  gt npm-version   --data "$NODE_BIN=/root/node" --data /tmp/npm.tgz=/root/npm.tgz --cmd 'chmod +x /root/node; cd /root; tar xzf npm.tgz; /root/node /root/npm/bin/npm-cli.js --version'
else log "no NODE_BIN: skipping node tests"; echo "SKIP  node (no binary)" >> logs/guest/summary.txt; fi
if [ -n "${QJS_BIN:-}" ] && [ -f "$QJS_BIN" ]; then
  gt qjs-bench --data "$QJS_BIN=/root/qjs" --data "$NW/tests/bench.js=/root/bench.js" --cmd 'chmod +x /root/qjs; /root/qjs /root/bench.js'
fi
echo; echo "=== guest summary ==="; cat logs/guest/summary.txt; exit $(( bad > 0 ))
