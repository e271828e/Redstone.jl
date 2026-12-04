# Step 1: what a constructor does at a read of a value nobody built whole.
# Run from the worktree root with `julia --project=test`. The probe loads the
# worktree's own `test/repl.jl` and `test/utils.jl`.
module S01
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))

println("commit: ", readchomp(`git -C $WT rev-parse --short HEAD`),
        "  dirty: ", !isempty(readchomp(`git -C $WT status --porcelain src`)))

# --- the struct kinds -----------------------------------------------------------
# A normalizing quaternion and a validating positive scalar, as structs; the same
# two as `FieldVector`s, a static array that is a struct of its own.
struct NQ{T}
    w::T; x::T; y::T; z::T
    function NQ{T}(w, x, y, z) where {T}
        m = sqrt(w^2 + x^2 + y^2 + z^2)
        new{T}(w / m, x / m, y / m, z / m)
    end
end
NQ(w::T, x::T, y::T, z::T) where {T} = NQ{T}(w, x, y, z)
struct VP{T}
    v::T
    VP{T}(v) where {T} = v > 0 ? new{T}(v) : throw(ArgumentError("VP takes a positive value, got $v"))
end
VP(v::T) where {T} = VP{T}(v)
struct NV{T} <: FieldVector{3,T}
    a::T; b::T; c::T
    function NV{T}(a, b, c) where {T}
        m = sqrt(a^2 + b^2 + c^2)
        new{T}(a / m, b / m, c / m)
    end
end
NV(a::T, b::T, c::T) where {T} = NV{T}(a, b, c)
StaticArrays.similar_type(::Type{<:NV}, ::Type{T}, ::Size{(3,)}) where {T} = NV{T}
struct VV{T} <: FieldVector{3,T}
    a::T; b::T; c::T
    VV{T}(a, b, c) where {T} = a > 0 ? new{T}(a, b, c) : throw(ArgumentError("VV takes a > 0, got $a"))
end
VV(a::T, b::T, c::T) where {T} = VV{T}(a, b, c)
StaticArrays.similar_type(::Type{<:VV}, ::Type{T}, ::Size{(3,)}) where {T} = VV{T}
probe_value(::Type{NQ{Float64}}) = NQ(1.0, 0.0, 0.0, 0.0)
probe_value(::Type{VP{Float64}}) = VP(1.0)
probe_value(::Type{NV{Float64}}) = NV(1.0, 0.0, 0.0)
probe_value(::Type{VV{Float64}}) = VV(1.0, 0.0, 0.0)

# --- 1. the stepper advances no struct -----------------------------------------
struct StructState <: AbstractComponent end
x_init(::StructState) = (q = NQ(1.0, 0.0, 0.0, 0.0),)
y_types(::StructState) = (w = Float64,)
y_state(::StructState, (; x)) = (w = x.q.w,)
x_deriv(::StructState, (; x)) = (q = x.q,)
struct FVState <: AbstractComponent end
x_init(::FVState) = (q = NV(1.0, 0.0, 0.0),)
y_types(::FVState) = (w = Float64,)
y_state(::FVState, (; x)) = (w = x.q.a,)
x_deriv(::FVState, (; x)) = (q = x.q,)
println("\n--- 1. a struct or a FieldVector in `x_init`")
for c in (StructState(), FVState())
    err = failure(() -> build(single(c)))
    println("  ", nameof(typeof(c)), ": ", join(("$(typeof(d).name.name) :$(d.reason) declared $(d.declared)"
                                               for d in diagnostics(err)), "; "))
end

# --- 2. a port written whole, read back by a consumer ---------------------------
# A producer of state `(a, b, c, d)` emits `NQ` from it and the raw components
# beside; the consumer reads the port and republishes its components.
struct QProducer <: AbstractComponent end
x_init(::QProducer) = (r = SVector(1.0, 2.0, 3.0, 4.0),)
y_types(::QProducer) = (q = NQ{Float64}, raw = SVector{4,Float64}, p = VP{Float64})
function y_state(::QProducer, (; x))
    q = NQ(x.r[1], x.r[2], x.r[3], x.r[4])
    (q = q, raw = SVector(q.w, q.x, q.y, q.z), p = VP(abs(x.r[1]) + 0.5))
