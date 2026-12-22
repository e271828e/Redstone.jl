#!/bin/sh
# rt3.sh <repo> key=value...   one paced run on <repo>'s tree, one RESULT line
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$1"; shift
perl -e 'alarm 300; exec @ARGV' julia ${RT_JULIA_FLAGS:--t auto} --startup-file=no --project="$REPO/test" "$HERE/rt3.jl" "$REPO" "$@" 2>&1 | python3 "$HERE/summ.py"
