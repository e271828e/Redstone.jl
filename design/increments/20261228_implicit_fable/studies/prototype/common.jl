# The figures' common part: the suite's names, the method's own test fixtures, and a counting backend.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, Printf
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_fable"
include(joinpath(WT, "test/imports.jl"))
single(c) = Group((; c = c))
let source = read(joinpath(WT, "test/test_rosenbrock.jl"), String)
    stop = first(findfirst("function test_rosenbrock()", source)) - 1
    include_string(Main, source[1:stop], "test_rosenbrock.jl")
end

# A backend that counts what its inner one does. `rejections[n]` counts the attempts rejected at ordinal `n`.
struct Counted{A} <: AbstractAlgorithm; inner::A; end
struct CountedStepper{S} <: AbstractStepper; inner::S; attempts::Base.RefValue{Int}; rejections::Vector{Int}; end
bind_stepper(a::Counted, d::Deployment, e::Executor) = CountedStepper(bind_stepper(a.inner, d, e), Ref(0), zeros(Int, 64))
proposes(::Counted) = true
for f in (:propose, :checkpoint_stepper, :reset_stepper!, :discontinuity!, :start_point, :end_point)
    @eval $f(s::CountedStepper) = $f(s.inner)
end
start!(s::CountedStepper, m, r, h) = start!(s.inner, m, r, h)
restore_stepper!(s::CountedStepper, c) = restore_stepper!(s.inner, c)
dense!(s::CountedStepper, x̂, ẋ₁, θ::Float64, h′) = dense!(s.inner, x̂, ẋ₁, θ, h′)
function attempt!(s::CountedStepper, m::Model, h)
    s.attempts[] += 1
    accepted = attempt!(s.inner, m, h)
    accepted || (s.rejections[m.executor.cursor.attempt] += 1)
    accepted
end

# (name, rig, tick period, end)
const FIXTURES = [
    ("kaps ε=1e-6", () -> single(Kaps(1e-6)), nothing, 1.0),
    ("vdp μ=100", () -> single(VanDerPol(100.0)), nothing, 200.0),
    ("robertson", () -> single(Robertson()), nothing, 40.0),
    [("kicked λ=$(rate) kick=$(kick)", () -> kicked_rig(; rate, kick), 1//100, 1.0) for rate in (1e3, 1e4, 1e5) for kick in (0.1, 1.0)]...,
    [("pitch λ=$(rate)", () -> pitch_rig(; rate), 1//50, 2.0) for rate in (1e3, 1e4, 1e5)]...,
]
function opened(rig, period, h_max, algorithm; kw...)
    m = period === nothing ? Model(rig; h_max, algorithm, kw...) : Model(rig; h_max, Δt_base = period, algorithm, kw...)
    init!(m); m
end
integrate!(model, h) = (t_end = model.executor.clock.t + h; Redstone.integrate_substep!(model, h, t_end, t_end); nothing)
