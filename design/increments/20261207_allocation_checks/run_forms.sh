#!/bin/zsh
# Trial runs (roadmap_test_suite.md, R16): the `library` file alone under each
# form, through the driver and the gate's flags. Usage: run_forms.sh <tag> <form>...
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/allocation_trial
tag=$1; shift
for form in "$@"; do
  log=../allocation_trial_probes/library_${form}_${tag}.log
  start=$(date +%s)
  REDSTONE_ALLOC_FORM=$form JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes \
    --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl library > $log 2>&1
  echo "$form $tag exit=$? wall=$(( $(date +%s) - start ))s" >> ../allocation_trial_probes/runs.txt
done
