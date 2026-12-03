#!/bin/zsh
# run_ab.sh <script> <processes> <copies> <log> <variant>... : each process loads every
# variant <copies> times, interleaved, the list rotated from process to process.
cd "$(dirname "$0")"
script=$1; procs=$2; copies=$3; log=$4; shift 4
vars=("$@")
: > $log
for p in $(seq 1 $procs); do
  list=()
  for c in $(seq 1 $copies); do list+=("${vars[@]}"); done
  echo "PROCESS $p order ${list[@]}" >> $log
  julia --startup-file=no -t 1 $script "${list[@]}" 2>&1 | grep -E "^CASE|ERROR|rror:" >> $log
  vars=("${vars[@]:1}" "${vars[1]}")
done
echo DONE >> $log
