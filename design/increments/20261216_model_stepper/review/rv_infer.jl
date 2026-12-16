# Reviewer's inference and allocation probe. For each hot function it counts the
# dynamic calls left in the optimized IR (`:call` to a non-builtin), and reads
# warm allocations of `frame!` over frames that localize, at Float64 and a Dual,
# bare and as a Simulation's model.
#
#   julia --startup-file=no --project=<tree>/test rv_infer.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const R = Redstone

struct Osc <: AbstractComponent end
Redstone.x_init(::Osc) = (p = 0.0, v = 1.5)
Redstone.m_init(::Osc) = (n1 = 0, n2 = 0)
Redstone.u_types(::Osc) = (f = Float64,)
Redstone.y_types(::Osc) = (p = Float64, v = Float64)
Redstone.y_state(::Osc, (; x)) = (p = x.p, v = x.v)
Redstone.x_deriv(::Osc, (; x, u)) = (p = x.v, v = -4 * sin(x.p) + u.f)
g1(::Osc, (; x)) = x.p - 0.5
h1(::Osc, (; m)) = (m = (n1 = m.n1 + 1, n2 = m.n2),)
g2(::Osc, (; x)) = x.p - 0.52
h2(::Osc, (; x, m)) = (x = (p = x.p, v = -x.v), m = (n1 = m.n1, n2 = m.n2 + 1))
Redstone.state_events(::Osc) = (one = StateEvent(g1, h1), two = StateEvent(g2, h2))
rig() = Group((osc = Osc(), a = TickCounter()); input_wires = ("f" => "osc/f",),
              sample_times = (; a = Absolute(3//32)))

stp(m) = hasfield(typeof(m), :stepper) ? m.stepper : m.exec.stepper

# dynamic calls in optimized IR: `:call` whose callee is not a builtin or intrinsic
function dynamic_calls(f, types)
    n = 0; names = String[]
    for (ci, _) in code_typed(f, types; optimize = true)
        for stmt in ci.code
            stmt isa Expr && stmt.head === :call || continue
            callee = stmt.args[1]
            callee isa GlobalRef && (callee = getglobal(callee.mod, callee.name))
            callee isa Core.Builtin && continue
            callee isa Core.IntrinsicFunction && continue
            n += 1; push!(names, string(stmt.args[1]))
        end
    end
    (n, names)
end

report(label, f, types) = (r = dynamic_calls(f, types);
                           println(rpad(label, 44), " dynamic calls = ", r[1], r[1] > 0 ? " $(r[2])" : ""))

println("tree ", pathof(Redstone))
for (name, algorithm) in (("RK4", RK4()), ("Heun", Heun()), ("BS3", BS3(reltol = 1e-4, abstol = 1e-6)))
    model = Model(rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
    dual = Model(rig(), LinearizeDual; Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
    sim = Simulation(rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)
    println(name, ": Model concrete=", isconcretetype(typeof(model)), " S=", typeof(stp(model)),
            "; Simulation concrete=", isconcretetype(typeof(sim)),
            " model field=", fieldtype(typeof(sim), :model) === typeof(sim.model))
    for (tag, m) in (("Float64", model), ("Dual", dual), ("sim.model", sim.model))
        M = typeof(m); S = typeof(stp(m)); T = eltype(m.exec.xbuf); E = typeof(m.exec)
        report("$name $tag frame!", R.frame!, (M, Int))
        report("$name $tag _frame_steps!", R._frame_steps!, (M, Int, R.NoHooks, Bool))
        report("$name $tag integrate_step!", R.integrate_step!, (M, Float64, Float64, Int, Bool))
        report("$name $tag attempt!", R.attempt!, (S, M, Float64))
        report("$name $tag run_boundary!", R.run_boundary!, (M, Nothing))
        hasfield(M, :stepper) &&
            report("$name $tag dense!", R.dense!, (S, Vector{T}, Vector{T}, Float64, Float64))
        report("$name $tag checkpoint", R.checkpoint, (M,))
        if tag != "Dual"
            report("$name $tag _localized_step!", R._localized_step!,
                   (M, Float64, Float64, Float64, Int, R.NoHooks, Bool, Int, Bool))
            report("$name $tag _trial!", R._trial!, (M, Float64, Float64, Float64))
            report("$name $tag _crossing", R._crossing, (M, Int, Float64, Float64, Float64, Float64))
        end
    end
    let S = typeof(sim)
        report("$name sim step! (body)", R.step!, (S,))
        H = R.LoopHooks{S}
        report("$name sim run_frame! LoopHooks", R.run_frame!, (typeof(sim.model), Int, H, Bool))
        report("$name sim _frame_steps! LoopHooks", R._frame_steps!, (typeof(sim.model), Int, H, Bool))
        report("$name sim _localized_step! LoopHooks", R._localized_step!,
               (typeof(sim.model), Float64, Float64, Float64, Int, H, Bool, Int, Bool))
    end
    init!(model, set(u = (f = 0.0,)))
    init!(dual, set(u = (f = LinearizeDual(0.0),)))
    for k in 1:1100
        frame!(model, k); frame!(dual, k)
    end
    n_before = modes(model, "osc")
    fb = maximum(allocated_bytes(frame!, model, k) for k in 1101:1300)
    db = maximum(allocated_bytes(frame!, dual, k) for k in 1101:1300)
    println("  warm frame! max bytes over 200 frames: Float64 ", fb, " (events ", n_before, " -> ",
            modes(model, "osc"), "), LinearizeDual ", db)
end
