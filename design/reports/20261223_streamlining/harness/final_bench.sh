#!/bin/zsh
# The quiet comparison of the original and the final tree: three interleaved rounds of every scenario, then the loop alone by model size.
cd "$(dirname "$0")"; source ./env.sh
date; uptime
./ladder.sh 3 small,aircraft,service,repeated,distinct,package orig final
for i in 1 2 3; do for t in orig final; do
  REPS=25 julia --startup-file=no --project=trees/$t/examples /private/tmp/claude-501/s/424946828606/scratchpad/track_fix/walk.jl $t > results/walk_$t.$i.txt 2>&1
done; done
date; uptime
caffeinate -u -t 2
