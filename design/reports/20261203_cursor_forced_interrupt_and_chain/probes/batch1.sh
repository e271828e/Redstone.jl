#!/bin/zsh
cd "$(dirname "$0")"
export JULIA_LOAD_PATH="$REDSTONE:$REDSTONE/examples:@stdlib" EXAMPLES=$REDSTONE/examples/src
AB_FIXTURE=gain ./run_ab.sh ab.jl 2 2 logs/c_gain_64.log v0 vA v5
AB_FIXTURE=ring ./run_ab.sh ab.jl 2 2 logs/c_ring_64.log v0 vA v5
AB_FLEET=1 ./run_ab.sh ab_aircraft.jl 2 2 logs/c_air_1.log v0h v1h Ah head
AB_FLEET=10 AB_FRAMES=300 ./run_ab.sh ab_aircraft.jl 2 2 logs/c_air_10.log v0h v1h Ah head
for n in 16 32 128 256; do
  AB_N=$n AB_FIXTURE=gain AB_SAMPLES=100 ./run_ab.sh ab.jl 1 2 logs/c_gain_$n.log v0 vA v5
  AB_N=$n AB_FIXTURE=ring AB_SAMPLES=100 ./run_ab.sh ab.jl 1 2 logs/c_ring_$n.log v0 vA v5
done
echo BATCH1 DONE > logs/batch1.done
