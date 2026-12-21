#!/bin/zsh
# The end-to-end matrix, interleaved: out/matrix.txt holds one line per process.
cd ${0:A:h}
for i in 1 2 3 4 5; do for s in small repeated distinct states structs; do for t in stock bundle builders walkers; do
  echo "$t $(./run.sh $t one_frame.jl $s stock 2>&1 | rg '^RESULT' | cut -c1-200)"
done; done; done > out/matrix.txt
for i in 1 2 3 4; do for s in states structs; do for v in swap_control swap_bundle swap_builders; do
  echo "$v $(./run.sh stock one_frame.jl $s $v.jl 2>&1 | rg '^RESULT' | cut -c1-200)"
done; done; done > out/matrix_swap.txt
