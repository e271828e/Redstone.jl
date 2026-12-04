# W3: the held branch's sentence back to the old wording, which named the activation.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/diagnostics.jl
case $1 in
apply)  perl -pi -e 's/another tag or width than this type holds"/another tag or width than the activation\x27s"/' $f ;;
revert) perl -pi -e 's/another tag or width than the activation\x27s"/another tag or width than this type holds"/' $f ;;
esac
rg -n 'another tag or width' $f
