#!/bin/zsh
# ladder.sh <repeats> <scenario,...> <tree> ... : the trees interleaved, one repeat each round, so drift hits all alike
cd "$(dirname "$0")"; n=$1; sc=(${(s:,:)2}); shift 2; mkdir -p results/ladder
for i in $(seq $n); do for t in $@; do python3 run.py trees/$t results/ladder/$t.$i.txt 1 $sc > results/ladder/$t.$i.log 2>&1; done; done
