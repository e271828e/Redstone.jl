#!/bin/bash
# Pins the driver's behaviours. Usage: driver_checks.sh [mutant.patch]
# Works on a scratch copy of the worktree (fixed path, so Redstone's cache stays valid); test/ is restored from
# the worktree before each check, the optional mutant applied, then one fault planted. Each driver run is bounded.
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/tree
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_review/probes
S=$P/scratch_tree
MUTANT=${1:-}
TMO=420
LOGS=$P/mutants/logs/$(basename "${MUTANT:-none}" .patch); mkdir -p "$LOGS"
unset JULIA_NUM_THREADS REDSTONE_TEST_WORKERS
FLAGS="-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test"

mkdir -p "$S"
rsync -a "$WT/Project.toml" "$WT/Manifest.toml" "$S/"
rsync -a --delete "$WT/src/" "$S/src/"; rsync -a --delete "$WT/ext/" "$S/ext/"

restore() {
  rsync -a --delete "$WT/test/" "$S/test/"
  if [ -n "$MUTANT" ]; then
    patch -s -p1 -d "$S" < "$MUTANT" || { echo "PATCH FAILED $MUTANT"; exit 3; }
  fi
}
plant() {  # plant <code>: inserted as the first line of test_declare
  python3 - "$S/test/test_declare.jl" "$1" <<'PY'
import sys
p, code = sys.argv[1], sys.argv[2]
s = open(p).read()
head = "function test_declare()\n"
assert head in s
open(p, "w").write(s.replace(head, head + "    " + code + "\n", 1))
PY
}
run_driver() {  # run_driver <log> <files...>; prints the exit status (142 = timed out)
  local log=$1; shift
  (cd "$S" && JULIA_LOAD_PATH="@" perl -e 'alarm shift; exec @ARGV' $TMO julia $FLAGS test/runtests.jl "$@" > "$log" 2>&1)
  echo $?
}
total_line() { grep -E '^Redstone: ' "$1"; }
verdict() { if [ "$2" = 1 ]; then echo "PASS $1"; else echo "FAIL $1 ($3)"; fi; }

# 1. a planted failure
restore; plant '@test false'
st=$(run_driver "$LOGS/fail.log" declare)
t=$(total_line "$LOGS/fail.log")
ok=0; [[ $st == 1 ]] && grep -qx 'Failed: declare' "$LOGS/fail.log" && [[ $t =~ ([0-9]+)\ assertions,\ ([0-9]+)\ passed,\ 1\ failed,\ 0\ errored ]] \
  && (( ${BASH_REMATCH[1]} == ${BASH_REMATCH[2]} + 1 )) && ok=1
verdict "failure: exit 1, 'Failed: declare', 1 failed in the total" $ok "status $st; $t"

# 2. a worker killed mid-file, one worker so the rest needs a replacement
restore; plant 'ccall(:_exit, Cvoid, (Cint,), 3)'
st=$(REDSTONE_TEST_WORKERS=1 run_driver "$LOGS/crash.log" declare leaves)
t=$(total_line "$LOGS/crash.log")
ok=0; [[ $st == 1 ]] && grep -qx 'Failed: declare' "$LOGS/crash.log" && grep -qE '^leaves +\|' "$LOGS/crash.log" \
  && [[ $t =~ 0\ failed,\ 1\ errored ]] && ok=1
verdict "crash: one error naming declare, leaves still runs, exit 1, no hang" $ok "status $st; $t"

# 3. a misspelled name
restore
start=$(date +%s); st=$(run_driver "$LOGS/name.log" leavs); dt=$(( $(date +%s) - start ))
ok=0; [[ $st != 0 && $st != 142 ]] && ! grep -q '^Running' "$LOGS/name.log" && grep -q 'no tests named leavs' "$LOGS/name.log" && ok=1
verdict "misspelled name: refused before any worker starts, exit nonzero (${dt} s)" $ok "status $st"

# 4 and 5. flags from inside a worker, and a clean two-file run
restore
REPORT='o = Base.JLOptions(); println("WORKER_FLAGS ", join((o.check_bounds, o.depwarn, o.warn_overwrite, o.startupfile, Threads.nthreads(:default), Threads.nthreads(:interactive), LinearAlgebra.BLAS.get_num_threads(), join(LOAD_PATH, ":"), Base.active_project()), " "))'
plant "$REPORT"
expected=$(cd "$S" && JULIA_LOAD_PATH="@" julia $FLAGS -e "using LinearAlgebra; $REPORT" 2>&1 | grep '^WORKER_FLAGS')
st=$(run_driver "$LOGS/clean.log" declare leaves)
got=$(grep '^ *WORKER_FLAGS' "$LOGS/clean.log" | sed 's/^ *//')
ok=0; [[ -n $expected && $got == "$expected" ]] && ok=1
verdict "flags: worker's flags, threads, BLAS, load path, project match the driver's" $ok "driver [$expected] worker [$got]"
t=$(total_line "$LOGS/clean.log")
sum=$(grep -E '^(declare|leaves) +\| +[0-9]+' "$LOGS/clean.log" | awk -F'|' '{split($2, a, " "); s += a[1]} END {print s+0}')
n=$(grep -cE '^(declare|leaves) +\|' "$LOGS/clean.log")
ok=0; [[ $st == 0 && $n == 2 ]] && grep -q '^Running 2 files on 2 workers' "$LOGS/clean.log" \
  && [[ $t =~ ([0-9]+)\ assertions,\ ([0-9]+)\ passed,\ 0\ failed,\ 0\ errored ]] && (( ${BASH_REMATCH[1]} == sum && sum > 0 )) && ok=1
verdict "clean: exit 0, 2 workers for 2 files, total equal to the files' sum ($sum)" $ok "status $st; $n summaries; $t"

# 6. added by the cold review: the override, the given order, a second thread layout, stderr captured, no capture left
restore
TMPD=$(julia --startup-file=no -e 'print(tempdir())')
FLAGS6="--threads=2,0 --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test"
plant "$REPORT; println(stderr, \"PLANTED_ERR\")"
expected6=$(cd "$S" && JULIA_LOAD_PATH="@" julia $FLAGS6 -e "using LinearAlgebra; $REPORT" 2>&1 | grep '^WORKER_FLAGS')
c0=$(/bin/ls "$TMPD" | grep -c '^jl_')
st=$(cd "$S" && JULIA_LOAD_PATH="@" REDSTONE_TEST_WORKERS=1 perl -e 'alarm shift; exec @ARGV' $TMO julia $FLAGS6 test/runtests.jl declare leaves > "$LOGS/order.log" 2>&1; echo $?)
c1=$(/bin/ls "$TMPD" | grep -c '^jl_')
got6=$(grep '^ *WORKER_FLAGS' "$LOGS/order.log" | sed 's/^ *//')
firstfile=$(grep -m1 -oE '^(declare|leaves) +\|' "$LOGS/order.log" | awk '{print $1}')
ok=0; [[ $st == 0 ]] && grep -q '^Running 2 files on 1 workers' "$LOGS/order.log" && [[ $firstfile == declare ]] \
  && [[ -n $expected6 && $got6 == "$expected6" ]] && grep -qx 'PLANTED_ERR' "$LOGS/order.log" && [[ $c0 == $c1 ]] && ok=1
verdict "order: override to 1 worker, given order, flags at 2,0, stderr captured, no capture left" $ok "status $st; first $firstfile; driver [$expected6] worker [$got6]; captures $c0 -> $c1"
