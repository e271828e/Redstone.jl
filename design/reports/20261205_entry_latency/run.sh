#!/bin/bash
# Warm each tree once (precompile), then six interleaved rounds of every
# variant and mode, each in a fresh process.
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees
P=$W/latency_probes/p_latency.jl
OUT=$W/latency_probes/runs.log
: > "$OUT"
for v in parent head nospec; do
  (cd "$W/latency_$v" && julia --startup-file=no --project=test "$P" "$v" static > "$W/latency_probes/warm_$v.log" 2>&1)
done
for round in 1 2 3 4 5 6; do
  for v in parent head nospec; do
    for m in static dynamic; do
      (cd "$W/latency_$v" && julia --startup-file=no --project=test "$P" "$v" "$m" 2>&1 | tail -1) >> "$OUT"
    done
  done
  for v in head nospec; do
    (cd "$W/latency_$v" && julia --startup-file=no --project=test "$P" "$v" attr 2>&1 | tail -1) >> "$OUT"
  done
done
echo done >> "$OUT"
