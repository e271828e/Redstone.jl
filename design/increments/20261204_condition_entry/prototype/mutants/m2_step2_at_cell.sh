# M2: step 2 converts a constant at the cell's type `P`, not the declared `D`.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/conditions.jl
case $1 in
apply)  perl -pi -e 's/_carries\(V, ForwardDiff\.Dual\) \? P : D$/_carries(V, ForwardDiff.Dual) ? P : P/' $f ;;
revert) perl -pi -e 's/_carries\(V, ForwardDiff\.Dual\) \? P : P$/_carries(V, ForwardDiff.Dual) ? P : D/' $f ;;
esac
rg -n 'ForwardDiff.Dual\) \?' $f
