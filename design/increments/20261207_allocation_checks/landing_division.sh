#!/bin/zsh
# The division's checks on the real tree: each library file alone in a fresh
# worker, in two runs of four, then the gate.
cd /Users/miguel/.julia/dev/Redstone.jl
P=../Redstone.jl-worktrees/allocation_trial_probes
run() { JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@"; }
REDSTONE_TEST_WORKERS=4 run library library_continuous library_controllers library_junctions > $P/division_alone_a.log 2>&1; echo "alone a exit=$?"
REDSTONE_TEST_WORKERS=4 run library_linear library_discrete library_discontinuities library_sources > $P/division_alone_b.log 2>&1; echo "alone b exit=$?"
rg -h '^library\w* +\|' $P/division_alone_a.log $P/division_alone_b.log | cut -c1-70
rg -h 'Test Failed|Error During' -A 4 $P/division_alone_a.log $P/division_alone_b.log | head -20 | cut -c1-200
run > $P/landing_gate_division.log 2>&1; echo "gate exit=$?"
rg -n 'Redstone:|Slowest' $P/landing_gate_division.log | cut -c1-220
rg -h '^library\w* +\|' $P/landing_gate_division.log | cut -c1-70
