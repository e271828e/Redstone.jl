#!/bin/sh
# measure_r2.sh <out> <seconds> <repeats>: base and the run log, decision 9's five
# configurations and the log-off gui rows figure 4 compares against, interleaved,
# serially, then the paced promotion figure on the run log. The load average is
# recorded before and after each run, and a run without a RESULT line is marked FAILED.
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/run_log
OUT="$1"; SEC="$2"; REP="$3"
: > "$OUT"
one() { # label tree api cfg...
  label=$1; tree=$2; api=$3; shift 3
  echo "LOAD $(sysctl -n vm.loadavg) $label $* rep=$i" >> "$OUT"
  res=$("$R/probes/harness/rt.sh" "$tree" cells=10240 hz=1000 seconds="$SEC" label="$label" api="$api" "$@" 2>&1)
  echo "$res" >> "$OUT"
  echo "$res" | grep -q '^RESULT' || echo "FAILED $label $* rep=$i" >> "$OUT"
  echo "LOADAFTER $(sysctl -n vm.loadavg) $label $* rep=$i" >> "$OUT"
}
i=1
while [ $i -le $REP ]; do
  while read -r cfg; do
    [ -z "$cfg" ] && continue
    one base $R/wt_base old $cfg
    one runlog $R/wt new $cfg
  done <<CFG
log=off device=none busy=0.5
log=off device=gui+churn busy=0.8
log=on device=gui busy=0.5
log=off device=gui busy=0.5
log=small device=gui busy=0.8
log=off device=gui busy=0.8
log=small device=gui+churn busy=0.8
CFG
  one promotion $R/wt new log=on device=noisy busy=0.5
  one promotion $R/wt new log=on device=noisy busy=0.5 init:log_status=false
  i=$((i+1))
done
