#!/bin/zsh
# both.sh <probe> <tag> : runs it on the two trees and compares the lines
W=/Users/miguel/.julia/dev/Redstone.jl-worktrees; P=$W/step_loop_probes
for t in old new; do
  T=$W/step_loop; [ $t = old ] && T=$W/step_loop_old
  (cd $T; TREE=$T JULIA_LOAD_PATH="$T/test:@stdlib" julia -t 1 --startup-file=no $P/$1 $P/$2_$t.txt > $P/$2_$t.log 2>&1) &
done; wait
tail -3 $P/$2_old.log $P/$2_new.log | cut -c1-200
paste -d'\n' $P/$2_old.txt $P/$2_new.txt | awk 'NR%2{a=$0;next}{n++; if(a!=$0){d++; if(d<=4){print a; print $0}} if($0 ~ /REFUSED/)r++} END{print n" cases, "d+0" differ, "r+0" refused in the new tree"}' | cut -c1-300
