#!/bin/sh
# rt.sh <repo> key=value...   one paced run on <repo>'s tree, one RESULT line
# RT_JULIA_FLAGS replaces the default thread flags, as in RT_JULIA_FLAGS="-t 4 --gcthreads=2"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$1"; shift
perl -e 'alarm 600; exec @ARGV' julia ${RT_JULIA_FLAGS:--t auto} --startup-file=no --project="$REPO/test" "$HERE/rt2.jl" "$REPO" "$@" 2>&1 | python3 "$HERE/summ.py"
