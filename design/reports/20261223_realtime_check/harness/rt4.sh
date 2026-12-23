#!/bin/sh
# rt4.sh <repo> key=value...   one paced run on <repo>'s tree, one RESULT line
HERE="$(cd "$(dirname "$0")" && pwd)"; REPO="$1"; shift
export JULIA_DEPOT_PATH="$HERE/../depot:$HOME/.julia:" JULIA_MAX_NUM_PRECOMPILE_FILES=50; unset JULIA_PROJECT
perl -e 'alarm 300; exec @ARGV' julia ${RT_JULIA_FLAGS:--t auto} --startup-file=no --project="$REPO/test" "$HERE/rt4.jl" "$REPO" "$@" 2>&1 | python3 "$HERE/summ.py"
