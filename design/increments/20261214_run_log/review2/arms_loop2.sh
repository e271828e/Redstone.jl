cd ../Redstone.jl-worktrees/run_log/review2/wt
for r in 1 2 3; do for k in a b c d; do
 ( SECS=40 ARM=valid MASK=${MASKV:-none} julia --project=test --startup-file=no -t 4,1 ../probes/sigint_arms.jl > ../l2_${MASKV:-none}_$r$k.txt 2>&1 & p=$!
   for i in $(seq 1 100); do kill -0 $p 2>/dev/null || exit 0; sleep 1; done; kill -9 $p 2>/dev/null; echo STUCK >> ../l2_${MASKV:-none}_$r$k.txt ) &
done; wait; done
