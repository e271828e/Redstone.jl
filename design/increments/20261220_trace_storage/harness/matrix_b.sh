#!/bin/sh
# matrix_b.sh <out> <repeats>: phase B's paced rows, each `log=off device=hil
# busy=0.8 seconds=60` at cells=10240 hz=1000, after matrix2.sh: the worktree with
# the trace on (its page-end frames printed), the worktree under `trace = false`,
# and the real tree with the trace on as the same night's base. Repeats interleave.
H=/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/probes/harness
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/wt
BASE=/Users/miguel/.julia/dev/Redstone.jl
OUT="$1"; REP="$2"
: > "$OUT"
one() { # label tree extra...
  label=$1; tree=$2; shift 2
  echo "LOAD $(sysctl -n vm.loadavg) $label rep=$i" >> "$OUT"
  echo "ENV windowserver=$(ps -o pcpu= -p 400 | tr -d ' ') ghostty=$(ps -o pcpu= -p 649 | tr -d ' ') idle_s=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {printf "%d", $NF/1000000000; exit}') $label rep=$i" >> "$OUT"
  res=$("$H/rt2.sh" "$tree" cells=10240 hz=1000 seconds=60 log=off device=hil busy=0.8 label="$label" api=new "$@" 2>&1)
  echo "$res" >> "$OUT"
  echo "$res" | grep -q '^RESULT' || echo "FAILED $label rep=$i" >> "$OUT"
  echo "LOADAFTER $(sysctl -n vm.loadavg) $label rep=$i" >> "$OUT"
}
i=1
while [ $i -le $REP ]; do
  one wt_on "$WT" pages=on
  one wt_off "$WT" init:trace=false
  one base "$BASE"
  i=$((i+1))
done
