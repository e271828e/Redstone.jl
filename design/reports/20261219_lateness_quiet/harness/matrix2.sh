#!/bin/sh
# matrix2.sh <out> <seconds> <repeats>: the second quiet matrix. Each configuration
# names the trees it runs on. After matrix.sh, with rt2.sh in place of rt.sh.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots
OUT="$1"; SEC="$2"; REP="$3"
: > "$OUT"
one() { # label tree cfg...
  label=$1; tree=$2; shift 2
  echo "LOAD $(sysctl -n vm.loadavg) $label $* rep=$i" >> "$OUT"
  echo "ENV windowserver=$(ps -o pcpu= -p 400 | tr -d ' ') ghostty=$(ps -o pcpu= -p 649 | tr -d ' ') idle_s=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {printf "%d", $NF/1000000000; exit}') $label $* rep=$i" >> "$OUT"
  res=$("$P/probes/harness/rt2.sh" "$tree" cells=10240 hz=1000 seconds="$SEC" label="$label" api=new "$@" 2>&1)
  echo "$res" >> "$OUT"
  echo "$res" | grep -q '^RESULT' || echo "FAILED $label $* rep=$i" >> "$OUT"
  echo "LOADAFTER $(sysctl -n vm.loadavg) $label $* rep=$i" >> "$OUT"
}
i=1
while [ $i -le $REP ]; do
  while read -r trees cfg; do
    [ -z "$cfg" ] && continue
    case $trees in both|base) one base $P/base $cfg ;; esac
    case $trees in both|wt) one wt $P/wt $cfg ;; esac
  done <<CFG
both log=off device=gui+churn busy=0.5
both log=off device=gui+churn busy=0.65
both log=off device=gui+churn busy=0.8
wt log=off device=tail sink=on busy=0.5
wt log=off device=hil busy=0.5
wt log=off device=hil busy=0.8 seconds=60
CFG
  i=$((i+1))
done
