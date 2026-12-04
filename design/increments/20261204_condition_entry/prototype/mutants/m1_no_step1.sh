# M1: step 1 gone, every value the store could lift goes through `convert`.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/conditions.jl
case $1 in
apply)  perl -pi -e 's/    _accepts\(P, V, T\) \? nothing : _carries/    false ? nothing : _carries/' $f ;;
revert) perl -pi -e 's/    false \? nothing : _carries/    _accepts(P, V, T) ? nothing : _carries/' $f ;;
esac
rg -n 'nothing : _carries' $f
