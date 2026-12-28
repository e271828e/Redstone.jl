using Printf, RedstoneExamples
import RedstoneExamples: Longitudinal, level_flight
include("est.jl")
import Redstone: Simulation, trim!, set, run!, state
# the prototype's own `_estimate!`, plus an optional cap 1/L from one more evaluation at a tiny
# state displacement at the same instant (positive uneven weights, so that equal shifts do not cancel)
const CAP = Ref(false); const BOUND = Ref(Inf); const EST = Ref(0.0); const EVALS = Ref(0)
Redstone.eval(quote
    @noinline function _estimate!(model::Model, t, t_limit, land_at::Float64)
        exec = model.exec
        _phase!(exec.cursor, :estimate)
        start = _seconds(t); ahead = land_at > start ? land_at - start : Inf
        estimate!(model.stepper, model, min(Float64(model.deployment.h_min), _seconds(t_limit) - start, ahead))
        copyto!(exec.xbuf, first(start_point(model.stepper))); exec.clock.t = t
        if $CAP[]
            x₀, k₁ = start_point(model.stepper); c = model.stepper.control
            scale = max.(abs.(x₀), c.abstol / c.reltol)
            w = [0.5 + 0.5 * mod(i * 0.6180339887498949, 1.0) for i in eachindex(x₀)]
            exec.xbuf .= x₀ .+ 1e-6 .* w .* scale
            δ = maximum(abs.(exec.xbuf .- x₀) ./ scale)
            evaluate!(model)
            L = maximum(abs.(exec.ẋbuf .- k₁) ./ scale) / δ
            isfinite(L) && L > 0 && (c.proposal = min(c.proposal, 1 / L))
            copyto!(exec.xbuf, x₀); exec.clock.t = t
        end
        model.stepper.control.proposal = min(model.stepper.control.proposal, $BOUND[])
        $EST[] = model.stepper.control.proposal
        nothing
    end
end)
function go(root, alg, hmax, hor; hmin = nothing, cond = set())
    m = hmin === nothing ? Model(root; h_max = hmax, algorithm = alg) : Model(root; h_max = hmax, h_min = hmin, algorithm = alg)
    init!(m, cond); P.n = 0; P.reach = 0.0; P.on = true
    step!(m; land_at = hor); r = (; est = EST[], h1 = m.exec.clock.t, n1 = P.n, reach = P.reach)
    while m.exec.clock.t < hor - 1e-9; step!(m; land_at = hor); end
    P.on = false; (; r..., steps = m.steps, n = P.n)
end
show(tag, r) = @printf "  %-44s est %8.3g  h1 %8.3g  evals %3d  reach %8.3g | steps %4d evals %5d\n" tag r.est r.h1 r.n1 r.reach r.steps r.n
rest = ODE((x,t) -> SVector(-1000(x[1]-x[2]), 1e-13), SVector(1.0, 1.0))
fast = ODE((x,t) -> SVector(-1000(x[1]-x[2]), -x[2]), SVector(1.0, 1.0))
spring = ODE((x,t) -> SVector(x[2], -1e4(x[1]-1000.0)), SVector(1000.0, 1.0))
