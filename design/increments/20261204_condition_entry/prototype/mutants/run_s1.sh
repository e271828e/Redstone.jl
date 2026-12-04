# The conditions subset, mutants M5-M7 on it, then the gate.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry
p=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_probes
flags='-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test'
JULIA_LOAD_PATH="@" julia $flags test/runtests.jl conditions > $p/subset_4.log 2>&1
for s in m5_inexact_arm m6_number_fallback_arm m7_vector_any_step3; do
    bash $p/mutants/$s.sh apply > $p/mutants/$s.log 2>&1
    JULIA_LOAD_PATH="@" julia $flags test/runtests.jl conditions > $p/mutants/$s.run.log 2>&1
    bash $p/mutants/$s.sh revert >> $p/mutants/$s.log 2>&1
    rg -n 'Error During Test|Test Failed' $p/mutants/$s.run.log >> $p/mutants/$s.log
done
git diff --stat src/conditions.jl > $p/mutants/after_revert_s1.stat
JULIA_LOAD_PATH="@" julia $flags test/runtests.jl > $p/gate_worktree_2.log 2>&1
