#!/bin/zsh
# Trial runs (roadmap_test_suite.md, R16): named files through the driver and the
# gate's flags. Usage: run_named.sh <tag> <form> <workers or -> <file>...
# With no file named, the whole gate runs.
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/allocation_trial
tag=$1; form=$2; workers=$3; shift 3
log=../allocation_trial_probes/${tag}_${form}.log
[[ $workers != - ]] && export REDSTONE_TEST_WORKERS=$workers
start=$(date +%s)
REDSTONE_ALLOC_FORM=$form JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes \
  --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl "$@" > $log 2>&1
echo "$tag $form exit=$? wall=$(( $(date +%s) - start ))s $(rg 'Redstone:' $log)" >> ../allocation_trial_probes/runs.txt
