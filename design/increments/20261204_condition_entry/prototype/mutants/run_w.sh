# The diagnostics file, mutants W1-W3 on it, then the gate.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry
p=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_probes
flags='-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test'
JULIA_LOAD_PATH="@" julia $flags test/runtests.jl diagnostics > $p/subset_6.log 2>&1
for s in w1_branch_swapped w2_test_any_dual w3_old_wording; do
    bash $p/mutants/$s.sh apply > $p/mutants/$s.log 2>&1
    JULIA_LOAD_PATH="@" julia $flags test/runtests.jl diagnostics > $p/mutants/$s.run.log 2>&1
    bash $p/mutants/$s.sh revert >> $p/mutants/$s.log 2>&1
done
git diff --stat src/diagnostics.jl > $p/mutants/after_revert_w.stat
JULIA_LOAD_PATH="@" julia $flags test/runtests.jl > $p/gate_worktree_4.log 2>&1
