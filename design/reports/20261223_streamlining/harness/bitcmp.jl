# julia --project=<tree>/{test,examples} bitcmp.jl <tree> <out> <events|bench|aircraft>
# One line per signal of each run, `run | key | digest`, over the bits of every retained boundary.
module P
using Redstone, StaticArrays, LinearAlgebra
const TREE, OUT, SET = ARGS
import Redstone: build, activation, get_output, get_input, series, checkpoint, init!, run!, step!, stage!,
    latest, set, override, at, Group, RK4, Heun, BS3, Simulation, Model, frame!, state, replay!, trace
const BENCH = joinpath(@__DIR__, "..", "bench")
if SET == "events"
    using Test, ForwardDiff
    include(joinpath(TREE, "test/imports.jl")); include(joinpath(TREE, "test/fixtures.jl"))
elseif SET == "bench"
    include(joinpath(BENCH, "fixtures.jl"))
    make(name::Symbol) = getfield(@__MODULE__, name)()
else
    using RedstoneExamples
    const E = RedstoneExamples
    include(joinpath(BENCH, "operating_point.jl"))
end

const FNV = 0x00000100000001b3
mix(h::UInt64, v::Union{Float64,Int64,UInt64}) = (h ⊻ reinterpret(UInt64, v)) * FNV
mix(h::UInt64, v::Bool) = mix(h, UInt64(v))
mix(h::UInt64, v::Union{Integer,Enum}) = mix(h, Int64(Int(v)))
mix(h::UInt64, v::Nothing) = mix(h, 0x99)
mix(h::UInt64, v::AbstractVector) = foldl(mix, v; init = mix(h, length(v)))
mix(h::UInt64, v) = foldl((g, i) -> mix(g, getfield(v, i)), 1:nfields(v); init = h)
mix(h::UInt64, v::UInt8) = mix(h, UInt64(v))
digest(v) = string(mix(0xcbf29ce484222325, v); base = 16)

port_names(decl) = isdefined(Redstone, :Keyed) ? keys(decl.outs) : keys(Redstone.keyed_outs(decl))
function every_cell(sim)
    bld = sim.model.deployment.build
    labeled = Pair{Symbol,Any}[]
    for (entry, decl) in zip(bld.structure.components, activation(bld, Float64).decls), name in port_names(decl)
        push!(labeled, Symbol("out ", entry.path, "/", name) => get_output(entry.path, name))
    end
    for face in bld.structure.root_inputs
        push!(labeled, Symbol("in ", face) => get_input("", face))
    end
    labeled
end
function report(io, run, sim)
    cells = every_cell(sim)
    cp = checkpoint(sim)
    for part in Iterators.partition(cells, 40)          # narrow read sets, cheap to compile
        s = series(sim, Redstone._reads(NamedTuple(part)))
        first(part) === first(cells) && println(io, run, " | grid | ", digest((s.t, s.frame, s.boundary)), " | ", length(s.t))
        for (label, _) in part
            println(io, run, " | ", label, " | ", digest(getproperty(s, label)))
        end
    end
    println(io, run, " | end | ", digest((cp.state.t, cp.frame, cp.boundary)))
    println(io, run, " | x | ", digest(cp.state.x))
    println(io, run, " | stepper | ", digest(cp.state.stepper))
    println(io, run, " | prior | ", digest(cp.state.prior))
    for (ci, entry) in enumerate(sim.model.deployment.build.structure.components)
        println(io, run, " | s,m ", entry.path, " | ", digest((cp.state.s[ci], cp.state.m[ci])))
    end
    flush(io)
end
# run, or stage and run, then replay the trace on a twin
function go(io, run, root, cond, kw, T; t0 = 0, events = (), twin = false)
    sim = Simulation(root(); kw...)
    init!(sim, cond; t0)
    for (t, face, value) in events
        n = round(Int, t / Float64(kw.Δt_frame)) - latest(sim).frame
        n > 0 && step!(sim; frames = n)
        stage!(sim, face => value)
    end
    run!(sim; t_end = Float64(t0) + T)
    report(io, run, sim)
    if twin
        other = Simulation(root(); kw...); replay!(other, trace(sim)); report(io, run * " replayed", other)
    end
    println(run); flush(stdout)
