# W1: the clause's branch inverted, each case taking the other's sentence.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/diagnostics.jl
case $1 in
apply)  perl -pi -e 's/^        any\(L -> L <: ForwardDiff\.Dual, held\) \?$/        !any(L -> L <: ForwardDiff.Dual, held) ?/' $f ;;
revert) perl -pi -e 's/^        !any\(L -> L <: ForwardDiff\.Dual, held\) \?$/        any(L -> L <: ForwardDiff.Dual, held) ?/' $f ;;
esac
rg -n 'L <: ForwardDiff.Dual, held' $f
