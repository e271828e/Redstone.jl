# The older notes' cases on the loop of steps: a start at the floor against the estimate, and
# the estimate under `h_max_start`. One row a start: the first step, its attempts, the run.
include("est.jl")
function go(f, x0, alg, bound, horizon; floor = false, cap = bound)
    m = Model(Group((; c = ODE(f, x0))); h_max = bound, h_max_start = cap, algorithm = alg)
    init!(m); floor && restore_stepper!(m.stepper, (Float64(m.deployment.h_min), 0.0))
    P.n = 0; P.on = true
    stages = alg isa BS3 ? 4 : 7; h1 = NaN; attempts = 0; first_floor = false; floors = 0
    try
        while m.exec.clock.t < horizon - 1e-9
            step!(m; land_at = horizon); at_floor = m.floor_step == m.steps; floors += at_floor
            m.steps == 1 && (h1 = m.exec.clock.t; attempts = (P.n - (floor ? 0 : 2)) ÷ stages; first_floor = at_floor)
        end
        (; h1, attempts, first_floor, floors, steps = m.steps, n = P.n, err = "")
    catch e
        (; h1, attempts, first_floor, floors, steps = m.steps, n = P.n, err = "$(nameof(typeof(e.cause))) from $(round(e.t_entry; digits = 3))")
    finally P.on = false end
end
cases = [PROBLEMS;
    ("mode 50/s, 1e-6 off rest", (x,t) -> SVector(x[2], -2500x[1] - 2x[2]), SVector(1e-6, 0.0), 10.0);
    ("mode 50/s, 1e-10 off rest", (x,t) -> SVector(x[2], -2500x[1] - 2x[2]), SVector(1e-10, 0.0), 10.0);
    ("tank at rest, sine inflow", (x,t) -> SVector(1 + 0.5sin(t) - sqrt(x[1])), SVector(1.0), 30.0);
    ("tank at rest, step at 30 s", (x,t) -> SVector((t > 30 ? 0.0 : 1.0) - sqrt(x[1])), SVector(1.0), 31.0);
    ("pole -1000, slow manifold", (x,t) -> SVector(-1000(x[1] - x[2]), -x[2]), SVector(1.0, 1.0), 1.0)]
broken = spent = 0
text(r) = @sprintf("h1 %8.2g att %2d steps %5d evals %6d floors %d %s", r.h1, r.attempts, r.steps, r.n, r.floors, r.err)
for alg in (BS3(), DP5(), DP5(reltol = 1e-7, abstol = 1e-9)), bound in (1//1, 100//1, 1000//1), (name, f, x0, horizon) in cases
    low, own = go(f, x0, alg, bound, horizon; floor = true), go(f, x0, alg, bound, horizon)
    capped = go(f, x0, alg, bound, horizon; cap = 1//100)
    global broken += own.err != "" && low.err == ""; global spent += own.attempts > 7
    @printf "%-4s %.0e h_max %-5g %-27s\n   floor    %s\n   estimate %s\n   h_max_start 0.01 %s\n" nameof(typeof(alg)) alg.reltol Float64(bound) name text(low) text(own) text(capped)
end
println("estimate throws where the floor runs: $broken; first steps that spent the budget: $spent")
