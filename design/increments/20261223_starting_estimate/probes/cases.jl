# The cases, by group: `julia cases.jl smooth|ticked|tank|fast`, in an environment
# that develops Redstone and RedstoneExamples and adds StaticArrays.
include("starts.jl")
struct Kepler <: AbstractComponent end
Redstone.x_init(::Kepler) = (r = SVector(0.2, 0.0), v = SVector(0.0, 3.0))
Redstone.y_types(::Kepler) = (rx = Float64,)
Redstone.y_state(::Kepler, (; x)) = (rx = x.r[1],)
Redstone.x_deriv(::Kepler, (; x)) = (r = x.v, v = -x.r / sqrt(x.r[1]^2 + x.r[2]^2)^3)
# A tank: sqrt throws below empty. The inflow is a function of time.
struct Tank{F} <: AbstractComponent; level::Float64; inflow::F; end
Redstone.x_init(c::Tank) = c.level
Redstone.y_types(::Tank) = Float64
Redstone.y_state(::Tank, (; x)) = x
Redstone.x_deriv(c::Tank, (; x, t)) = c.inflow(t) - 2sqrt(x)
# A fast stable mode, λ in 1/s, held a residual away from rest.
struct NearTrim <: AbstractComponent; λ::Float64; residual::Float64; end
Redstone.x_init(::NearTrim) = 1.0
Redstone.y_types(::NearTrim) = Float64
Redstone.y_state(::NearTrim, (; x)) = x
Redstone.x_deriv(c::NearTrim, (; x)) = -c.λ * (x - 1.0) + c.residual

solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution
off = set(x = (V = 55.0, θ = solution.θ), u = (δe = solution.δe, δt = solution.δt))
trimmed = set(x = (V = 50.0, θ = solution.θ), u = (δe = solution.δe, δt = solution.δt))
ac(frame, h_min) = alg -> Simulation(Longitudinal(); Δt_frame = frame, h_min, algorithm = alg)
one(c, frame, h_min) = alg -> Simulation(Group((; c)); Δt_frame = frame, h_min, algorithm = alg)

group = only(ARGS)
if group == "smooth"
    sweep("tutorial flight", ac(1, 1//1000), 120.0; condition = off)
    sweep("flight, 100 s frame, 1e-6", ac(100, 1//10^6), 100.0; condition = off, tol = (1e-6, 1e-9))
    sweep("aircraft at trim, 1000 s", ac(1000, 1//10^6), 1000.0; condition = trimmed)
    sweep("kepler, 2 s, 1e-6", one(Kepler(), 2, 1//2^40), 6.0; tol = (1e-6, 1e-9))
elseif group == "ticked"
    auto(frame) = alg -> Simulation(autopilot(solution); Δt_frame = frame, Δt_base = 1//200, h_min = 1//10^6, algorithm = alg)
    sweep("autopilot, 2.5 ms frame", auto(1//400), 0.5; condition = cruise(solution))
    sweep("autopilot, 1 s frame", auto(1), 1.0; condition = cruise(solution))
elseif group == "tank"
    sweep("tank draining, 100 s", one(Tank(1.0, t -> 1.0), 100, 1//10^6), 100.0)
    sweep("tank at rest, exact", one(Tank(0.25, t -> 1.0), 100, 1//10^6), 100.0)
    sweep("tank at rest, step t=30", one(Tank(0.25, t -> t < 30 ? 1.0 : 0.5), 100, 1//10^6), 100.0)
    sweep("tank at rest, sine", one(Tank(0.25, t -> 1 + 0.5sin(t)), 100, 1//10^6), 100.0)
elseif group == "fast"
    LIMIT[] = 300                          # the start alone: every run here reads THROW at the cut
    sweep("fast mode, resid 1e-10", one(NearTrim(50.0, 1e-10), 1000, 1//10^6), 1000.0)
    sweep("fast mode, resid 1e-6", one(NearTrim(50.0, 1e-6), 1000, 1//10^6), 1000.0)
    sweep("lag from rest, sine", alg -> Simulation(Group((; src = Source(t -> sin(3t)), lag = FirstOrderLag(τ = 0.3)); local_wires = ("src/y" => "lag/u",)); Δt_frame = 2, h_min = 1//2^20, algorithm = alg), 10.0; tol = (1e-6, 1e-9))
end
