#!/bin/zsh
# The last sites and the dependency's removal, on the real tree: the workspace
# resolved, the examples' runner, the gate, and the conventional entry point.
cd /Users/miguel/.julia/dev/Redstone.jl
P=../Redstone.jl-worktrees/allocation_trial_probes
cp Manifest.toml $P/Manifest.before.toml
julia --startup-file=no --project=. -e 'using Pkg; Pkg.resolve()' > $P/landing_resolve.log 2>&1; echo "resolve exit=$?"
rg -c 'BenchmarkTools' Manifest.toml
julia --startup-file=no --project=examples -e 'using Pkg; Pkg.test()' > $P/landing_examples.log 2>&1; echo "examples exit=$?"
rg -n 'Test Summary' -A 3 $P/landing_examples.log | cut -c1-160 | tail -6
JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl > $P/landing_gate_last.log 2>&1; echo "gate exit=$?"
rg -n 'Redstone:|Slowest' $P/landing_gate_last.log | cut -c1-200
julia --startup-file=no --project=. -e 'using Pkg; Pkg.test()' > $P/landing_pkgtest.log 2>&1; echo "Pkg.test exit=$?"
rg -n 'Redstone:|tests passed|Testing Redstone' $P/landing_pkgtest.log | cut -c1-200 | tail -4
git status --short
