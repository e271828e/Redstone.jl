#!/bin/zsh
# Run each mutant on a fresh copy of the worktree against the routed files.
#   probes/mutants.sh <table_type dir> <files...>
dir=$1; shift
for m in plane_untyped handle_untyped sim_abstract published_untyped handle_param_first record_dropped; do
    rm -rf $dir/mutant && rsync -a --exclude .git $dir/wt/ $dir/mutant/
    python3 $dir/probes/mutant.py $dir/mutant $m
    (cd $dir/mutant && JULIA_LOAD_PATH="@" REDSTONE_TEST_WORKERS=4 julia -t auto --startup-file=no --check-bounds=yes \
        --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $dir/probes/mutant_$m.log 2>&1)
    echo "$m: $(rg '^Redstone:' $dir/probes/mutant_$m.log)"
    rg -o '^\w+ +\|.*' $dir/probes/mutant_$m.log | rg -v 'Pass  Total' | sed 's/^/    /'
done
rm -rf $dir/mutant
