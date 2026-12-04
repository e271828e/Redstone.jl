# M5: `_converted`'s catch reads an `InexactError` as `:unconvertible`.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/conditions.jl
case $1 in
apply)  perl -0pi -e 's/(            return \(false, nothing\)\n)(        _passes_frame\(err\) && rethrow\(\)\n        throw\(_conversion_framing\(err, L, entry)/$1        err isa InexactError && return (false, nothing)  # M5\n$2/' $f ;;
revert) perl -ni -e 'print unless /# M5$/' $f ;;
esac
rg -n -B2 '_passes_frame\(err\) && rethrow\(\)$' $f | head -8
