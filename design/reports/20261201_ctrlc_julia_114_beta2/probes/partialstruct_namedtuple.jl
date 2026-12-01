# Plain Julia: a field read of a NamedTuple whose names inference does not know,
# built from a tuple it knows in part, is inferred `Union{}` on 1.14.0-beta2.
#   julia --startup-file=no [--check-bounds=yes] partialstruct_namedtuple.jl [run]
using InteractiveUtils

# `opaque` hides the names from inference, as a `Symbol(:d, i)` does.
@noinline opaque(x) = Base.inferencebarrier(x)::Tuple{Symbol,Symbol}

function a()                       # the second field is a constant
    names = opaque((:d1, :d2))
    s = NamedTuple{names}((rand(), 1.0))
    s.d1
end
function b()                       # nothing constant
    names = opaque((:d1, :d2))
    s = NamedTuple{names}((rand(), rand()))
    s.d1
end
function c()                       # through a `Val`, as Redstone's `_seeded` does
    k = Val(opaque((:d1, :d2)))
    s = mk(k, rand())
    s.d1
end
mk(::Val{names}, x) where {names} = NamedTuple{names}((x, 1.0))

println("VERSION ", VERSION, " check-bounds ", Base.JLOptions().check_bounds)
for f in (a, b, c)
    println(rpad(string(f, "()"), 5), " inferred return type: ", only(Base.return_types(f, ())))
end
if "run" in ARGS
    for f in (b, a, c)
        println(stderr, "calling ", f, "()"); println(stderr, "  returned ", f())
    end
end
