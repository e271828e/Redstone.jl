# Step 3b: a closure as a port value. The owed probe first, `retype` on a closure
# that captures a `Float64`, at a `Dual`; then three closures through a pinned
# producer (`Constant`) and an unpinned one, at `Float64` and at `ProbeDual`, into
# an abstract entry and a concrete one. Run from the worktree root with
# `julia --project=test`.
module S03
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque, _walked_type, unstorable_position

println("commit: ", readchomp(`git -C $WT rev-parse --short HEAD`),
        "  diff src: ", readchomp(`git -C $WT diff --stat -- src`) |> s -> isempty(s) ? "none" : last(split(s, '\n')))
fns = (("captures a Float64", let k = 2.0; x -> k * x end),
       ("captures nothing", x -> 2x),
       ("captures a String", let k = "2"; x -> parse(Float64, k) * x end))

println("\n--- the owed probe: `retype` on each closure type at ProbeDual")
for (label, fn) in fns
    F = typeof(fn)
    R = try retype(ProbeDual, F) catch err; err end
    println("  ", rpad(label, 20), " opaque=", _opaque(F), " nleaves=", nleaves(F),
            " retype → ", R isa Exception ? typeof(R) : (R === F ? "itself" : R),
            R isa Type ? "  concrete=$(isconcretetype(R)) isbits=$(isbitstype(R))" : "")
    if R isa Type && R !== F && fieldcount(R) > 0 && !_opaque(R)
        rebuilt = reconstruct(R, Any[ProbeDual(2.0)], 0)
        println("      rebuilt at ProbeDual by `reconstruct`: ", typeof(rebuilt) === R, ", f(10.0) = ", rebuilt(10.0))
    end
end

struct FnOut{F} <: AbstractComponent
    fn::F
end
x_init(::FnOut) = nothing
y_types(::FnOut{F}) where {F} = F
y_state(c::FnOut, _) = c.fn
struct Caller{E} <: AbstractComponent end
x_init(::Caller) = nothing
u_types(::Caller{E}) where {E} = (f = E,)
y_types(::Caller) = (s = Float64,)
y_feedthrough(::Caller, (; u)) = (s = u.f(1.0),)

println("\n--- each closure as a port, built and run")
for (label, fn) in fns, (producer_label, producer) in (("Constant", Constant(fn)), ("unpinned", FnOut(fn))),
    (entry_label, E) in (("entry Any", Any), ("entry F", typeof(fn)))
    model = Group((; c = producer, u = Caller{E}()); local_wires = ("c/y" => "u/f",))
    print("  ", rpad(label, 20), rpad(producer_label, 10), rpad(entry_label, 10))
    try
        b = build(model; activations = (Float64, ProbeDual))
        print("builds at both;")
        sim = Simulation(b; Δt_frame = 1//10)
        init!(sim)
        step!(sim; t_plus = 0.1)
        println(" ran a frame, s = ", signal(sim, "u", :s))
    catch err
        e = err isa DiagnosticError ? join(("$(typeof(d).name.name) $(hasproperty(d, :reason) ? d.reason : "")" for d in diagnostics(err)), ", ") :
            first(sprint(showerror, err), 160)
        println(" ", typeof(err).name.name, ": ", e)
    end
end
end
