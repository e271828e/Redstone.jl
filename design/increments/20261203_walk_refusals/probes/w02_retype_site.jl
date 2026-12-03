# Where change 3's test sits: what a test that leaves alone a type the
# mutability test refuses meets, at the entry and in `retype`'s recursion.
# Change 2 is simulated in every variant: the static-array arm of the
# mutability test reads the array's storage.
module W02
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: retype, retype_entry, mutable_position, _mutable_position, ProbeDual, Marker,
    _retype_parameter, message

println("what the full mutability test meets inside the recursion:")
for p in (Tuple{2}, Tuple{2,2})
    print("  mutable_position($p) = ")
    try
        println(mutable_position(p))
    catch err
        println("throws ", typeof(err), ": ", first(sprint(showerror, err), 120))
    end
end
print("  fieldtypes(StaticVector{3,Float64}), an abstract static array: ")
try
    println(fieldtypes(StaticVector{3,Float64}))
catch err
    println("throws ", typeof(err))
end

const SZ = SizedVector{2,Float64,Vector{Float64}}
struct Src{P} <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src{P}) where {P} = (o = P,)
y_feedthrough(::Src{P}, _) where {P} = (o = zero(P),)
struct Snk{P} <: AbstractComponent end
x_init(::Snk) = nothing
u_types(::Snk{P}) where {P} = (q = P,)
y_types(::Snk) = (s = Float64,)
y_feedthrough(::Snk, _) = (s = 1.0,)
chain(P) = Group((; a = Src{P}(), b = Snk{P}()); local_wires = ("a/o" => "b/q",))

function outcome(model)
    try
        build(model; activations = (Float64, ProbeDual))
        "builds at both"
    catch err
        err isa DiagnosticError || return "raw " * string(typeof(err)) * ": " *
                                          first(sprint(showerror, err), 110)
        join(("$(nameof(typeof(d))) $(hasproperty(d, :reason) ? d.reason : "")" *
              "$(hasproperty(d, :position) ? " at " * repr(d.position) : "")" for d in diagnostics(err)), "; ")
    end
end

const CASES = [
    ("SZ at a root input", () -> fed(Snk{SZ}(), :q)),
    ("Pinned{SZ} at a root input", () -> fed(Snk{Pinned{SZ}}(), :q)),
    ("SZ on a wired port", () -> chain(SZ)),
    ("SVector{2,SZ} on a wired port", () -> chain(SVector{2,SZ})),
]

# Change 2, the storage read, in every variant.
@eval Redstone function _mutable_position(::Type{P}, prefix) where {P}
    P === Symbol && return nothing
    ismutabletype(P) && return (prefix, P)
    P <: Real && return nothing
    if P <: StaticArray
        any(ismutabletype, fieldtypes(P)) && return (prefix, P)
        return _mutable_position(eltype(P), string(prefix, "[", join(ones(Int, ndims(P)), ","), "]"))
    end
    _opaque(P) && return nothing
    for (name, field_type) in zip(fieldnames(P), fieldtypes(P))
        position = _mutable_position(
            field_type, isempty(prefix) ? string(name) : string(prefix, ".", name))
        position === nothing || return position
    end
    nothing
end

function run_cases(label)
    println("\n=== ", label)
    print("  retype(ProbeDual, SZ): ")
    try println(Base.invokelatest(retype, ProbeDual, SZ)) catch err; println("throws ", typeof(err)) end
    for (name, model) in CASES
        println("  ", rpad(name, 32), Base.invokelatest(outcome, model()))
    end
end

run_cases("tip, with change 2 alone")

# (A) The full mutability test at the entry, in `retype_entry`.
@eval Redstone retype_entry(::Type{T}, ::Type{P}) where {T,P} =
    mutable_position(P) === nothing ? retype(T, P) : P
run_cases("(A) mutable_position at the entry, in retype_entry")
@eval Redstone retype_entry(::Type{T}, ::Type{P}) where {T,P} = retype(T, P)

# (C) The full mutability test at every node of the recursion.
@eval Redstone function retype(::Type{T}, ::Type{P}) where {T,P}
    P === T && return P
    P isa DataType && !isempty(P.parameters) && mutable_position(P) === nothing || return P
    P.name.wrapper{(_retype_parameter(T, p) for p in P.parameters)...}
end
run_cases("(C) mutable_position at every node of retype's recursion")

# (B) The storage read at every node of the recursion, beside `ismutabletype`.
@eval Redstone function retype(::Type{T}, ::Type{P}) where {T,P}
    P === T && return P
    P isa DataType && !isempty(P.parameters) && !ismutabletype(P) &&
        !(P <: StaticArray && isconcretetype(P) && any(ismutabletype, fieldtypes(P))) || return P
    P.name.wrapper{(_retype_parameter(T, p) for p in P.parameters)...}
end
run_cases("(B) the storage read at every node of retype's recursion")
end
