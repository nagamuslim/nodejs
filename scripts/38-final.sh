#!/bin/bash
# 38-final.sh <name> <phase-prefix> : decide the job's final state from the last phase that ran; exit non-zero unless complete.
source "$(dirname "$0")/lib.sh"; NW=$(cd "$(dirname "$0")/.." && pwd); cd "$NW"; name=$1; pfx=$2; mkdir -p logs
last=$(ls logs/status-"$pfx"-p*.txt 2>/dev/null | sort -V | tail -1 || true)
s=unknown; [ -n "$last" ] && s=$(cat "$last"); echo "$s" > "logs/final-$name.txt"
echo "FINAL $name = $s  (from ${last:-no phase ran})"
{ echo "| $name | **$s** | $(ls logs/status-"$pfx"-p*.txt 2>/dev/null | wc -l) phase(s) |"; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
[ "$s" = complete ]
