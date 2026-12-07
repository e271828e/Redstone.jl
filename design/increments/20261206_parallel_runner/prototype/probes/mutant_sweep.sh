#!/bin/bash
# Runs driver_checks.sh on the unmutated driver, then once per mutant patch; writes mutants/summary.log.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes
out=$P/mutants/summary.log
{ echo "== sweep $(date '+%F %T'), load $(uptime | sed 's/.*load averages: //')"
  echo "-- none (the driver as built)"; $P/driver_checks.sh
  for m in $P/mutants/M*.patch; do echo "-- $(basename $m .patch)"; $P/driver_checks.sh "$m"; done
  echo "== done $(date '+%F %T')"; } > "$out" 2>&1
