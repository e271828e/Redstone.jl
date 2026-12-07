#!/bin/bash
# The checks on the fixed driver, then once per mutant in the folder beside this script. Writes
# CHECKS_PROBES/summary.log; driver_checks.sh reads the same variables for its paths.
HERE=$(cd "$(dirname "$0")" && pwd)
P=${CHECKS_PROBES:-/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_fix/probes}
mkdir -p "$P"
{ echo "== sweep $(date '+%F %T')"; echo "-- none"; "$HERE/driver_checks.sh"
  for m in "$HERE"/mutants/M*.patch; do echo "-- $(basename "$m" .patch)"; "$HERE/driver_checks.sh" "$m"; done
  echo "== done $(date '+%F %T')"; } > "$P/summary.log" 2>&1
