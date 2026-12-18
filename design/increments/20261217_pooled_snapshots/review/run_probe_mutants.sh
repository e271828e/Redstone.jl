#!/bin/bash
# Run probe_gaps.jl under each named mutant, and probe_lock_park.jl under the lock dropped.
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/wt_review
MUT=$R/mut_tree
: > $R/probe_mutants.out
for m in sim_take_by_boundary take_keeps_frame take_keeps_pacer install_no_fallback; do
  rsync -a --delete $WT/src/ $MUT/src/
  python3 $R/mutant_review.py $MUT $m > /dev/null
  (cd $MUT && perl -e 'alarm 400; exec @ARGV' julia -t auto --startup-file=no --project=test $R/probe_gaps.jl > $R/logs/probe_gaps_$m.log 2>&1)
  echo "$m: $(grep -A1 '^Test Summary' $R/logs/probe_gaps_$m.log | tail -1); failed at $(grep -o 'probe_gaps.jl:[0-9]*' $R/logs/probe_gaps_$m.log | sort -u | tr '\n' ' ')" >> $R/probe_mutants.out
done
rsync -a --delete $WT/src/ $MUT/src/
python3 - <<'PY'
p = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/review/mut_tree/src/sim.jl"
t = open(p).read()
old = "    @lock plane.inspection begin\n        pooled = _hold!"
assert t.count(old) == 1
open(p, "w").write(t.replace(old, "    begin\n        pooled = _hold!"))
PY
(cd $MUT && perl -e 'alarm 400; exec @ARGV' julia -t auto --startup-file=no --project=test $R/probe_lock_park.jl > $R/logs/probe_lock_park_unlocked.log 2>&1)
echo "sim_take_unlocked, parked lock probe: $(grep -A1 '^Test Summary' $R/logs/probe_lock_park_unlocked.log | tail -1)" >> $R/probe_mutants.out
rsync -a --delete $WT/src/ $MUT/src/
echo done >> $R/probe_mutants.out