end
x_deriv(::QProducer, (; x)) = (r = SVector(-0.3, 0.1, 0.2, -0.1),)
struct QReader <: AbstractComponent end
x_init(::QReader) = nothing
u_types(::QReader) = (q = NQ{Float64}, p = VP{Float64})
y_types(::QReader) = (read = SVector{4,Float64}, v = Float64)
y_feedthrough(::QReader, (; u)) = (read = SVector(u.q.w, u.q.x, u.q.y, u.q.z), v = u.p.v)
println("\n--- 2. a port written whole by its producer, gathered by a consumer")
model2 = Group((; p = QProducer(), r = QReader()); local_wires = ("p/q" => "r/q", "p/p" => "r/p"))
sim2 = Simulation(model2; Δt_frame = 1//10)
init!(sim2)
let n_differ = 0, max_ulps = 0, n = 0
    for k in 1:200
        try
            step!(sim2; frames = 1)
        catch err
            println("  frame $k: ", typeof(err), ": ", first(sprint(showerror, err), 300)); break
        end
        raw, read = signal(sim2, "p", :raw), signal(sim2, "r", :read)
        n += 1
        if raw != read
            n_differ += 1
            max_ulps = max(max_ulps, maximum(abs.(reinterpret.(Int64, raw) .- reinterpret.(Int64, read))))
        end
    end
    println("  frames $n: the consumer's read differs from the producer's value in $n_differ, ",
            "by at most $max_ulps ulps")
    println("  last: raw = ", signal(sim2, "p", :raw), "  read = ", signal(sim2, "r", :read))
end
println("  VP port, written whole by its producer: ran, v = ", signal(sim2, "r", :v))

# --- 3. a root input a seed writes at one site -----------------------------------
struct VecReader{P} <: AbstractComponent end
x_init(::VecReader) = nothing
u_types(::VecReader{P}) where {P} = (v = P,)
y_types(::VecReader) = (a = Float64, b = Float64, c = Float64)
y_feedthrough(::VecReader, (; u)) = (a = u.v[1], b = u.v[2], c = u.v[3])
println("\n--- 3. linearization seeds one component of a FieldVector root input")
for (P, value) in ((NV{Float64}, NV(0.6, 0.8, 0.0)), (VV{Float64}, VV(0.5, 0.25, 0.0)),
                   (SVector{3,Float64}, SVector(0.6, 0.8, 0.0)))
    model3 = fed(VecReader{P}(), :v)
    sim3 = Simulation(model3; Δt_frame = 1//10)
    try
        init!(sim3, set(u = (in = value,)))
        lin = linearize(sim3, taps(x = (;), u = (v1 = get_input_face("in[1]"), v2 = get_input_face("in[2]")),
                                   y = (a = get_output("c", :a), b = get_output("c", :b),
                                        c = get_output("c", :c))))
        println("  ", rpad(string(P), 22), " D = ", lin.D)
    catch err
        println("  ", rpad(string(P), 22), " ", typeof(err), ": ", first(sprint(showerror, err), 400))
    end
end
# The seed's own write on the cell: `Base.setindex` on each kind, at a `Dual`.
const DD = ForwardDiff.Dual{Nothing,Float64,1}
for v in (NV(DD(0.6), DD(0.8), DD(0.0)), VV(DD(0.5), DD(0.25), DD(0.0)))
    seeded = DD(v[1].value, ForwardDiff.Partials((1.0,)))
    try
        w = Base.setindex(v, seeded, 1)
        println("  Base.setindex on ", nameof(typeof(v)), ": ", typeof(w).name.name, " ",
                [ (x.value, x.partials[1]) for x in w])
    catch err
        println("  Base.setindex on ", nameof(typeof(v)), ": ", typeof(err), ": ", sprint(showerror, err))
    end
end
end
