#!/bin/zsh
# Run each mutant named in $MUTANTS on a fresh copy of the worktree against the routed files.
#   probes/mutants.sh <table_type dir> <files...>
dir=$1; shift
for m in ${=MUTANTS}; do
    rm -rf $dir/mutant2 && rsync -a --exclude .git $dir/wt/ $dir/mutant2/
    python3 $dir/probes/mutant.py $dir/mutant2 $m
    (cd $dir/mutant2 && JULIA_LOAD_PATH="@" REDSTONE_TEST_WORKERS=4 julia -t auto --startup-file=no --check-bounds=yes \
        --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $dir/probes/mutant_$m.log 2>&1)
    echo "$m: $(rg '^Redstone:' $dir/probes/mutant_$m.log)"
    rg -o '^\w+ +\|.*' $dir/probes/mutant_$m.log | rg -v 'Pass  Total' | sed 's/^/    /'
done
rm -rf $dir/mutant2
