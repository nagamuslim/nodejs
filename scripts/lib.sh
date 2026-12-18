# shellcheck shell=bash
# Shared helpers: verbose, timed, grouped logging. `set -x` style tracing is done by run().
set -Eeuo pipefail
export LC_ALL=C
grp()    { echo "::group::$*"; }
endgrp() { echo "::endgroup::"; }
log()    { echo "[$(date -u +%H:%M:%S)] $*"; }
run()    { local s rc; s=$(date +%s); echo "+ $*"; set +e; "$@"; rc=$?; set -e; echo "[$(( $(date +%s)-s ))s] rc=$rc  $*"; return $rc; }
nproc_all() { nproc 2>/dev/null || echo 2; }
env_dump() {  # everything that can influence a build, once per job
  grp "environment"; uname -a; echo "cores=$(nproc_all) mem:"; free -m | head -2; df -h / "$PWD" | cat
  for v in KIT SRC NW PATH LD_LIBRARY_PATH WASM_MAX_MEMORY CCACHE_DIR CCACHE_BASEDIR CCACHE_COMPILERCHECK TARGET_ARCH; do echo "$v=${!v:-<unset>}"; done
  clang-19 --version | head -1 || true; gcc --version | head -1; ninja --version | sed 's/^/ninja /'; ccache --version | head -1 || true; python3 --version
  endgrp
}
