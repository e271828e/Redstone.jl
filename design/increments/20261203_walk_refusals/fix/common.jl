# Shared probe header: the suite's names and fixtures, plus generic components.
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix"
include(joinpath(WT, "test", "repl.jl"))
using Test
include(joinpath(WT, "test", "utils.jl"))

struct PC{P} <: AbstractComponent end
x_init(::PC) = nothing
u_types(::PC{P}) where {P} = (q = P,)
y_types(::PC) = (s = Float64,)
y_feedthrough(::PC, _) = (s = 1.0,)
struct DC{P} <: AbstractComponent end
s_init(::DC) = nothing
u_types(::DC{P}) where {P} = (q = P,)
y_types(::DC) = (s = Float64,)
y_feedthrough(::DC, _) = (s = 1.0,)
val(::Type{Pinned{P}}) where {P} = val(P)
struct PE{P} <: AbstractComponent end
x_init(::PE) = nothing
y_types(::PE{P}) where {P} = (o = P,)
y_feedthrough(::PE{P}, _) where {P} = (o = val(P),)
struct DE{P} <: AbstractComponent end
s_init(::DE) = (k = 0.0,)
y_types(::DE{P}) where {P} = (o = P,)
s_update(::DE, (; s)) = s
y_feedthrough(::DE{P}, _) where {P} = (o = val(P),)
pair(a, b) = Group((; a = a, b = b); local_wires = ("a/o" => "b/q",))

function outcome(f)
    try
        r = f()
        return r isa Redstone.Build ? "OK" : "OK " * repr(r)
    catch err
        if err isa Redstone.DiagnosticError
            ds = err.carried isa AbstractVector ? err.carried : [err.carried]
            return join(("$(nameof(typeof(d)))" *
                         (hasproperty(d, :reason) ? " :$(d.reason)" : "") *
                         (hasproperty(d, :site) ? "@$(d.site)" : "") *
                         (hasproperty(d, :position) && d.position !== nothing ? " pos=$(repr(d.position))" : "")
                         for d in ds), "; ")
        end
        return "RAW $(typeof(err)): " * first(replace(sprint(showerror, err), '\n' => ' '), 160)
    end
end
