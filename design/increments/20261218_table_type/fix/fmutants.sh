#!/bin/zsh
# Apply each fixer mutant alone on the real tree, run dataplane and lifecycle, restore.
F=/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type/fix
R=/Users/miguel/.julia/dev/Redstone.jl
for m in none default_ctors positional; do
    cp $F/sim.jl.fixed $R/src/sim.jl
    [[ $m == none ]] || python3 $F/fmutant.py $R $m
    (cd $R && JULIA_LOAD_PATH="@" REDSTONE_TEST_WORKERS=2 julia -t auto --startup-file=no --check-bounds=yes \
        --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl dataplane lifecycle > $F/fmutant_$m.log 2>&1)
    echo "$m: $(rg '^Redstone:' $F/fmutant_$m.log)"
done
cp $F/sim.jl.fixed $R/src/sim.jl
cmp $R/src/sim.jl $F/sim.jl.fixed && echo restored
