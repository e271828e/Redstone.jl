# After the pin fix: the conditions subset, M7 again on the fixed pin, then the gate.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry
p=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_probes
flags='-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test'
JULIA_LOAD_PATH="@" julia $flags test/runtests.jl conditions > $p/subset_5.log 2>&1
bash $p/mutants/m7_vector_any_step3.sh apply > $p/mutants/m7_vector_any_step3_b.log 2>&1
JULIA_LOAD_PATH="@" julia $flags test/runtests.jl conditions > $p/mutants/m7_vector_any_step3_b.run.log 2>&1
bash $p/mutants/m7_vector_any_step3.sh revert >> $p/mutants/m7_vector_any_step3_b.log 2>&1
git diff --stat src/conditions.jl > $p/mutants/after_revert_s1_b.stat
JULIA_LOAD_PATH="@" julia $flags test/runtests.jl > $p/gate_worktree_3.log 2>&1
