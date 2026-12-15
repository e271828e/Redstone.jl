# Two stiff problems with no ticks, ROS23 beside BS3 at the same tolerances.
include("ros23.jl")
quiet(sim) = init!(sim; log = false, trace = false)
struct Rob <: AbstractComponent end
x_init(::Rob) = (a = 1.0, b = 0.0, c = 0.0); y_types(::Rob) = Float64; y_state(::Rob, (; x)) = x.a
x_deriv(::Rob, (; x)) = (r1 = 0.04x.a; r2 = 1e4x.b * x.c; r3 = 3e7x.b^2; (a = -r1 + r2, b = r1 - r2 - r3, c = r3))
struct VdP <: AbstractComponent end
x_init(::VdP) = (p = 2.0, v = 0.0); y_types(::VdP) = Float64; y_state(::VdP, (; x)) = x.p
x_deriv(::VdP, (; x)) = (p = x.v, v = 1000 * (1 - x.p^2) * x.v - x.p)
function case(name, root, alg, F, T, ref; reps = 5)
    sim = Simulation(root; Δt_frame = F, h_min = 1//10^10, algorithm = alg)
    quiet(sim); run!(sim; t_end = Float64(F))
    ts = [(quiet(sim); @elapsed run!(sim; t_end = T)) for _ in 1:reps]
    x = sim.model.exec.xbuf[1]; s = sim.model.exec.stepper
    n = alg isa ROS23 ? "$(s.steps) attempts, $(s.rejects) rejected" : ""
    ref === nothing || @printf("%-22s %-6s min %9.3f ms  max %9.3f ms  error %.1e  %s\n", name, nameof(typeof(alg)), 1e3minimum(ts), 1e3maximum(ts), abs(x - ref), n)
    x
end
tight = ROS23(; reltol = 1e-10, abstol = 1e-13)
r = case("", Rob(), tight, 1000//1, 1e4, nothing; reps = 1); v = case("", VdP(), tight, 10//1, 2000.0, nothing; reps = 1)
println("references: Robertson a(1e4) = $r, Van der Pol p(2000) = $v")
for (F, reps) in ((1//1, 3), (1000//1, 3)), alg in (BS3(; reltol = 1e-4, abstol = 1e-8), ROS23(; reltol = 1e-4, abstol = 1e-8))
    case("Robertson, frame $(Int(F)) s", Rob(), alg, F, 1e4, r; reps)
end
for alg in (BS3(; reltol = 1e-5, abstol = 1e-8), ROS23(; reltol = 1e-5, abstol = 1e-8))
    case("Van der Pol, 10 s", VdP(), alg, 10//1, 2000.0, v)
end
