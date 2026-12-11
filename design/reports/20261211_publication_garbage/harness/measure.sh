#!/bin/sh
# measure.sh <out> <seconds> <repeats> : every tree, every configuration, interleaved, serially.
PG="${PG:-/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage}"
OUT="$1"; SEC="$2"; REP="$3"
: > "$OUT"
i=1
while [ $i -le $REP ]; do
  while read -r cfg; do
    [ -z "$cfg" ] && continue
    while read -r label tree policy; do
      [ -z "$label" ] && continue
      REDSTONE_GC_PACING="$policy" "$PG/harness/rt.sh" "$tree" cells=10240 hz=1000 seconds="$SEC" label="$label" $cfg >> "$OUT" 2>&1
    done <<TREES
base /Users/miguel/.julia/dev/Redstone.jl off
A_gate $PG/wt_gc_pacing gate
B_log $PG/wt_flat_log off
C_pool $PG/wt_leased off
BC $PG/wt_combined off
BCA_gate $PG/wt_combined gate
TREES
  done <<CFG
log=off device=none busy=0.5
log=off device=gui+churn busy=0.8
log=on device=gui busy=0.5
log=small device=gui busy=0.8
log=small device=gui+churn busy=0.8
CFG
  i=$((i+1))
done
