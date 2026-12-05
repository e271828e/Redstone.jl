#!/bin/bash
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees
P=$W/latency_probes/p_latency.jl
OUT=$W/latency_probes/runs2.log
: > "$OUT"
(cd "$W/latency_noinfer" && julia --startup-file=no --project=test "$P" noinfer static > "$W/latency_probes/warm_noinfer.log" 2>&1)
for round in 1 2 3 4 5 6; do
  for v in head noinfer; do
    for m in static dynamic attr; do
      (cd "$W/latency_$v" && julia --startup-file=no --project=test "$P" "$v" "$m" 2>&1 | tail -1) >> "$OUT"
    done
  done
done
echo done >> "$OUT"
