#!/bin/sh
# series.sh <tree> <label> [extra keys...]: the brief's four rows at 10 s, serially
PG=/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage
TREE="$1"; LABEL="$2"; shift 2
for dev in none tail gui gui+churn; do
  "$PG/harness/rt.sh" "$TREE" cells=10240 hz=1000 seconds=10 log=off device=$dev label=$LABEL "$@"
done
