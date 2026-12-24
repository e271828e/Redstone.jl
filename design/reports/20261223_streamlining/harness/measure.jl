# One process, one scenario:
#   julia --project=<tree>/examples measure.jl <scenario> <mode>
#
# scenario  small | repeated | distinct | aircraft | service
# mode      cold   the scenario's model is the first of the process
#           iter   the same types under another topology ran first
#
# Prints `scenario mode metric value` lines. Every first-call timer sits at top
# level: Julia compiles a wrapper's callees before the wrapper's body runs.
# The tree's API is touched here and in fixtures.jl only; `service` is `trim!`
# and `linearize` on the bare aircraft.
Base.cumulative_compile_timing(true)
const scenario, mode = Symbol(ARGS[1]), Symbol(ARGS[2])
phase(name) = haskey(ENV, "BENCH_TRACE") && Core.println(Core.stderr, "PHASE ", name)   # for trace.sh
t_using = @elapsed using Redstone
scenario in (:aircraft, :service) ? include("aircraft.jl") : include("fixtures.jl")
import Redstone: BS3, Simulation, build, init!, run!, state, trim!, linearize, set

ct() = Base.cumulative_compile_time_ns()[1] / 1e9
emit(metric, value) = println("DATA ", scenario, " ", mode, " ", metric, " ",
                              value isa AbstractFloat ? round(value; sigdigits = 5) : value)

# The bits of every state leaf, by the public `state`.
mix(h::UInt64, v::Union{Float64,Int64,UInt64}) = (h ⊻ reinterpret(UInt64, v)) * 0x00000100000001b3
mix(h::UInt64, v::Union{Bool,Int8,Int32,UInt32,UInt8}) = mix(h, UInt64(reinterpret(unsigned(typeof(v === true || v === false ? 0x0 : v)), v === true ? 0x1 : v === false ? 0x0 : v)))
mix(h::UInt64, ::Nothing) = h
mix(h::UInt64, v) = isprimitivetype(typeof(v)) ? mix(h, UInt64(Int(v))) :
                    foldl((g, i) -> mix(g, getfield(v, i)), 1:nfields(v); init = h)
leaf_paths(c, path = "") = c isa Redstone.Group ?
    reduce(vcat, (leaf_paths(child, path == "" ? String(n) : "$path/$n") for (n, child) in pairs(c.children)); init = String[]) :
    [path]
state_hash(sim, root) = string(foldl((h, p) -> mix(h, state(sim, p)), leaf_paths(root);
                                     init = 0xcbf29ce484222325); base = 16)

if scenario === :service
    root = Longitudinal()
    c0 = ct()
    phase("simulation")
    t_sim = @elapsed sim = Simulation(root; deployment...)
    problem = level_flight()
    phase("trim")
    t_trim = @elapsed report = trim!(sim, problem; baseline = set())
    tap_set = longitudinal_taps()
    phase("linearize")
    t_lin = @elapsed lin = linearize(sim, tap_set)
    phase("rest")
    emit("first_sim_s", t_sim); emit("first_trim_s", t_trim); emit("first_linearize_s", t_lin)
    emit("first_total_s", t_sim + t_trim + t_lin); emit("first_compile_s", ct() - c0)
    warm_trim() = minimum(@elapsed(trim!(sim, problem; baseline = set())) for _ in 1:20)
    warm_lin() = minimum(@elapsed(linearize(sim, tap_set)) for _ in 1:20)
    emit("warm_trim_ms", 1e3 * warm_trim()); emit("warm_linearize_ms", 1e3 * warm_lin())
    emit("hash", string(foldl(mix, (report.solution, Tuple(lin.A), Tuple(lin.B), Tuple(lin.C), Tuple(lin.D));
                              init = 0xcbf29ce484222325); base = 16))
    exit()
end

if mode === :iter
    warm_root = previous(scenario)
    warm_sim = Simulation(build(warm_root); deployment...)
    init!(warm_sim, condition(scenario)); run!(warm_sim; t_end = 0.1)
end

phase("construct")
c0 = ct()
t_construct = @elapsed root = model(scenario)
cond = condition(scenario)
phase("build")
t_build = @elapsed bld = build(root)
phase("simulation")
t_sim = @elapsed sim = Simulation(bld; deployment...)
phase("init")
t_init = @elapsed init!(sim, cond)
phase("run")
t_run = @elapsed run!(sim; t_end = 0.1)
compile = ct() - c0
phase("rest")
mode === :cold && emit("using_s", t_using)
emit("construct_s", t_construct); emit("first_build_s", t_build); emit("first_simulation_s", t_sim)
emit("first_init_s", t_init); emit("first_run_s", t_run)
emit("first_total_s", t_build + t_sim + t_init + t_run); emit("first_compile_s", compile)
if mode === :iter
    init!(sim, cond); run!(sim; t_end = horizon)
    emit("hash_rk4", state_hash(sim, root))
    exit()
end

# The second algorithm's own first run, the first having compiled the rest.
adaptive = (; deployment..., h_min = 1//10^6, algorithm = BS3())
phase("bs3")
t_bs3 = @elapsed begin
    sim_bs3 = Simulation(bld; adaptive...)
    init!(sim_bs3, cond)
    run!(sim_bs3; t_end = 0.1)
end
emit("first_bs3_s", t_bs3)
haskey(ENV, "BENCH_FIRST") && exit()   # the first runs alone

function warm_run(sim, cond)          # ms per simulated second, the best of the repeats
    best = Inf
    for _ in 1:7
        init!(sim, cond); GC.gc(false)
        best = min(best, @elapsed run!(sim; t_end = horizon))
    end
    1e3 * best / horizon
end
warm_build(root) = 1e3 * minimum(@elapsed(build(root)) for _ in 1:15)
warm_sim(bld) = 1e3 * minimum(@elapsed(Simulation(bld; deployment...)) for _ in 1:15)
warm_init(sim, cond) = 1e3 * minimum(@elapsed(init!(sim, cond)) for _ in 1:15)
emit("warm_build_ms", warm_build(root))
emit("warm_build_alloc_kB", @allocated(build(root)) / 1e3)
emit("warm_simulation_ms", warm_sim(bld))
emit("warm_init_ms", warm_init(sim, cond))
for (name, s) in (("rk4", sim), ("bs3", sim_bs3))
    emit("loop_$(name)_ms_per_s", warm_run(s, cond))
    init!(s, cond)
    emit("run_alloc_$(name)_kB_per_s", @allocated(run!(s; t_end = horizon)) / 1e3 / horizon)
    emit("hash_$name", state_hash(s, root))
end
# The log maps its pages lazily, so the resident memory's growth over a long run is what it costs.
const frames = 60_000
GC.gc(); init!(sim, cond); rss = Sys.maxrss()
run!(sim; t_end = Float64(frames * deployment.Δt_frame))
emit("log_B_per_boundary", (Sys.maxrss() - rss) / frames)
emit("peak_rss_MB", Sys.maxrss() / 1e6)
