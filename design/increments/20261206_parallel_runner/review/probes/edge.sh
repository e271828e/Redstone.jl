#!/bin/bash
# Edge probes of the driver on probe_tree. Usage: edge.sh <case>
R=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review
T=$R/probe_tree
L=$R/probes/edge_logs; mkdir -p "$L"
TMP=/var/folders/yq/lct12vvx79d_0mwqdwxpw8b40000gn/T
unset JULIA_NUM_THREADS REDSTONE_TEST_WORKERS
FLAGS="-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test"
reset_tree() { rsync -a --delete "$R/tree/test/" "$T/test/"; [ -n "$FIX" ] && cp "$R/probes/fix/runtests.jl" "$T/test/runtests.jl"; true; }
plant() {  # plant <file stem> <code>: first line of test_<stem>
  python3 - "$T/test/test_$1.jl" "$1" "$2" <<'PY'
import sys
p, stem, code = sys.argv[1:]
s = open(p).read(); head = f"function test_{stem}()\n"; assert head in s
open(p, "w").write(s.replace(head, head + "    " + code + "\n", 1))
PY
}
drv() { (cd "$T" && JULIA_LOAD_PATH="@" perl -e 'alarm shift; exec @ARGV' 600 julia +1.13 $FLAGS test/runtests.jl "$@"); }
workers() { pgrep -f -- "--bind-to 127.0.0.1 --worker" | tr '\n' ' '; }
caps() { /bin/ls "$TMP" | grep -c '^jl_'; }
wait_running() { for i in $(seq 300); do grep -q '^Running' "$1" && return 0; sleep 1; done; return 1; }

case $1 in
sigint|sigint_load|sigkill|sigterm)
  reset_tree; c0=$(caps); log=$L/$1${FIX:+_fix}.log
  (cd "$T" && JULIA_LOAD_PATH="@" exec julia +1.13 $FLAGS test/runtests.jl library declare trim) > "$log" 2>&1 &
  D=$!
  if [ "$1" = sigint_load ]; then sleep 15; else sleep 90; fi
  echo "workers before: $(workers); captures open: $(( $(caps) - c0 ))"
  sig=INT; [ "$1" = sigkill ] && sig=KILL; [ "$1" = sigterm ] && sig=TERM
  t0=$(date +%s); kill -$sig $D; wait $D; st=$?; t1=$(date +%s)
  echo "driver exit $st after $((t1 - t0)) s"
  for d in 1 10 30; do sleep $d; echo "+${d}s workers alive: [$(workers)]"; done
  echo "captures left: $(( $(caps) - c0 ))"
  echo "--- log tail"; tail -25 "$log" | cut -c1-200
  ;;
outside)   # an error in the file function outside its testsets, and in a nested testset's setup
  reset_tree; plant declare 'error("planted outside the testsets")'
  drv declare leaves > $L/outside.log 2>&1; echo "exit $?"; grep -nE 'planted|^Redstone:|^Failed|Error During|declare +\|' $L/outside.log | cut -c1-200
  ;;
loadfail)  # a test file that fails at include
  reset_tree; echo 'error("planted at load")' >> "$T/test/test_declare.jl"
  t0=$(date +%s); drv declare leaves > $L/loadfail.log 2>&1; st=$?; echo "exit $st after $(( $(date +%s) - t0 )) s"
  wc -l $L/loadfail.log; grep -c 'planted at load' $L/loadfail.log; tail -5 $L/loadfail.log | cut -c1-200
  sleep 5; echo "workers alive: [$(workers)]"
  ;;
loud)      # a file that prints a great deal, to stdout, stderr and the logger, and leaks a printing task
  reset_tree
  plant declare 'for i in 1:400_000; println("LOUD_OUT ", "x"^100, " ", i); end; for i in 1:1000; println(stderr, "LOUD_ERR ", i); end; @warn "LOUD_WARN"; Threads.@spawn (sleep(3); println("LOUD_LATE"))'
  /usr/bin/time -l bash -c "cd $T && JULIA_LOAD_PATH=@ julia +1.13 $FLAGS test/runtests.jl declare leaves > $L/loud.log 2>&1"  2> $L/loud.time; echo "exit $?"
  grep -E 'maximum resident|real' $L/loud.time; wc -c $L/loud.log
  echo "OUT $(grep -c '^LOUD_OUT' $L/loud.log) ERR $(grep -c '^LOUD_ERR' $L/loud.log) WARN $(grep -c 'LOUD_WARN' $L/loud.log) LATE: $(grep -n 'LOUD_LATE' $L/loud.log)"
  echo "interleaved non-LOUD lines between first and last LOUD_OUT:"; awk '/^LOUD_OUT/{if(!f)f=NR; l=NR} END{print f, l}' $L/loud.log
  grep -nE '^(declare|leaves) +\||^Redstone:|From worker' $L/loud.log | cut -c1-150 | head
  ;;
twice)
  reset_tree; drv declare declare > $L/twice.log 2>&1; echo "exit $?"; grep -E '^Running|^declare +\||^Redstone:' $L/twice.log
  ;;
args)
  reset_tree
  for a in '' 'leavs' '--' 'declare,leaves' ' declare'; do
    t0=$(date +%s); drv "$a" > $L/args.log 2>&1; st=$?
    echo "arg [$a]: exit $st, $(( $(date +%s) - t0 )) s: $(grep -m1 -E 'ERROR|no tests named|^Running' $L/args.log | cut -c1-160)"
  done
  for w in 0 -2 abc; do
    REDSTONE_TEST_WORKERS=$w drv declare > $L/args_w.log 2>&1; st=$?
    echo "WORKERS=$w: exit $st: $(grep -m1 -E 'ERROR|^Running' $L/args_w.log | cut -c1-160)"
  done
  ;;
two)       # two drivers at once in one tree
  reset_tree; c0=$(caps)
  drv declare leaves trim > $L/two_a.log 2>&1 & A=$!
  drv trim leaves declare > $L/two_b.log 2>&1 & B=$!
  wait $A; sa=$?; wait $B; sb=$?
  echo "a exit $sa: $(grep '^Redstone:' $L/two_a.log)"; echo "b exit $sb: $(grep '^Redstone:' $L/two_b.log)"
  echo "captures left: $(( $(caps) - c0 ))"
  ;;
esac
