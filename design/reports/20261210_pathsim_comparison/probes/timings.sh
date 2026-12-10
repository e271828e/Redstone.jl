#!/bin/zsh
# Every timing of the report, one after another. Usage: zsh timings.sh <python with pathsim 0.33.0>
zmodload zsh/datetime
cd ${0:A:h}; P=$1; R=${0:A:h:h:h:h:h}; jl() { julia --startup-file=no --project=$R $@ }
$P bench_pathsim.py; jl bench_redstone.jl; $P more_pathsim.py; jl robertson.jl
for i in {1..5}; do
  t=$EPOCHREALTIME; $P ttfr.py >/dev/null; printf "pathsim fresh %.2f  " $((EPOCHREALTIME-t))
  t=$EPOCHREALTIME; jl ttfr.jl >/dev/null; printf "redstone fresh %.2f\n" $((EPOCHREALTIME-t))
done
$P ttfr_import.py; jl scale.jl