end
algs = ("rk4" => RK4(), "heun" => Heun(), "bs3" => BS3(reltol = 1e-6, abstol = 1e-9))
bs3(alg) = alg isa BS3 ? (; h_min = 1//10^6) : (;)

function main(io)
    if SET == "events"
        stampers(levels) = Group(NamedTuple{(:src, ntuple(i -> Symbol(:s, i), length(levels))...)}((Sawtooth(1.0), Stamper.(levels)...));
            local_wires = ntuple(i -> "src/q" => "s$i/sig", length(levels)))
        ticked() = Group((; saw = Sawtooth(0.37), rot = Rotor(), fb = feedback_model(), k = Constant(1.0), d = UnitDelay(0.0), s = Stamper(0.31));
            local_wires = ("k/y" => "d/u", "saw/q" => "s/sig"), input_wires = ("ref" => "fb/ref",))
        geared() = Group((; rd = GearReader(), lag = KnobLag(), sel = GearSelector()); input_wires = ("gear" => "rd/gear", "x" => "rd/x", "knob" => "lag/knob"))
        gear0 = set(u = (gear = up, x = 1.0, knob = (z = 1.0 + 2.0im, gear = up)))
        gear_events = ((0.5, "gear", down), (1.0, "knob", (z = 3.0 + 0.0im, gear = down)), (1.5, "gear", up))
        models = ["stampers" => (() -> stampers((0.31, 0.34, 0.3401, 0.345, 0.77)), set(), ()),
                  "many" => (() -> stampers(Tuple(0.301:0.004:0.36)), set(), ()),
                  "ticked" => (ticked, set(u = (ref = 0.7,)), ((1.0, "ref", -0.4), (2.0, "ref", 1.3))),
                  "saw" => (() -> Group((; a = Sawtooth(0.033), b = Sawtooth(0.0471), r = Rotor())), set(), ()),
                  "geared" => (geared, gear0, gear_events)]
        for (name, (m, c, ev)) in models, (an, alg) in algs, (df, db, hm) in ((1//10, 1//10, nothing), (1//10, 1//30, 1//70), (3//10, 1//10, nothing)), t0 in (0, 1//3, 2^30)
            t0 == 0 || (ev = ())
            df == 1//10 || (ev = ())
            kw = (; Δt_frame = df, algorithm = alg, bs3(alg)...)
            hm === nothing || (kw = (; kw..., h_max = hm))
            name in ("ticked", "geared") && (kw = (; kw..., Δt_base = db))
            run = join((name, an, df, hm, t0), " ")
            go(io, run, m, c, kw, 3.0; t0, events = ev, twin = !isempty(ev))
            t0 == 0 || continue
            model = Model(m(), ProbeDual; kw...)
            init!(model, c)
            for k in 1:20; frame!(model, k); end
            s = checkpoint(model)
            println(io, run, " dual | x,t | ", digest((s.x, s.t)))
            println(io, run, " dual | s,m | ", digest((s.s, s.m)))
            println(io, run, " dual | stepper | ", digest(s.stepper))
            for (path, name) in sort!(collect(keys(model.exec.act.layout.addr)))
                println(io, run, " dual | ", path, "/", name, " | ", digest(Redstone.gather_cell(model.exec.table, model.exec.act.layout.addr[(path, name)])))
            end
        end
    elseif SET == "bench"
        for scenario in (:small, :repeated, :distinct), (an, alg) in algs
            go(io, "$scenario $an", () -> model(scenario), condition(scenario), (; deployment..., algorithm = alg, bs3(alg)...), 0.5; twin = an == "rk4")
        end
    else
        sol, lin = solution, linearization
        kw = (Δt_frame = 1//400, Δt_base = 1//200)
        climb = set(u = (h_ref = 1050.0,))
        pulse = [(5, "δe_pilot", sol.δe - 0.02), (6, "δe_pilot", sol.δe)]
        modes = [pulse..., (15, "mode", E.CASCADE), (20, "h_ref", 1050.0), (45, "mode", E.TRACKER), (55, "h_ref", 1000.0), (80, "mode", E.CASCADE), (90, "mode", E.MANUAL), (95, "mode", E.TRACKER)]
        for (an, alg) in algs
            k = (; kw..., algorithm = alg, bs3(alg)...)
            go(io, "flight modes $an", () -> E.flight_modes(sol, lin), E.manual(sol), k, 110; events = modes, twin = an == "rk4")
            go(io, "autopilot $an", () -> E.autopilot(sol), override(E.cruise(sol), climb), k, 60; events = [(30, "V_ref", 45.0)])
            go(io, "saturating $an", () -> E.autopilot(sol), override(E.cruise(sol), set(u = (h_ref = 1400.0,))), k, 100; events = [(40, "h_ref", 900.0), (60, "V_ref", 80.0)])
            go(io, "piloted $an", () -> E.piloted(sol), E.hand_flown(sol), k, 80; events = [pulse..., (20, "engage", true), (30, "h_ref", 1050.0), (50, "engage", false), (60, "engage", true)])
            go(io, "approach $an", () -> E.approach(sol), at("vehicle", E.hand_flown(sol)), k, 60)
        end
    end
end
end
open(io -> Base.invokelatest(P.main, io), ARGS[2], "w")
