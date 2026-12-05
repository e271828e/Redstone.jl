# Shared header for the cold review's probes. Include inside a module under Main:
#   module Pn; include(".../common.jl"); ...; end
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review"
include(joinpath(WT, "test/repl.jl"))
using Test
include(joinpath(WT, "test/utils.jl"))
import Redstone: _carries, _conversion_target, _converted, _accepts, leaf_types, Authored,
    _conversion_framing, _seeded_into_pinned
using BenchmarkTools

# Fixtures (top level), renamed from the suite's so the probe owns its own.
struct RPose{T}
    v::SVector{3,T}
    m::SMatrix{2,2,T,4}
end
probe_value(::Type{RPose{T}}) where {T} = RPose(zero(SVector{3,T}), zero(SMatrix{2,2,T,4}))

struct RStrict{T} <: FieldVector{2,T}
    a::T
    b::T
    RStrict{T}(a::T, b::T) where {T} = new{T}(a, b)
end
probe_value(::Type{RStrict{Float64}}) = RStrict{Float64}(1.0, 0.0)

struct RHeld{V,X} <: AbstractComponent
    v::V
    x::X
end
x_init(c::RHeld) = (p = c.x,)
m_init(c::RHeld) = (q = c.v,)
u_types(::RHeld{V}) where {V} = (k = V,)
y_types(::RHeld) = (y = Float64,)
y_state(::RHeld, _) = (y = 1.0,)
x_deriv(::RHeld, (; x)) = (p = x.p,)
struct RStore{V} <: AbstractComponent
    v::V
end
s_init(c::RStore) = (p = c.v,)
y_types(::RStore) = (y = Float64,)
y_state(::RStore, _) = (y = 1.0,)
s_update(::RStore, (; s)) = (p = s.p,)

# m and s only, for field types a root input / state cannot hold
struct RMOnly{V} <: AbstractComponent
    v::V
end
m_init(c::RMOnly) = (q = c.v,)
s_init(c::RMOnly) = (p = c.v,)
y_types(::RMOnly) = (y = Float64,)
y_state(::RMOnly, _) = (y = 1.0,)
s_update(::RMOnly, (; s)) = (p = s.p,)

rworld(v, x = SVector(0.0, 0.0)) =
    Group((; c = RHeld(v, x), d = RStore(v)); input_wires = ("in" => "c/k",))
rhomes(v, x = v) = (u = set(u = (in = v,)), x = at("c", set(x = (p = x,))),
                    m = at("c", set(m = (q = v,))), s = at("d", set(s = (p = v,))))
rhome(model::Model{T}, home::Symbol) where {T} =
    home === :u ? gather_reads(Redstone._compile_reads(reads(k = get_input_face(:in)), model.deployment.build, T),
                               model.exec).k :
    home === :x ? _pf(state(model, "c")) : home === :m ? modes(model, "c").q : _pf(state(model, "d"))

# Apply one tree both ways at activation T on fresh models; return per way either
# the landed value or the error.
function rboth(world, tree, ::Type{T}, home) where {T}
    map((:dynamic, :specialized)) do way
        try
            model = Model(world, T; Δt_frame = 1//10, Δt_base = 1//10)
            b = model.deployment.build
            way === :dynamic ? apply!(model.exec, resolve_condition(tree, b, T)) :
                               apply!(model.exec, compile_plan(tree, b, T), tree)
            rhome(model, home)
        catch err
            err
        end
    end
end

describe(x) = x isa Exception ? describe_err(x) : replace(string(typeof(x), " ", x), "ForwardDiff.Dual{Nothing, Float64, 8}" => "D8", "StaticArraysCore." => "", "Main.P3." => "")
function describe_err(err)
    if err isa DiagnosticError
        ds = applicable(diagnostics, err) ? diagnostics(err) : [diagnostic(err)]
        join(["$(nameof(typeof(d)))" * (d isa ConditionResolution ? "(:$(d.reason), declared=$(d.declared))" :
               d isa UserCodeFraming ? "(fn=$(d.fn), store=$(d.store), field=$(d.field), face=$(d.face), inner=$(d.inner), cause=$(typeof(d.cause)))" : "")
              for d in ds], "; ")
    else
        "RAW $(typeof(err)): " * first(sprint(showerror, err), 200)
    end
end
same(r) = r[1] isa Exception ? (r[2] isa Exception && describe(r[1]) == describe(r[2])) : r[1] === r[2]
function report(label, r)
    println(rpad(label, 60), same(r) ? " AGREE " : " DIFFER ", describe(r[1]),
            same(r) ? "" : "  ||  " * describe(r[2]))
end
_pf(s) = s isa NamedTuple ? s.p : s
