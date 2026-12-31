# The fixed form of `Rodas5P`, which accepts every step, on a body at rest whose row of the
# Jacobian is not finite, beside the adaptive form and `BS3`. `norm(v)` spoils the row and
# `smooth` is the control. Ticks and steps of 10 ms, over one second. Its output is
# `singular_row.txt`. From the repo's root:
#   julia --startup-file=no --project=test design/increments/20261228_implicit_fable/studies/fixed_form/singular_row.jl
using Redstone, StaticArrays, LinearAlgebra, Logging, Printf
const R = Redstone
global_logger(NullLogger())
import Redstone: AbstractAlgorithm, AbstractStepper, AbstractComponent, Model, BS3, DP5, Rodas5P, Group,
  init!, step!, x_init, s_init, u_types, y_types, y_state, x_deriv, s_update, StepError
struct Fixed <: AbstractAlgorithm; inner::Rodas5P; end
struct FS{S} <: AbstractStepper; inner::S; end
R.bind_stepper(a::Fixed, d::R.Deployment, e::R.Executor) = FS(R.bind_stepper(a.inner, d, e))
R.proposes(::Fixed) = false
R.propose(::FS) = nothing
for f in (:checkpoint_stepper, :reset_stepper!, :discontinuity!, :start_point, :end_point, :_compile_chunks!)
  @eval R.$f(s::FS) = R.$f(s.inner)
end
R.restore_stepper!(s::FS, c) = R.restore_stepper!(s.inner, c)
R.open_substep!(s::FS, m::Model) = R.open_substep!(s.inner, m)
R.start!(s::FS, m::Model, r, h) = R.start!(s.inner, m, r, h)
R.dense!(s::FS, x̂, ẋ₁, θ::Float64, h′) = R.dense!(s.inner, x̂, ẋ₁, θ, h′)
R.attempt!(s::FS, m::Model, h, n::Int) = (R.attempt!(s.inner, m, h, n); true)

struct C{F,N} <: AbstractComponent; f::F; x₀::SVector{N,Float64}; end
x_init(c::C) = c.x₀; u_types(::C) = Float64; y_types(::C) = Float64
y_state(::C, (; x)) = x[1]; x_deriv(c::C, (; x, u, t)) = c.f(x, u, t)
struct Cmd <: AbstractComponent; end
s_init(::Cmd) = (n = 0,); y_types(::Cmd) = Float64
y_state(::Cmd, (; s)) = iseven(s.n) ? 0.05 : -0.05
s_update(::Cmd, (; s)) = (n = s.n + 1,)
rig(f, x₀) = Group((; c = C(f, x₀), cmd = Cmd()); local_wires = ("cmd/y" => "c/u",))
vel(x) = SVector(x[1], x[2], x[3])
body(nrm, τ) = (x, u, t) -> (v = vel(x); v̇ = -nrm(v) * v; SVector(v̇..., (nrm(v) + u - x[4]) / τ))
smooth(v) = sqrt(dot(v, v) + 1e-12)
function go(f, x₀, alg; kw...)
  m = Model(rig(f, x₀); h_max = 1//100, Δt_base = 1//100, algorithm = alg, kw...); init!(m); n = 0
  peak = 0.0
  try
    while R._seconds(m.executor.clock.t) < 0.995; step!(m); n += 1; peak = max(peak, maximum(abs, m.executor.xbuf)); end
  catch e
    e isa StepError || rethrow()
    return @sprintf("StepError(%s) at t = %.3f after %d steps, peak %.2g", nameof(typeof(e.cause)), R._seconds(m.executor.clock.t), n, peak)
  end
  @sprintf("ran, %d steps, peak |x| %.4g, final lag state %.4g", n, peak, m.executor.xbuf[4])
end
for (what, x₀) in (("parked", SVector(0.0,0,0,0)), ("moving", SVector(1.0,0,0,0))), (nn, nrm) in (("norm", norm), ("smooth", smooth)), τ in (1e-2, 2e-3, 1e-3, 1e-4)
  println(what, " ", rpad(nn, 7), "τ=", τ)
  for (an, a, kw) in (("fixed", Fixed(Rodas5P()), (;)), ("adaptive", Rodas5P(), (;)), ("BS3", BS3(), (;)))
    println("    ", rpad(an, 9), go(body(nrm, τ), x₀, a; kw...))
  end
end
