# F1 / U9 / D-504: `Pack{V, P}` is a UnionAll over N, so a struct assembly's
# field typed `Pack{Float64, 2}` (concrete before the increment) is abstract now.
# Does the build accept it, and do the phase bodies still allocate nothing?
# Run from the review worktree:
#   JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test -L test/repl.jl <this>
using Test, BenchmarkTools
include(joinpath(pwd(), "test", "utils.jl"))

struct PackedPair <: AbstractComponent
    a::Ramp
    b::Constant{Float64}
    p::Pack{Float64, 2}            # abstract since D-504
    u::Unpack{Float64, 2}
end
Redstone.local_wires(::PackedPair) = ("a/out" => "p/in1", "b/y" => "p/in2", "p/y" => "u/u")

struct NamedPair <: AbstractComponent
    a::Ramp
    b::Constant{Float64}
    p::Pack{Float64, (:h, :V)}     # abstract
    u::Unpack{Float64, (:δe, :δt)}
end
Redstone.local_wires(::NamedPair) = ("a/out" => "p/h", "b/y" => "p/V", "p/y" => "u/u")

struct ConcretePair <: AbstractComponent
    a::Ramp
    b::Constant{Float64}
    p::Pack{Float64, 2, 2}         # concrete
    u::Unpack{Float64, 2}
end
Redstone.local_wires(::ConcretePair) = ("a/out" => "p/in1", "b/y" => "p/in2", "p/y" => "u/u")

println("isconcretetype(fieldtype(PackedPair, :p)) = ", isconcretetype(fieldtype(PackedPair, :p)))
for (label, model) in (("counted, field Pack{Float64,2}", PackedPair(Ramp(0.0), Constant(2.0), Pack{Float64, 2}(), Unpack{Float64, 2}())),
                       ("named, field Pack{Float64,(:h,:V)}", NamedPair(Ramp(0.0), Constant(2.0), Pack{Float64, (:h, :V)}(), Unpack{Float64, (:δe, :δt)}())),
                       ("counted, field Pack{Float64,2,2}", ConcretePair(Ramp(0.0), Constant(2.0), Pack{Float64, 2}(), Unpack{Float64, 2}())))
    err = failure(() -> build(model))
    if err !== nothing
        println(rpad(label, 40), " build: ", err isa DiagnosticError ? kinds(err) : typeof(err), " ", first(sprint(showerror, err), 300))
        continue
    end
    sim = Simulation(model; Δt_frame = 1//10)
    bodies = phase_bodies(sim)
    allocs = Int[]
    for name in (:sweep_1, :sweep_2, :rhs, :ticks)
        body = bodies[name]; body(); body(0)
        push!(allocs, @ballocated($body()), @ballocated($body(1)))
    end
    init!(sim, set()); step!(sim; t_plus = 0.3)
    dual = failure(() -> build(model; activations = (Float64, LinearizeDual)))
    println(rpad(label, 40), " allocs = ", allocs, "  LinearizeDual: ", dual === nothing ? "built" : kinds(dual),
            "  u = ", signal(sim, "p"))
end
