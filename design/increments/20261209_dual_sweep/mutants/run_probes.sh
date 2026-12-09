#!/bin/zsh
# For each mutant named (or every patch here): apply it, run the sweep probe,
# restore src/. Output: P_<mutant>.tsv; P_baseline.tsv with no mutant.
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep
PR=/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep_probes
cd $WT || exit 1
probe() {
    JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test \
        $PR/sweep_probe.jl $PR/P_$1.tsv > $PR/P_$1.log 2>&1
}
mutants=("$@")
[[ ${#mutants} -eq 0 ]] && mutants=(baseline $(cd $PR/mutants && /bin/ls *.patch | sed 's/\.patch$//'))
for m in $mutants; do
    if [[ $m == baseline ]]; then probe baseline; continue; fi
    git apply $PR/mutants/$m.patch || { echo "$m: apply failed"; continue; }
    probe $m
    git checkout -- src/
    echo "$m: $(rg -c 'CHANGED' $PR/P_$m.tsv) changed, $(rg -c 'nominal-refused' $PR/P_$m.tsv) nominal-refused; status: $(git status --short | tr '\n' ' ')"
done
