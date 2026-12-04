# W2: the clause's test drops "the type does not hold", firing on any `Dual`.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/diagnostics.jl
case $1 in
apply)  perl -pi -e 's/any\(a -> a isa ForwardDiff\.Dual && !\(typeof\(a\) in held\), d\.cause\.args\)/any(a -> a isa ForwardDiff.Dual, d.cause.args)/' $f ;;
revert) perl -pi -e 's/any\(a -> a isa ForwardDiff\.Dual, d\.cause\.args\)/any(a -> a isa ForwardDiff.Dual \&\& !(typeof(a) in held), d.cause.args)/' $f ;;
esac
rg -n 'a isa ForwardDiff.Dual' $f
