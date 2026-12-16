cd ../Redstone.jl-worktrees/run_log/review2/wt
for r in 1 2 3; do for k in a b c d; do
 ( SECS=35 ARM=valid MASK=${MASKV:-none} julia --project=test --startup-file=no -t 4,1 ../probes/sigint_arms.jl > ../l3_${MASKV:-none}_$r$k.txt 2>&1 & p=$!
   for i in $(seq 1 75); do kill -0 $p 2>/dev/null || exit 0; sleep 1; done; sample $p 1 -mayDie > ../sample_${MASKV:-none}_$r$k.txt 2>&1; kill -9 $p 2>/dev/null; echo STUCK >> ../l3_${MASKV:-none}_$r$k.txt ) &
done; wait; done
