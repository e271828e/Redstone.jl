# M3: step 3 converts a value that carries a `Dual` at the declared `D`, not the cell's `P`.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/conditions.jl
case $1 in
apply)  perl -pi -e 's/_carries\(V, ForwardDiff\.Dual\) \? P : D$/_carries(V, ForwardDiff.Dual) ? D : D/' $f ;;
revert) perl -pi -e 's/_carries\(V, ForwardDiff\.Dual\) \? D : D$/_carries(V, ForwardDiff.Dual) ? P : D/' $f ;;
esac
rg -n 'ForwardDiff.Dual\) \?' $f
