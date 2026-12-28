include(joinpath(@__DIR__, "models.jl"))
using .StiffModels
using OrdinaryDiffEqBDF, OrdinaryDiffEqRosenbrock, OrdinaryDiffEqSDIRK, OrdinaryDiffEqFIRK,
      OrdinaryDiffEqLowOrderRK, OrdinaryDiffEqTsit5, OrdinaryDiffEqStabilizedRK,
      OrdinaryDiffEqCore, OrdinaryDiffEqNonlinearSolve, SciMLBase, ForwardDiff, ADTypes, LinearAlgebra, Printf, Serialization
BLAS.set_num_threads(1)

# Type-erased wrapper: one compilation per algorithm. Counts real and dual calls apart.
mutable struct CountF; f::Any; p::Any; nr::Int; nd::Int; end
function (c::CountF)(dx, x, _, t)
    (eltype(x) <: ForwardDiff.Dual || t isa ForwardDiff.Dual) ? (c.nd += 1) : (c.nr += 1)
    c.f(dx, x, c.p, t); nothing
end
# Tick callback: fires when t reaches the next tick instant, which is a tstop.
mutable struct TickCB; tick!::Any; p::Any; times::Vector{Float64}; next::Int
    X::Vector{Vector{Float64}}; acc::Vector{Int}; rej::Vector{Int}; end
(c::TickCB)(u, t, integ) = c.next <= length(c.times) && t >= c.times[c.next] - 1e-12
function (c::TickCB)(integ)
    abs(integ.t - c.times[c.next]) < 1e-9 || error("step end $(integ.t) misses tick $(c.times[c.next])")
    push!(c.X, copy(integ.u)); push!(c.acc, integ.stats.naccept); push!(c.rej, integ.stats.nreject)
    c.tick!(c.p, integ.u, integ.t); c.next += 1
    # QNDF restarts at order 1 but leaves cache.order stale, so reset it here
    integ.cache isa OrdinaryDiffEqBDF.QNDFCache && (integ.cache.order = 1)
    SciMLBase.derivative_discontinuity!(integ, true)
end
ticktimes(period, tspan) = [k * period for k in 1:round(Int, (tspan[2] - tspan[1]) / period)-1]
maxn(u::AbstractArray, t) = maximum(abs, u)
maxn(u::Number, t) = abs(u)
samples(name, tspan) = startswith(name, "ROBER") || startswith(name, "HIRES") ?
    exp.(range(log(1e-3), log(tspan[2]), length=200)) : collect(range(tspan..., length=202))[2:201]

"Runs one scenario. Returns counts, states at `samples`, at the ticks, and at the end."
function run1(name, con, alg, rtol, atol; dense=false, maxiters=5_000_000, every=false)
    f!, x0, p, tspan, ticks = con()
    c = CountF(f!, p, 0, 0)
    cb = nothing; tcb = nothing; tt = Float64[]
    if ticks !== nothing
        ticks.tick!(p, x0, 0.0)
        tt = ticktimes(ticks.period, tspan)
        tcb = TickCB(ticks.tick!, p, tt, 1, Vector{Float64}[], Int[], Int[])
        cb = DiscreteCallback(tcb, tcb; save_positions=(false, false))
    end
    prob = ODEProblem(ODEFunction{true,SciMLBase.FullSpecialize}(c), copy(x0), tspan, nothing)
    kw = dense ? (; dense=true) : (; saveat=samples(name, tspan), save_everystep=every, dense=false)
    t0 = time()
    sol = solve(prob, alg; reltol=rtol, abstol=atol, internalnorm=maxn, callback=cb, tstops=tt,
                maxiters, verbose=NOVERB, save_start=dense, save_end=true, kw...)
    (; sol, s=sol.stats, nr=c.nr, nd=c.nd, tcb, wall=time() - t0, ret=string(sol.retcode), n=length(x0), nticks=length(tt) + (ticks !== nothing))
end
const NOVERB = OrdinaryDiffEqCore.DEVerbosity(OrdinaryDiffEqCore.SciMLLogging.None())
const AD = AutoForwardDiff(chunksize=2)
