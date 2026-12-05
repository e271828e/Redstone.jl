# The default operating point with `_embed` gone. (a) For each root input kind,
# scatter_cell! of the nominal value into the D8 cell lands === what _embed made.
# (b) a whole default linearize per kind, printed for a diff against the parent.
module P5
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
import Redstone: _embed, _port_type, activation
@enum OGear ogup = 1 ogdown = 2
struct OPair{T} <: FieldVector{2,T}
    a::T
    b::T
    OPair{T}(a::T, b::T) where {T} = new{T}(a, b)
end
probe_value(::Type{OPair{Float64}}) = OPair{Float64}(1.0, 0.0)
struct OMixed{T}
    w::T
    on::Bool
    g::OGear
    n::Int
end
probe_value(::Type{OMixed{T}}) where {T} = OMixed(zero(T), false, ogup, 0)
struct OHandle
    data::Vector{Float64}
end
probe_value(::Type{OHandle}) = OHandle([1.0])
lsum(x::Real) = Float64(0) + x
lsum(::Enum) = 0.0
lsum(::Union{Vector,OHandle}) = 0.0
lsum(x) = sum((lsum(getfield(x, i)) for i in 1:nfields(x)); init = 0.0)
# continuous consumer: ẋ = −x + Σ leaves of k
struct OCons{P} <: AbstractComponent end
u_types(::OCons{P}) where {P} = (k = P,)
x_init(::OCons) = (x = 1.0,)
y_types(::OCons) = (y = Float64,)
y_state(::OCons, (; x)) = (y = x.x,)
x_deriv(::OCons, (; x, u)) = (x = -x.x + lsum(u.k),)
# pinned consumer
struct OPin{P} <: AbstractComponent end
u_types(::OPin{P}) where {P} = (k = Pinned{P},)
x_init(::OPin) = (x = 1.0,)
y_types(::OPin) = (y = Float64,)
y_state(::OPin, (; x)) = (y = x.x,)
x_deriv(::OPin, (; x, u)) = (x = -x.x + lsum(u.k),)
# discrete consumer of the same root input, beside a continuous one
struct ODisc{P} <: AbstractComponent end
u_types(::ODisc{P}) where {P} = (k = P,)
s_init(::ODisc) = (n = 0.0,)
y_types(::ODisc) = (y = Float64,)
y_state(::ODisc, (; s)) = (y = s.n,)
s_update(::ODisc, (; s, u)) = (n = lsum(u.k),)

opkinds = Any[
    ("Float64", 0.25),
    ("SVector", SVector(0.5, 0.25)),
    ("FieldVector strict", OPair{Float64}(0.5, 0.25)),
    ("plain struct RPose", RPose(SVector(0.1, 0.2, 0.3), SMatrix{2,2}(1.0, 2.0, 3.0, 4.0))),
    ("Tuple", (0.5, 0.25)),
    ("NamedTuple", (a = 0.5, b = 0.25)),
    ("SMatrix", SMatrix{2,2}(1.0, 2.0, 3.0, 4.0)),
    ("mixed Bool/enum/Int", OMixed(0.5, true, ogdown, 3)),
    ("Bool", true),
    ("Int", 3),
    ("opaque handle", OHandle([1.0, 2.0])),
]
for (label, v) in opkinds
    P = typeof(v)
    for (wlabel, world) in (("cont", Group((; c = OCons{P}()); input_wires = ("in" => "c/k",))),
                            ("pinned", Group((; c = OPin{P}()); input_wires = ("in" => "c/k",))),
                            ("cont+disc", Group((; c = OCons{P}(), d = ODisc{P}()); input_wires = ("in" => ("c/k", "d/k")))))
        r = try
            sim = Simulation(world; Δt_frame = 1//10, Δt_base = 1//10)
            init!(sim, set(u = (in = v,)))
            m = Model(world, D8; Δt_frame = 1//10, Δt_base = 1//10)
            addr = m.exec.act.layout.addr[("", :in)]
            scatter_cell!(m.exec.store, addr, v)
            got = gather_cell(m.exec.store, addr)
            want = _embed(_port_type(addr), v, D8)
            lin = linearize(sim, taps(x = (x = get_state("c", :x),)))
            "cell=$(_port_type(addr) === typeof(got)) scatter===embed: $(got === want)  ẋ₀=$(lin.ẋ₀) A=$(lin.A)"
        catch err
            "THROWS " * first(sprint(showerror, err), 300)
        end
        println(rpad("$label [$wlabel]", 34), " ", r)
    end
end
end
