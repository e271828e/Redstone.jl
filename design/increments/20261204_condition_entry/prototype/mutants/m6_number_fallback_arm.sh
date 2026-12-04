# M6: `_converted`'s catch reads a `MethodError` of `L(v)`, Base's number
# fallback, as `:unconvertible`.
f=/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry/src/conditions.jl
case $1 in
apply)  perl -0pi -e 's/(            return \(false, nothing\)\n)(        _passes_frame\(err\) && rethrow\(\)\n        throw\(_conversion_framing\(err, L, entry)/$1        err isa MethodError && err.f === L && err.args === (entry.value,) && return (false, nothing)  # M6\n$2/' $f ;;
revert) perl -ni -e 'print unless /# M6$/' $f ;;
esac
rg -n -B2 '_passes_frame\(err\) && rethrow\(\)$' $f | head -8
