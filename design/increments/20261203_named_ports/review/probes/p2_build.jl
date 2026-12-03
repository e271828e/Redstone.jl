# Charter bullets 2, 4 and 5: a disagreeing Pack at the build; Dual and
# allocations for named SumJunction, Or and And; names colliding with a face or
# a keyword, on a wire, a read and the descriptor.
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

println("=== bullet 2: Pack whose length and names disagree")
show_failure("Pack{F64,(:h,:V),3}(pack), wired h,V", () -> build(pack2(Pack{Float64, (:h, :V), 3}(L.pack), "h", "V")))
show_failure("Pack{F64,2,3}(pack), wired in1,in2", () -> build(pack2(Pack{Float64, 2, 3}(L.pack), "in1", "in2")))
show_failure("Pack{F64,(:h,:V,:q),2}(pack), wired h,V,q", () -> build(pack3(Pack{Float64, (:h, :V, :q), 2}(L.pack), "h", "V", "q")))
show_failure("Pack{F64,(:h,:V),3}(pack) under LinearizeDual", () -> build(pack2(Pack{Float64, (:h, :V), 3}(L.pack), "h", "V"); activations = (Float64, LinearizeDual)))
show_failure("control: Pack{F64,(:h,:V)}() wired h,V", () -> build(pack2(Pack{Float64, (:h, :V)}(), "h", "V")))
# The same wrong Out spelled on a plain junction: the "any wrong Out" the rationale compares with.
show_failure("Junction{F64,SVector{3,F64},2}(pack)", () -> build(pack2(Junction{Float64, SVector{3, Float64}, 2}(L.pack), "in1", "in2")))
show_failure("Junction{F64,Int,2}(+) (wrong scalar Out)", () -> build(pack2(Junction{Float64, Int, 2}(+), "in1", "in2")))

println("\n=== bullet 5: names that collide with a face or a keyword")
# An input named `y` beside the bare output `y`; an input named `u`.
yu = Group((; a = Ramp(0.0), b = Constant(2.0), s = SumJunction{Float64, (:y, :u)}(), sink = Fn{Float64}(v -> 2v));
           local_wires = ("a/out" => "s/y", "b/y" => "s/u", "s/y" => "sink/u"), output_wires = ("s/y" => "total",))
err = show_failure("SumJunction{F64,(:y,:u)} wired a→s/y, b→s/u, s/y→sink", () -> build(yu))
if err === nothing
    sim = Simulation(yu; Δt_frame = 1//10)
    init!(sim, set()); step!(sim; t_plus = 0.3)
    println("    signal(sim, \"s\")        = ", signal(sim, "s"))
    for (lbl, f) in (("signal(sim, \"s\", :y)", () -> signal(sim, "s", :y)),
                     ("signal(sim, \"s\", :u)", () -> signal(sim, "s", :u)),
                     ("signal(sim, \"s/y\")", () -> signal(sim, "s/y")),
                     ("signal(sim, \"sink\")", () -> signal(sim, "sink")),
                     ("signal(sim, \"total\")", () -> signal(sim, "total")))
        r = try f() catch e; "ERR " * first(sprint(showerror, e), 300) end
        println("    ", rpad(lbl, 24), " = ", r)
    end
    d = descriptor(build(yu))
    node = only(n for n in d.build.structure.nodes if n.path == "s")
    println("    descriptor s: inputs = ", node.inputs, " outputs = ", node.outputs)
    println("    descriptor s: alias = ", get(node, :alias, nothing), " signature = ", node.signature)
end
# At the root, the primitive's faces share one address space.
show_failure("SumJunction{F64,(:y,:b)} as the root", () -> build(SumJunction{Float64, (:y, :b)}()))
show_failure("Unpack{F64,(:u,:v)} as the root", () -> build(Unpack{Float64, (:u, :v)}()))
show_failure("SumJunction{F64,(:u,:b)} as the root (u is no output)", () -> build(SumJunction{Float64, (:u, :b)}()))
# An unpack whose output is named `u` beside its bare input `u`.
uu = Group((; k = Constant(SVector(1.0, 2.0)), unp = Unpack{Float64, (:u, :v)}(), sink = Fn{Float64}(v -> 10v));
           local_wires = ("k/y" => "unp/u", "unp/u" => "sink/u"))
err = show_failure("Unpack{F64,(:u,:v)} wired k→unp/u, unp/u→sink", () -> build(uu))
if err === nothing
    sim = Simulation(uu; Δt_frame = 1//10); init!(sim, set())
    println("    signal(sim, \"unp\", :u) = ", signal(sim, "unp", :u), "   sink = ", signal(sim, "sink"))
end
# `in1` named beside a count's own spelling, in the other order.
swapped = pack2(Pack{Float64, (:in2, :in1)}(), "in1", "in2")   # a → in1, b → in2
sim = Simulation(swapped; Δt_frame = 1//10); init!(sim, set()); step!(sim; t_plus = 0.3)
println("Pack{F64,(:in2,:in1)} a(0.3)→in1, b(2.0)→in2: y = ", signal(sim, "p"), "  (names' order: in2 first)")
# Names a wire cannot spell.
for nm in (Symbol(""), Symbol("a/b"), Symbol("v[1]"), Symbol("x.y"), Symbol("1"))
    show_failure("SumJunction{F64,($(repr(nm)), :c)} wired to p/$(nm)",
                 () -> build(pack2(SumJunction{Float64, (nm, :c)}(), String(nm), "c")))
end

# Bullet 4 moved to p3_dual_alloc.jl.
