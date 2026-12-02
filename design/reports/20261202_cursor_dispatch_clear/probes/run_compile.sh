#!/bin/zsh
# run_compile.sh <repeats> <log> <variant>... : one fresh process per variant, model and repeat.
cd "$(dirname "$0")/.."
reps=$1; log=$2; shift 2
: > $log
for v in "$@"; do
  d=bench/pkgs/$v
  if [ ! -d $d ]; then
    mkdir -p $d/test
    cp Project.toml Manifest.toml $d/
    cp -R ext $d/ext
    cp test/Project.toml test/repl.jl test/imports.jl test/fixtures.jl $d/test/
  fi
  rm -rf $d/src && cp -R bench/variants/$v/src $d/src
  # precompile outside the timed runs
  julia --startup-file=no -t 1 --project=$d/test -e 'using Redstone' > /dev/null 2>&1
done
for r in $(seq 1 $reps); do
  for m in chain forty rotors delay reset; do
    for v in "$@"; do
      d=bench/pkgs/$v
      MODEL=$m julia --startup-file=no -t 1 --project=$d/test -L $d/test/repl.jl bench/compile_bench.jl 2>&1 | grep "^COMPILE" >> $log
    done
  done
done
echo DONE >> $log
