#!/bin/zsh
# Apply each reviewer mutant alone in wt_review, run the named files, restore.
#   rmutants.sh <mutants...> -- <files...>
dir=/Users/miguel/.julia/dev/Redstone.jl-worktrees/table_type
wt=$dir/wt_review
mutants=()
while [[ $1 != "--" ]]; do mutants+=$1; shift; done; shift
for m in $mutants; do
    git -C $wt checkout -- src
    python3 $dir/review/rmutant2.py $wt $m || { echo "$m: did not apply"; continue; }
    (cd $wt && JULIA_LOAD_PATH="@" REDSTONE_TEST_WORKERS=4 julia -t auto --startup-file=no --check-bounds=yes \
        --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $dir/review/rmutant2_$m.log 2>&1)
    echo "$m: $(rg '^Redstone:' $dir/review/rmutant2_$m.log)"
    rg -o '^\w+ +\|.*' $dir/review/rmutant2_$m.log | rg -v 'Pass  Total' | sed 's/^/    /'
    git -C $wt checkout -- src
done
git -C $wt status --short
