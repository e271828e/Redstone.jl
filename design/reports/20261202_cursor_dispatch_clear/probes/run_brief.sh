#!/bin/zsh
# run_brief.sh <log> <variant>... : the brief's benchmark, one package copy per
# variant, one process per value of PERTURB.
cd "$(dirname "$0")/.."
log=$1; shift 1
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
done
for p in ${=PERTURBS:-0 1 2 3 5 8}; do
  for v in "$@"; do
    d=bench/pkgs/$v
    PERTURB=$p julia --startup-file=no -t 1 --project=$d/test -L $d/test/repl.jl bench/brief_bench.jl 2>&1 | grep "ns per frame" >> $log
  done
done
echo DONE >> $log
