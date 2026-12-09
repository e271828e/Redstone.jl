#!/bin/zsh
# For each surviving mutant named: apply it, restore the original sweep in
# test_build.jl, run `build`, then put the cut's test_build.jl back and restore src/.
# Logs: D_<mutant>_sweep.log.
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep
PR=/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep_probes
cd $WT || exit 1
cp test/test_build.jl $PR/test_build_cut.jl
for m in "$@"; do
    log=$PR/D_${m}_sweep.log
    git apply $PR/mutants/$m.patch || { echo "$m: apply failed" >> $PR/D_summary.txt; continue; }
    git show 8ec15882:test/test_build.jl > test/test_build.jl
    uptime > $log
    JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes \
        --depwarn=yes --project=test test/runtests.jl build >> $log 2>&1
    code=$?
    uptime >> $log
    cp $PR/test_build_cut.jl test/test_build.jl
    git checkout -- src/
    echo "$m (original sweep, build only) exit=$code $(rg -o 'Redstone: .*' $log | head -1) | $(rg -o 'Failed: .*' $log | head -1)" >> $PR/D_summary.txt
    echo "status after $m sweep run: $(git status --short | tr '\n' ' ')" >> $PR/D_summary.txt
done
