# Apply each mutant, run the routed subset, record the red tests, revert.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry
m=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_probes/mutants
for s in m1_no_step1 m2_step2_at_cell m3_step3_at_declared m4_specialized_step1; do
    bash $m/$s.sh apply > $m/$s.log 2>&1
    JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes \
        --project=test test/runtests.jl conditions linearize trim > $m/$s.run.log 2>&1
    bash $m/$s.sh revert >> $m/$s.log 2>&1
    rg -n 'Error During Test|Test Failed' $m/$s.run.log >> $m/$s.log
done
git diff --stat src/conditions.jl > $m/after_revert.stat
