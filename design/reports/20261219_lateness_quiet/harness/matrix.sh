#!/bin/sh
# matrix.sh <out> <seconds> <repeats>: base and the pooled snapshots' prototype, the
# report's five configurations, interleaved inside each repeat, serially. After
# step 1's measure_r2.sh: the load average is recorded before and after each run,
# and a run without a RESULT line is marked FAILED. Both trees take api=new.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots
OUT="$1"; SEC="$2"; REP="$3"
: > "$OUT"
one() { # label tree cfg...
  label=$1; tree=$2; shift 2
  echo "LOAD $(sysctl -n vm.loadavg) $label $* rep=$i" >> "$OUT"
  echo "ENV windowserver=$(ps -o pcpu= -p 400 | tr -d ' ') ghostty=$(ps -o pcpu= -p 649 | tr -d ' ') idle_s=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {printf "%d", $NF/1000000000; exit}') $label $* rep=$i" >> "$OUT"
  res=$("$P/probes/harness/rt.sh" "$tree" cells=10240 hz=1000 seconds="$SEC" label="$label" api=new "$@" 2>&1)
  echo "$res" >> "$OUT"
  echo "$res" | grep -q '^RESULT' || echo "FAILED $label $* rep=$i" >> "$OUT"
  echo "LOADAFTER $(sysctl -n vm.loadavg) $label $* rep=$i" >> "$OUT"
}
i=1
while [ $i -le $REP ]; do
  while read -r cfg; do
    [ -z "$cfg" ] && continue
    one base $P/base $cfg
    one wt $P/wt $cfg
  done <<CFG
log=off device=none busy=0.5
log=off device=gui+churn busy=0.8
log=on device=gui busy=0.5
log=small device=gui busy=0.8
log=small device=gui+churn busy=0.8
CFG
  i=$((i+1))
done
