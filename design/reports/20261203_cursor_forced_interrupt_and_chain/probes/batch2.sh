#!/bin/zsh
cd "$(dirname "$0")"
export JULIA_LOAD_PATH="$REDSTONE:$REDSTONE/examples:@stdlib" EXAMPLES=$REDSTONE/examples/src
AB_FIXTURE=fan ./run_ab.sh ab.jl 2 2 logs/d_fan_64.log v0 vA v5 C
AB_FIXTURE=gain ./run_ab.sh ab.jl 2 2 logs/d_gain_64.log v0 vA v5 C
AB_FLEET=1 ./run_ab.sh ab_aircraft.jl 3 2 logs/d_air_1.log v0h Ah head C
AB_FLEET=10 AB_FRAMES=300 ./run_ab.sh ab_aircraft.jl 2 2 logs/d_air_10.log v0h Ah head C
AB_FIXTURE=poly ./run_ab.sh ab.jl 1 2 logs/d_poly_64.log v0 vA v5 C
AB_FIXTURE=call ./run_ab.sh ab.jl 1 2 logs/d_call_64.log v0 vA v5 C
echo BATCH2 DONE > logs/batch2.done
