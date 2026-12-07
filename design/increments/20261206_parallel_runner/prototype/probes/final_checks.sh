#!/bin/bash
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes
{ echo "== final driver $(date '+%F %T'), load $(uptime | sed 's/.*load averages: //')"
  echo "-- none (final driver)"; $P/driver_checks.sh
  echo "-- M02_no_replacement (regenerated against the final driver)"; $P/driver_checks.sh $P/mutants/M02_no_replacement.patch
  echo "== done $(date '+%F %T')"; } > $P/mutants/final_checks.log 2>&1
