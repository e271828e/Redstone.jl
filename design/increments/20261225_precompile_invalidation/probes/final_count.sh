#!/bin/bash
C=../Redstone.jl-worktrees/precompile-compare; cd $C
export JULIA_DEPOT_PATH="$C/depots/wt:$C/depots/mix2:$HOME/.julia:" JULIA_NUM_PRECOMPILE_TASKS=3
rm -rf envs/wt_docs; mkdir envs/wt_docs; julia --startup-file=no --project=envs/wt_docs -e 'using Pkg; Pkg.offline(true); Pkg.develop(path="../Redstone.jl-worktrees/precompile"; io=devnull); Pkg.add("CairoMakie"; io=devnull)' > logs/cm_env.txt 2>&1
for e in wt held_wt new1 new2 new3 new4 new6 wt_docs; do julia --startup-file=no --project=envs/$e -e 'using Redstone' > /dev/null 2>&1; done
one() { julia --startup-file=no --project=$2 scripts/real.jl $1 > logs/last_$1.txt 2>&1; grep -m1 '^## ' logs/last_$1.txt || echo "FAILED $1 $(tail -1 logs/last_$1.txt | cut -c1-150)"; }
export -f one
{ for p in $(grep '^ok' logs/held_env_mix2.txt | cut -d' ' -f2); do echo "$p envs/held_wt"; done
  for p in ComponentArrays DataFrames Plots Unitful OrdinaryDiffEq ControlSystemsBase; do echo "$p envs/wt"; done
  echo "CairoMakie envs/wt_docs"; for p in Symbolics ModelingToolkit; do echo "$p envs/new1"; done
  for p in Measurements DynamicQuantities JuMP; do echo "$p envs/new2"; done; for p in Rotations CoordinateTransformations SatelliteToolbox; do echo "$p envs/new3"; done
  for p in CSV JLD2 MAT; do echo "$p envs/new4"; done; echo "CUDA envs/new6"; } | xargs -P 3 -L 1 bash -c 'one $0 $1'
