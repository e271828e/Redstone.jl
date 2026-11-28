#!/bin/bash
# Runs each mutant named in $@ (or all) in the review worktree, one at a time:
# apply, run its subset under the gate's flags, record the summary, restore.
TREE=/Users/miguel/.julia/dev/Redstone.jl-worktrees/base_tick_review
PROBES=/Users/miguel/.julia/dev/Redstone.jl-worktrees/base_tick_review_probes
OUT=$PROBES/mutants
mkdir -p "$OUT"
ids="$@"
[ -z "$ids" ] && ids=$(python3 -I "$PROBES/mutants.py" list | cut -d' ' -f1)
cd "$TREE" || exit 1
for id in $ids; do
    if ! git diff --quiet; then echo "tree dirty before $id" >> "$OUT/summary.txt"; exit 1; fi
    if [ "$id" = baseline ]; then
        file=Project.toml
        subset="discrete show descriptor diagnostics build trace stepper lattices adaptive"
    else
        file=$(python3 -I "$PROBES/mutants.py" apply "$TREE" "$id") || { echo "$id APPLY-FAILED" >> "$OUT/summary.txt"; continue; }
        subset=$(python3 -I "$PROBES/mutants.py" subset "$id")
    fi
    JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes \
        --project=test test/runtests.jl $subset > "$OUT/$id.out" 2>&1
    status=$?
    git checkout -- "$file"
    fails=$(rg -n "Test Failed|Error During Test" "$OUT/$id.out" | head -3 | tr '\n' ' ' | cut -c1-300)
    tally=$(rg "^selected\s" "$OUT/$id.out" | tail -1)
    echo "$id exit=$status | $tally | $fails" >> "$OUT/summary.txt"
done
echo DONE >> "$OUT/summary.txt"
