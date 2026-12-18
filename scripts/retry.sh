#!/bin/bash
# retry.sh N SLEEP cmd...  : network steps (git clone, curl, apt) fail transiently on hosted runners; try again before giving up.
n=$1; s=$2; shift 2; i=1
until "$@"; do rc=$?; [ "$i" -ge "$n" ] && { echo "retry.sh: giving up after $i attempts (rc=$rc): $*" >&2; exit "$rc"; }
  echo "retry.sh: attempt $i failed (rc=$rc), sleeping $((s*i))s: $*" >&2; sleep $((s*i)); i=$((i+1)); done
