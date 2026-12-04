# M4: the specialized path bakes step 1 for every root input and state field,
# whatever step resolution took.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/conditions.jl
case $1 in
apply)  perl -pi -e 's/Authored\{entry\.position,survivor\.target\}\(entry\)/Authored{entry.position,nothing}(entry)/g' $f ;;
revert) perl -pi -e 's/Authored\{entry\.position,nothing\}\(entry\)/Authored{entry.position,survivor.target}(entry)/g' $f ;;
esac
rg -n 'Authored\{entry.position' $f
