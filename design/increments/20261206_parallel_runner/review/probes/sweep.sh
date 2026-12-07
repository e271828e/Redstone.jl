#!/bin/bash
# The checks on the landed driver, then once per mutant; writes mutants/review_summary.log.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/probes
out=$P/mutants/review_summary.log
{ echo "== sweep $(date '+%F %T')"; echo "-- none (fcc6aa37)"; $P/driver_checks.sh
  for m in $P/mutants/M*.patch; do echo "-- $(basename $m .patch)"; $P/driver_checks.sh "$m"; done
  echo "== done $(date '+%F %T')"; } > "$out" 2>&1
