#!/bin/bash
# 30-build.sh <label> <targets-file|-> <minutes>
# One time-boxed, verbose ninja phase. ninja is incremental (and ccache makes redone work cheap), so a phase that runs out of
# time is simply followed by another one (after the workflow saved the cache). Result is written to $NW/logs/status-<label>.txt:
#   complete | failed (real compile/link errors, -k 0 did everything else) | timeout (budget used up, resume me)
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"
: "${KIT:?}"; label=$1; tfile=$2; mins=$3
export PATH="$KIT/bin:$PATH" LD_LIBRARY_PATH="$KIT/lib" NINJA_STATUS='[%f/%t %es] '
mkdir -p logs; log_f="logs/ninja-$label.log"; st="logs/status-$label.txt"; cd node-src/out/Release
targets=(); [ "$tfile" != "-" ] && mapfile -t targets < <(grep -v '^$' "$NW/$tfile" 2>/dev/null || true)
[ "$tfile" = "-" ] && targets=(node)
log "phase=$label budget=${mins}min targets=${#targets[@]} cores=$(nproc_all)"
ccache -z >/dev/null 2>&1 || true
set +e
timeout -s INT -k 120 "${mins}m" ninja -k 0 -j "$(nproc_all)" -v -d stats "${targets[@]}" 2>&1 | tee "$NW/$log_f"
rc=${PIPESTATUS[0]}; set -e
if   [ "$rc" = 0 ];   then s=complete
elif [ "$rc" = 124 ] || [ "$rc" = 137 ]; then s=timeout
else s=failed; fi
echo "$s" > "$NW/$st"; cp -f .ninja_log "$NW/logs/ninja_log-$label.txt" 2>/dev/null || true
grp "ccache statistics ($label)"; ccache -s -v 2>&1 | head -40; endgrp
log "phase $label -> $s (rc=$rc)"
python3 "$NW/scripts/summarize.py" "$NW/$log_f" | head -60 || true
{ echo "status=$s"; echo "rc=$rc"; } >> "${GITHUB_OUTPUT:-/dev/null}"
exit 0
