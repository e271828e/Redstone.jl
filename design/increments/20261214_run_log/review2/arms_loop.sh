cd ../Redstone.jl-worktrees/run_log/review2/wt
# 4 at once: one process a run, each bounded at 110 s
for r in 1 2; do for c in "valid none" "valid gc" "refused none" "valid both"; do set -- $c
 ( SECS=40 ARM=$1 MASK=$2 julia --project=test --startup-file=no -t 4,1 ../probes/sigint_arms.jl > ../loop_$1_$2_$r.txt 2>&1 & p=$!
   for i in $(seq 1 110); do kill -0 $p 2>/dev/null || exit 0; sleep 1; done; kill -9 $p 2>/dev/null; echo STUCK >> ../loop_$1_$2_$r.txt ) &
done; wait; done
