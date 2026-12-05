#!/bin/bash
# Six interleaved rounds of the parent, the tip and the fixed code, then the
# routed tests on the fixed code, after the timings so they do not load the CPU.
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees
P=$W/latency_probes/p_latency.jl
OUT=$W/latency_probes/runs3.log
: > "$OUT"
for round in 1 2 3 4 5 6; do
  for v in parent head noinfer; do
    for m in static dynamic; do
      (cd "$W/latency_$v" && julia --startup-file=no --project=test "$P" "$v" "$m" 2>&1 | tail -1) >> "$OUT"
    done
  done
done
echo done >> "$OUT"
cd "$W/latency_noinfer" && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes \
  --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl readers conditions trim linearize \
  > "$W/latency_probes/routed_noinfer.log" 2>&1
echo "routed exit $?" >> "$W/latency_probes/routed_noinfer.log"
