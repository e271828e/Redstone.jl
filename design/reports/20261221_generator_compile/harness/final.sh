#!/bin/zsh
cd ${0:A:h}
for i in 1 2 3; do for s in small states; do for t in stock bundle builders walkers; do
  echo "$t $(./run.sh $t activation.jl $s 2>&1 | rg '^RESULT')"; done; done; done > out/activation.txt
for t in builders walkers; do cd tree_$t
  JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl build leaves table executor continuous events discrete linearize trim dataplane trace bindings devices conditions precompile diagnostics > ../out/tests_$t.txt 2>&1
  echo "$t exit $?" >> ../out/tests_$t.txt; cd ..; done
sort out/activation.txt; tail -12 out/tests_builders.txt | cut -c1-200; tail -12 out/tests_walkers.txt | cut -c1-200
