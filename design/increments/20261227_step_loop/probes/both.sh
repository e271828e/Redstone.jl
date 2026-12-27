#!/bin/zsh
# Runs bits_run.jl on this tree and on OLD, a worktree at 5b2d27b6, and compares the lines, which
# it leaves in <prefix>_old.txt and <prefix>_new.txt. MULTIPLE=1 takes the second kind of case.
#   OLD=<worktree> CASES=4000 SEED=7 zsh both.sh <prefix>
P=${0:A:h}; NEW=$(git -C $P rev-parse --show-toplevel); OUT=${1:A}
for t in old new; do
  T=$NEW; [ $t = old ] && T=${OLD:A}
  (cd $T; TREE=$T JULIA_LOAD_PATH="$T/test:@stdlib" julia -t 1 --startup-file=no $P/bits_run.jl ${OUT}_$t.txt > ${OUT}_$t.log 2>&1) &
done; wait
tail -3 ${OUT}_old.log ${OUT}_new.log | cut -c1-200
paste -d'\n' ${OUT}_old.txt ${OUT}_new.txt | awk 'NR%2{a=$0;next}{n++; if(a!=$0){d++; if(d<=4){print a; print $0}} if($0 ~ /REFUSED/)r++} END{print n" cases, "d+0" differ, "r+0" refused in the new tree"}' | cut -c1-300
