# Shared probe header: the suite's names and fixtures, plus generic components.
const WT = get(ENV, "WT", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review")
include(joinpath(WT, "test", "repl.jl"))
using Test
include(joinpath(WT, "test", "utils.jl"))

# A continuous consumer of any `P` at face `q`.
struct PC{P} <: AbstractComponent end
x_init(::PC) = nothing
u_types(::PC{P}) where {P} = (q = P,)
y_types(::PC) = (s = Float64,)
y_feedthrough(::PC, _) = (s = 1.0,)
# A discrete consumer of any `P`.
struct DC{P} <: AbstractComponent end
s_init(::DC) = nothing
u_types(::DC{P}) where {P} = (q = P,)
y_types(::DC) = (s = Float64,)
y_feedthrough(::DC, _) = (s = 1.0,)
# A continuous producer of `P`, its value from `val(P)`.
val(::Type{Pinned{P}}) where {P} = val(P)
val(::Type{NoFeedthrough{P}}) where {P} = val(P)
struct PE{P} <: AbstractComponent end
x_init(::PE) = nothing
y_types(::PE{P}) where {P} = (o = P,)
y_feedthrough(::PE{P}, _) where {P} = (o = val(P),)
# A discrete producer of `P`.
struct DE{P} <: AbstractComponent end
s_init(::DE) = (k = 0.0,)
y_types(::DE{P}) where {P} = (o = P,)
s_update(::DE, (; s)) = s
y_feedthrough(::DE{P}, _) where {P} = (o = val(P),)

pair(a, b) = Group((; a = a, b = b); local_wires = ("a/o" => "b/q",))
two(c1, c2) = Group((; c = c1, d = c2); input_wires = ("in" => ("c/q", "d/q"),))

function show_outcome(label, f)
    print(rpad(label, 60), " => ")
    try
        r = f()
        println("OK ", r isa Redstone.Build ? "built" : repr(r))
    catch err
        if err isa Redstone.DiagnosticError
            ds = err.carried isa AbstractVector ? err.carried : [err.carried]
            if ds === nothing
                println("ERR ", typeof(err), ": ", sprint(showerror, err)[1:min(end, 300)])
            else
                println("REFUSED")
                for d in ds
                    println("    ", typeof(d).name.name, " ",
                            hasproperty(d, :reason) ? d.reason : "", " ",
                            hasproperty(d, :site) ? d.site : "", " path=", repr(path(d)),
                            hasproperty(d, :position) ? " pos=$(repr(d.position))" : "",
                            hasproperty(d, :declared) ? " declared=$(d.declared)" : "")
                end
            end
        else
            println("RAW ", typeof(err), ": ", first(sprint(showerror, err), 400))
        end
    end
end
