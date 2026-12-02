#!/bin/zsh
# run_ab.sh <processes> <copies> <log> <variant>... : each process loads every
# variant <copies> times, interleaved, the list rotated from process to process.
cd "$(dirname "$0")/.."
procs=$1; copies=$2; log=$3; shift 3
vars=("$@")
: > $log
for p in $(seq 1 $procs); do
  list=()
  for c in $(seq 1 $copies); do list+=("${vars[@]}"); done
  echo "PROCESS $p order ${list[@]}" >> $log
  julia --startup-file=no -t 1 --project=. bench/ab.jl "${list[@]}" 2>&1 | grep -E "^CASE|ERROR|error" >> $log
  vars=("${vars[@]:1}" "${vars[1]}")
done
echo DONE >> $log
