#!/bin/bash
# Usage: run_gate.sh <label> <worktree> [driver args...]
# Runs the gate's command in <worktree> under /usr/bin/time -l, with extra env passed through.
# Samples every julia process's RSS and the machine's free+inactive memory every 5 s.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes
label=$1; wt=$2; shift 2
cd "$wt" || exit 2
{
  echo "== $label  $(date '+%F %T')  env: RUNNER_WORKERS=${REDSTONE_TEST_WORKERS:-} THREADS=${REDSTONE_TEST_THREADS:-} ORDER=${REDSTONE_TEST_ORDER:-} FRESH=${REDSTONE_TEST_FRESH:-}"
  echo "load: $(uptime | sed 's/.*load averages: //')"
  echo "other julia: $(ps -axo pid,command | grep '[b]in/julia' | grep -v "$label" | wc -l)"
} > "$P/$label.cond"
( while true; do
    ts=$(date +%s)
    ps -axo pid,ppid,rss,time,command | grep '[b]in/julia' | awk -v t=$ts '{print t, $1, $2, $3, $4}'
    vm_stat | awk -v t=$ts '/Pages free/ {f=$3} /Pages inactive/ {i=$3} /Pages speculative/ {s=$3} END {gsub("\\.","",f); gsub("\\.","",i); gsub("\\.","",s); print t, "MEM", (f+i+s)*16384/2^30, f*16384/2^30}'
    sleep 5
  done ) > "$P/$label.mem" 2>/dev/null &
sampler=$!
/usr/bin/time -l env JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes ${EXTRA_FLAGS:-} --project=test test/runtests.jl "$@" > "$P/$label.log" 2> "$P/$label.err"
status=$?
kill $sampler
echo "exit: $status" >> "$P/$label.cond"
echo "load after: $(uptime | sed 's/.*load averages: //')" >> "$P/$label.cond"
