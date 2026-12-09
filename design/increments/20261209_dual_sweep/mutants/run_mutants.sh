#!/bin/zsh
# For each mutant named (or every patch here): apply it to the worktree's src/,
# run the gate with the cut in place, log, and restore src/. Logs: D_<mutant>_cut.log.
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep
PR=/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep_probes
cd $WT || exit 1
mutants=("$@")
[[ ${#mutants} -eq 0 ]] && mutants=($(cd $PR/mutants && /bin/ls *.patch | sed 's/\.patch$//'))
for m in $mutants; do
    log=$PR/D_${m}_cut.log
    git apply $PR/mutants/$m.patch || { echo "$m: apply failed" >> $PR/D_summary.txt; continue; }
    uptime > $log
    start=$(date +%s)
    JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes \
        --depwarn=yes --project=test test/runtests.jl >> $log 2>&1
    code=$?
    uptime >> $log
    git checkout -- src/
    echo "$m exit=$code $(( $(date +%s) - start ))s $(rg -o 'Redstone: .*' $log | head -1) | $(rg -o 'Failed: .*' $log | head -1)" >> $PR/D_summary.txt
    echo "status after $m: $(git status --short | tr '\n' ' ')" >> $PR/D_summary.txt
done
