#!/bin/sh
# matrix_a.sh <out> : prototype A's matrix, 10 s a run, serially: the baseline tree, then the
# prototype under each policy, one RESULT line per run appended to <out>.
HERE="$(cd "$(dirname "$0")" && pwd)"; PG="$(dirname "$HERE")"; OUT="$1"
BASE=/Users/miguel/.julia/dev/Redstone.jl; PROTO="$PG/wt_gc_pacing"
while read -r cfg; do
  [ -z "$cfg" ] && continue
  "$HERE/rt.sh" "$BASE" cells=10240 seconds=10 label=base $cfg 2>&1 | grep RESULT >> "$OUT"
  for pol in ${POLICIES:-schedule gate gate_only}; do
    REDSTONE_GC_PACING=$pol "$HERE/rt.sh" "$PROTO" cells=10240 seconds=10 label=$pol $cfg 2>&1 | grep RESULT >> "$OUT"
  done
done <<'CFG'
hz=1000 device=gui+churn log=off busy=0.5 churn_mb=20
hz=1000 device=gui+churn log=off busy=0.8 churn_mb=20
hz=1000 device=gui+churn log=off busy=0.5 churn_mb=100
hz=1000 device=gui+churn log=off busy=0.8 churn_mb=100
hz=250 device=gui+churn log=off busy=0.5 churn_mb=20
hz=250 device=gui+churn log=off busy=0.8 churn_mb=20
hz=250 device=gui+churn log=off busy=0.5 churn_mb=100
hz=250 device=gui+churn log=off busy=0.8 churn_mb=100
hz=1000 device=none log=off busy=0.5
hz=1000 device=gui log=small busy=0.5
hz=250 device=gui log=small busy=0.5
CFG
echo DONE >> "$OUT"
