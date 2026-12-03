# Charter bullet 4: Dual and allocations for named SumJunction, Or and And.
# Run from the review worktree:
#   JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test -L test/repl.jl <this>
using Test, BenchmarkTools
include(joinpath(pwd(), "test", "utils.jl"))
const L = Redstone.Library

function show_failure(label, f)
    err = failure(f)
    if err === nothing
        println(rpad(label, 60), "BUILT")
    elseif err isa DiagnosticError
        println(rpad(label, 60), "DiagnosticError kinds = ", kinds(err))
        println("    ", first(sprint(showerror, err), 600))
    else
        println(rpad(label, 60), typeof(err), ": ", first(sprint(showerror, err), 400))
    end
    err
end

pack2(p, w1, w2) = Group((; a = Ramp(0.0), b = Constant(2.0), p = p);
                         local_wires = ("a/out" => "p/$w1", "b/y" => "p/$w2"))
pack3(p, w1, w2, w3) = Group((; a = Ramp(0.0), b = Constant(2.0), c = Constant(5.0), p = p);
                             local_wires = ("a/out" => "p/$w1", "b/y" => "p/$w2", "c/y" => "p/$w3"))

println("\n=== bullet 4: Dual and allocations for named SumJunction, Or, And")
gate3(g, names, vals) = Group((; a = Constant(vals[1]), b = Constant(vals[2]), c = Constant(vals[3]), g = g);
                              local_wires = ("a/y" => "g/$(names[1])", "b/y" => "g/$(names[2])", "c/y" => "g/$(names[3])"))
sum_named() = Group((; r = Ramp(1.0), k = Constant(2.0), d = UnitDelay(0.5), s = SumJunction{Float64, (:aero, :thrust, :drag)}());
                    local_wires = ("r/out" => "s/aero", "k/y" => "s/thrust", "d/y" => "s/drag", "r/out" => "d/u"))
sum_counted() = Group((; r = Ramp(1.0), k = Constant(2.0), d = UnitDelay(0.5), s = SumJunction{Float64, 3}());
                      local_wires = ("r/out" => "s/in1", "k/y" => "s/in2", "d/y" => "s/in3", "r/out" => "d/u"))
models = (("Or named", gate3(Or{(:p, :q, :r)}(), (:p, :q, :r), (true, false, true)), "g"),
          ("And named", gate3(And{(:p, :q, :r)}(), (:p, :q, :r), (true, false, true)), "g"),
          ("Or counted", gate3(Or{3}(), (:in1, :in2, :in3), (true, false, true)), "g"),
          ("SumJunction named", sum_named(), "s"), ("SumJunction counted", sum_counted(), "s"),
          ("Junction named custom fold", gate3(Junction{Float64, Float64, (:h, :t, :u)}((a, b, c) -> 100a + 10b + c),
                                              (:h, :t, :u), (1.0, 2.0, 3.0)), "g"))
for (label, model, readout) in models
    local sim = Simulation(model; Δt_frame = 1//10, Δt_base = 1//10)
    bodies = phase_bodies(sim)
    allocs = Int[]
    for name in (:sweep_1, :sweep_2, :rhs, :ticks)
        body = bodies[name]; body(); body(0)
        push!(allocs, @ballocated($body()), @ballocated($body(1)))
    end
    init!(sim, set()); boundary!(sim, 1); offtick_boundary!(sim)
    push!(allocs, @ballocated(boundary!($sim, 1)), @ballocated(offtick_boundary!($sim)))
    dual = failure(() -> build(model; activations = (Float64, LinearizeDual)))
    probe = failure(() -> build(model; activations = (Float64, ProbeDual)))
    println(rpad(label, 30), " allocs = ", allocs, "  LinearizeDual: ", dual === nothing ? "built" : kinds(dual),
            "  ProbeDual: ", probe === nothing ? "built" : kinds(probe), "  g = ", signal(sim, readout))
end
# A named sum's linearization: D = [1 1] from its two root inputs.
root_sum = Group((; s = SumJunction{Float64, (:aero, :thrust)}()); input_wires = ("a" => "s/aero", "t" => "s/thrust"),
                 output_wires = ("s/y" => "total",))
sim = Simulation(root_sum; Δt_frame = 1//100); init!(sim, set(u = (a = 1.0, t = 2.0)))
lin = linearize(sim, taps(u = (a = get_input_face(:a), t = get_input_face(:t)), y = (total = get_output_face(:total),)))
println("named sum D = ", lin.D, "  s = ", signal(sim, "s"))
