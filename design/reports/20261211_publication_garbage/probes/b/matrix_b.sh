#!/bin/sh
# Prototype B's harness rows, serially: 20 s each, gui device, log on/small at 1000 and 250 Hz,
# on the baseline tree, the prototype's whole-table log and the prototype's selected log.
PG=/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage
OUT=$PG/probes_b/results_b.txt
BASE=/Users/miguel/.julia/dev/Redstone.jl
MINE=$PG/wt_flat_log
for hz in 1000 250; do
  for log in on small; do
    $PG/harness/rt.sh $BASE cells=10240 hz=$hz seconds=20 device=gui log=$log label=base >> $OUT
    $PG/harness/rt.sh $MINE cells=10240 hz=$hz seconds=20 device=gui log=$log label=flat >> $OUT
    $PG/harness/rt.sh $MINE cells=10240 hz=$hz seconds=20 device=gui log=$log label=flat_sel "init:log=reads(q = get_output(\"stamp\", :q))" >> $OUT
  done
done
$PG/harness/rt.sh $MINE cells=10240 hz=1000 seconds=20 device=gui log=off label=flat >> $OUT
echo MATRIX_DONE >> $OUT
